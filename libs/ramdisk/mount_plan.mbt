///|
/// Tmpfs Mount Sizing, Setup/Resize Planning & Deterministic Unit/Hook Setup
/// (`SRC-004`, `SRC-010`).
///
/// Enforces:
/// - Safe default tmpfs sizing: `min(32 GiB, floor(30% MemTotal in GiB))` with
///   host refusal when `< 1 GiB`.
/// - `noswap` by default unless explicit owner-approved swap policy.
/// - Mount identity (`TMPFS_MAGIC` + `dev_id`), incompatible swap remount
///   rejection, and `@proofs.admit_resize_usage` for BOTH bytes and inodes
///   (never shrinking `<= used`, even with override).
/// - Deterministic systemd `.mount`, 15-min `dreamscape-checkpoint.{service,timer}`,
///   and `~/.config/ai-scratch/agent-env.sh` (with 80% block-AND-inode fallback).
/// - Reversible user hook installation and unlink using managed begin/end marker
///   blocks with pre-modification SHA-256-verified backups.

///|
pub const MANAGED_HOOK_BEGIN : String = "# BEGIN SELUNE-DREAMSCAPE MANAGED BLOCK"

///|
pub const MANAGED_HOOK_END : String = "# END SELUNE-DREAMSCAPE MANAGED BLOCK"

///|
pub const DEFAULT_CHECKPOINT_INTERVAL_MIN : Int = 15

///|
let priv_mp_hex_chars : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
#derive(Eq, Debug)
pub(all) struct TmpfsSetupPlan {
  mount_path : String
  size_bytes : Int64
  max_inodes : Int64
  swap_policy : SwapPolicy
  mount_options : String
  mount_argv : Array[String]
  owner_uid : Int
  owner_gid : Int
  mode_octal : String
  default_ceiling_bytes : Int64
  uses_override : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct TmpfsResizePlan {
  mount_path : String
  expected_dev_id : Int64
  previous_bytes : Int64
  requested_bytes : Int64
  used_bytes : Int64
  byte_ceiling : Int64
  previous_inodes : Int64
  requested_inodes : Int64
  used_inodes : Int64
  inode_ceiling : Int64
  swap_policy : SwapPolicy
  approved_override : Bool
  remount_options : String
  remount_argv : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct SetupArtifactConfig {
  mount_path : String
  size_bytes : Int64
  max_inodes : Int64
  swap_policy : SwapPolicy
  owner_approved_swap : Bool
  owner_uid : Int
  owner_gid : Int
  mode_octal : String
  checkpoint_interval_minutes : Int
  selune_bin_path : String
  enable_mount_unit : Bool
  enable_checkpoint_timer : Bool
  enable_agent_env_hook : Bool
  enable_shell_rc_hook : Bool
  shell_rc_filename : String
  disk_fallback_dir : String
}

///|
#derive(Eq, Debug)
pub(all) struct RenderedArtifact {
  relative_path : String
  kind : String
  content : String
  sha256 : String
  mode_octal : String
}

///|
#derive(Eq, Debug)
pub(all) struct RenderedSetupBundle {
  mount_unit_name : String
  artifacts : Array[RenderedArtifact]
  shell_hook_snippet : String
  shell_rc_filename : String
  bundle_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct HookInstallReceipt {
  backup_manifest_path : String
  backed_up_files : Array[String]
  modified_files : Array[String]
  created_files : Array[String]
  skipped_system_units : Array[String]
  backup_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct HookUnlinkReceipt {
  cleaned_files : Array[String]
  removed_files : Array[String]
  restored_files : Array[String]
  backup_manifest_path : String
}

///|
priv struct PrivBackupEntry {
  existed : Bool
  rel_path : String
  orig_sha256 : String
  mode_kind : String
}

///|
priv struct PrivTargetOp {
  rel_path : String
  mode_kind : String
  body : String
  file_mode : Int
}

///|
fn priv_mp_validate_mount_path(path : String) -> Result[String, DreamscapeError] {
  if path.length() < 2 {
    return Err(InvalidInput("mount path must be a non-root absolute path: " + path))
  }
  let chars = path.to_array()
  if chars[0] != '/' {
    return Err(InvalidInput("mount path must start with '/': " + path))
  }
  if chars[chars.length() - 1] == '/' {
    return Err(InvalidInput("mount path must not have a trailing '/': " + path))
  }
  let mut prev_slash = false
  for c in chars {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7f || c == ',' || c == '=' || c == '\'' || c == '"' || c == '`' || c == '$' || c == ';' || c == '\\' {
      return Err(InvalidInput("mount path contains forbidden character: " + path))
    }
    if c == '/' {
      if prev_slash {
        return Err(InvalidInput("mount path contains duplicate '/': " + path))
      }
      prev_slash = true
    } else {
      prev_slash = false
    }
  }
  for part in path.split("/") {
    let seg = part.to_owned()
    if seg == ".." || seg == "." {
      return Err(InvalidInput("mount path must not contain '.' or '..': " + path))
    }
  }
  Ok(path)
}

///|
fn priv_mp_validate_exec_path(path : String) -> Result[String, DreamscapeError] {
  if path.length() < 2 {
    return Err(InvalidInput("executable path must be absolute: " + path))
  }
  let chars = path.to_array()
  if chars[0] != '/' {
    return Err(InvalidInput("executable path must start with '/': " + path))
  }
  for c in chars {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7f || c == '\n' || c == '\r' || c == ';' || c == '\'' || c == '"' || c == '`' || c == '$' {
      return Err(InvalidInput("executable path contains forbidden character: " + path))
    }
  }
  Ok(path)
}

///|
fn priv_mp_validate_mode_octal(mode_octal : String) -> Result[String, DreamscapeError] {
  let chars = mode_octal.to_array()
  if chars.length() < 3 || chars.length() > 4 {
    return Err(InvalidInput("mode_octal must be 3 or 4 octal digits: " + mode_octal))
  }
  for c in chars {
    if c < '0' || c > '7' {
      return Err(InvalidInput("mode_octal contains non-octal digit: " + mode_octal))
    }
  }
  Ok(mode_octal)
}

///|
fn priv_mp_validate_dir_path(label : String, path : String) -> Result[String, DreamscapeError] {
  if path.length() == 0 {
    return Err(InvalidInput(label + " must not be empty"))
  }
  for c in path.to_array() {
    let code = c.to_int()
    if code == 0 || c == '\n' || c == '\r' {
      return Err(InvalidInput(label + " contains forbidden control characters"))
    }
  }
  Ok(path)
}

///|
fn priv_mp_default_inodes(size_bytes : Int64) -> Int64 {
  let est = size_bytes / 16384L
  if est < 65536L {
    65536L
  } else {
    est
  }
}

///|
fn priv_mp_format_mount_options(
  size_bytes : Int64,
  max_inodes : Int64,
  owner_uid : Int,
  owner_gid : Int,
  mode_octal : String,
  swap_policy : SwapPolicy,
) -> String {
  let sb = StringBuilder()
  sb.write_string("rw,nosuid,nodev,noatime,size=")
  sb.write_string(size_bytes.to_string())
  if max_inodes > 0L {
    sb.write_string(",nr_inodes=")
    sb.write_string(max_inodes.to_string())
  }
  sb.write_string(",uid=")
  sb.write_string(owner_uid.to_string())
  sb.write_string(",gid=")
  sb.write_string(owner_gid.to_string())
  sb.write_string(",mode=")
  sb.write_string(mode_octal)
  match swap_policy {
    NoSwap => sb.write_string(",noswap")
    OwnerApprovedSwap => ()
  }
  sb.to_string()
}

///|
fn priv_mp_lines_preserving_trailing(s : String) -> (Array[String], Bool) {
  let chars = s.to_array()
  let n = chars.length()
  if n == 0 {
    return ([], false)
  }
  let trailing_nl = chars[n - 1] == '\n'
  let lines : Array[String] = []
  let mut sb = StringBuilder()
  let limit = if trailing_nl { n - 1 } else { n }
  for i = 0; i < limit; i = i + 1 {
    if chars[i] == '\n' {
      lines.push(sb.to_string())
      sb = StringBuilder()
    } else {
      sb.write_char(chars[i])
    }
  }
  lines.push(sb.to_string())
  (lines, trailing_nl)
}

///|
fn priv_mp_join_lines(lines : Array[String], trailing_nl : Bool) -> String {
  if lines.length() == 0 {
    return ""
  }
  let sb = StringBuilder()
  for i = 0; i < lines.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('\n')
    }
    sb.write_string(lines[i])
  }
  if trailing_nl {
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
fn priv_mp_is_blank_text(s : String) -> Bool {
  for c in s.to_array() {
    if c != ' ' && c != '\t' && c != '\n' && c != '\r' {
      return false
    }
  }
  true
}

///|
fn priv_mp_find_managed_markers(
  lines : Array[String],
) -> Result[(Int, Int)?, DreamscapeError] {
  let mut begin_idx = -1
  let mut end_idx = -1
  let mut begin_count = 0
  let mut end_count = 0
  for i = 0; i < lines.length(); i = i + 1 {
    if lines[i] == MANAGED_HOOK_BEGIN {
      begin_idx = i
      begin_count = begin_count + 1
    } else if lines[i] == MANAGED_HOOK_END {
      end_idx = i
      end_count = end_count + 1
    }
  }
  if begin_count == 0 && end_count == 0 {
    return Ok(None)
  }
  if begin_count == 1 && end_count == 1 && begin_idx < end_idx {
    return Ok(Some((begin_idx, end_idx)))
  }
  Err(
    CorruptStorage(
      "corrupted managed hook marker block (begin_count=" +
      begin_count.to_string() +
      ", end_count=" +
      end_count.to_string() +
      ")",
    ),
  )
}

///|
fn priv_mp_strip_prefix(s : String, prefix : String) -> String? {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if sc.length() < pc.length() {
    return None
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return None
    }
  }
  let sb = StringBuilder()
  for i = pc.length(); i < sc.length(); i = i + 1 {
    sb.write_char(sc[i])
  }
  Some(sb.to_string())
}

///|
fn priv_mp_serialize_manifest(
  target_dir : String,
  entries : Array[PrivBackupEntry],
) -> (String, String) {
  let body = StringBuilder()
  body.write_string("version=1\n")
  body.write_string("target_dir=" + target_dir + "\n")
  for entry in entries {
    let state = if entry.existed { "existed" } else { "created" }
    body.write_string(
      "entry|" +
      state +
      "|" +
      entry.rel_path +
      "|" +
      entry.orig_sha256 +
      "|" +
      entry.mode_kind +
      "\n",
    )
  }
  let body_str = body.to_string()
  let digest = sha256_hex(body_str)
  (body_str + "manifest_sha256=" + digest + "\n", digest)
}

///|
fn priv_mp_parse_and_verify_manifest(
  raw : String,
) -> Result[(String, Array[PrivBackupEntry], String), DreamscapeError] {
  let (lines, _) = priv_mp_lines_preserving_trailing(raw)
  if lines.length() < 3 {
    return Err(CorruptStorage("backup manifest is truncated"))
  }
  let last_line = lines[lines.length() - 1]
  let recorded_digest = match priv_mp_strip_prefix(last_line, "manifest_sha256=") {
    None => return Err(CorruptStorage("backup manifest missing manifest_sha256 footer"))
    Some(d) => d
  }
  let body = StringBuilder()
  for i = 0; i < lines.length() - 1; i = i + 1 {
    body.write_string(lines[i])
    body.write_char('\n')
  }
  let computed_digest = sha256_hex(body.to_string())
  if !constant_time_eq_str(recorded_digest, computed_digest) {
    return Err(CorruptStorage("backup manifest checksum mismatch"))
  }
  if lines[0] != "version=1" {
    return Err(CorruptStorage("unsupported backup manifest version: " + lines[0]))
  }
  let recorded_target = match priv_mp_strip_prefix(lines[1], "target_dir=") {
    None => return Err(CorruptStorage("backup manifest missing target_dir header"))
    Some(t) => t
  }
  let entries : Array[PrivBackupEntry] = []
  for i = 2; i < lines.length() - 1; i = i + 1 {
    let parts : Array[String] = []
    for p in lines[i].split("|") {
      parts.push(p.to_owned())
    }
    if parts.length() != 5 || parts[0] != "entry" {
      return Err(CorruptStorage("malformed backup manifest entry: " + lines[i]))
    }
    let existed = if parts[1] == "existed" {
      true
    } else if parts[1] == "created" {
      false
    } else {
      return Err(CorruptStorage("invalid backup entry state: " + parts[1]))
    }
    let rel_path = parts[2]
    if !is_safe_relative_path(rel_path) {
      return Err(WorkspaceScopeError("unsafe relative path in backup manifest: " + rel_path))
    }
    let orig_sha256 = parts[3]
    let mode_kind = parts[4]
    if mode_kind != "managed_block" && mode_kind != "managed_file" {
      return Err(CorruptStorage("invalid backup entry mode_kind: " + mode_kind))
    }
    entries.push({ existed, rel_path, orig_sha256, mode_kind })
  }
  Ok((recorded_target, entries, computed_digest))
}

// ============================================================================
// Public API: Sizing, Setup Planning, Resize Planning (`SRC-004`)
// ============================================================================

///|
/// Compute the safe default tmpfs mount size in bytes (`SRC-004`):
/// `min(32 GiB, floor(30% of MemTotal in GiB))`.
/// Refuses hosts where no safe supported size exists (`< 1 GiB`).
pub fn compute_default_mount_bytes(
  mem_total_bytes : Int64,
) -> Result[Int64, DreamscapeError] {
  if mem_total_bytes <= 0L {
    return Err(InvalidInput("mem_total_bytes must be positive"))
  }
  let whole_gib = mem_total_bytes / GIB
  if whole_gib >= 107L {
    return Ok(DEFAULT_MOUNT_MAX_BYTES)
  }
  // Safe from Int64 overflow because mem_total_bytes < 107 * GIB (~1.15e11).
  let gib_count = mem_total_bytes * 3L / (10L * GIB)
  if gib_count < 1L {
    return Err(
      UnsupportedOperation(
        "host MemTotal yields < 1 GiB at 30%; no safe supported tmpfs size exists",
      ),
    )
  }
  let capped_gib = if gib_count > 32L { 32L } else { gib_count }
  Ok(capped_gib * GIB)
}

///|
/// Plan a bounded tmpfs setup (`SRC-004`), enforcing `noswap` by default unless
/// an explicit owner-approved swap policy is provided. Never executes mount or
/// sudo commands.
pub fn plan_tmpfs_setup(
  mount_path : String,
  mem_total_bytes : Int64,
  requested_bytes? : Int64? = None,
  swap_policy? : SwapPolicy = NoSwap,
  owner_approved_swap? : Bool = false,
  approved_size_override? : Bool = false,
  max_inodes? : Int64 = 0L,
  owner_uid? : Int = 1000,
  owner_gid? : Int = 1000,
  mode_octal? : String = "0700",
) -> Result[TmpfsSetupPlan, DreamscapeError] {
  let clean_path = match priv_mp_validate_mount_path(mount_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  if owner_uid < 0 || owner_gid < 0 {
    return Err(InvalidInput("owner_uid and owner_gid must be non-negative"))
  }
  if max_inodes < 0L {
    return Err(InvalidInput("max_inodes must be non-negative"))
  }
  let clean_mode = match priv_mp_validate_mode_octal(mode_octal) {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  match swap_policy {
    OwnerApprovedSwap =>
      if !owner_approved_swap {
        return Err(
          AuthorizationDenied(
            "swap-backed tmpfs requires explicit owner_approved_swap; default policy is noswap",
          ),
        )
      }
    NoSwap => ()
  }
  let default_ceiling_bytes = match compute_default_mount_bytes(mem_total_bytes) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let override_flag = if approved_size_override { 1 } else { 0 }
  let (size_bytes, uses_override) = match requested_bytes {
    None => (default_ceiling_bytes, false)
    Some(req) => {
      if req <= 0L {
        return Err(InvalidInput("requested_bytes must be positive"))
      }
      if req >= mem_total_bytes {
        return Err(
          CapacityExceeded(
            "requested tmpfs size must be strictly less than host MemTotal",
          ),
        )
      }
      if !@proofs.admit_resize_usage(
        0L,
        req,
        default_ceiling_bytes,
        override_flag,
      ) {
        return Err(
          CapacityExceeded(
            "requested tmpfs size exceeds safe ceiling (" +
            default_ceiling_bytes.to_string() +
            " bytes) without owner override",
          ),
        )
      }
      (req, req > default_ceiling_bytes)
    }
  }
  let eff_inodes = if max_inodes > 0L {
    max_inodes
  } else {
    priv_mp_default_inodes(size_bytes)
  }
  let mount_options = priv_mp_format_mount_options(
    size_bytes,
    eff_inodes,
    owner_uid,
    owner_gid,
    clean_mode,
    swap_policy,
  )
  let mount_argv = [
    "mount",
    "-t",
    "tmpfs",
    "-o",
    mount_options,
    "tmpfs",
    clean_path,
  ]
  Ok({
    mount_path: clean_path,
    size_bytes,
    max_inodes: eff_inodes,
    swap_policy,
    mount_options,
    mount_argv,
    owner_uid,
    owner_gid,
    mode_octal: clean_mode,
    default_ceiling_bytes,
    uses_override,
  })
}

///|
/// Plan a safe tmpfs resize (`SRC-004`) by verifying:
/// 1. tmpfs magic (`TMPFS_MAGIC`) and `is_tmpfs`,
/// 2. mount identity (`dev_id == expected_dev_id`),
/// 3. swap policy compatibility (kernel tmpfs forbids toggling `noswap` on remount),
/// 4. `@proofs.admit_resize_usage` for BOTH bytes and inodes (rejecting shrink
///    `<= used` even when `approved_override == true`).
pub fn plan_tmpfs_resize(
  current_mount_stat : MountStat,
  requested_bytes : Int64,
  mem_total_bytes : Int64,
  approved_override : Bool,
  expected_dev_id : Int64,
  mount_path? : String = "/mnt/ai-scratch",
  requested_inodes? : Int64? = None,
  current_swap_policy? : SwapPolicy = NoSwap,
  requested_swap_policy? : SwapPolicy = NoSwap,
) -> Result[TmpfsResizePlan, DreamscapeError] {
  let clean_path = match priv_mp_validate_mount_path(mount_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  if current_mount_stat.fs_magic != TMPFS_MAGIC || !current_mount_stat.is_tmpfs {
    return Err(
      MountInvalid(
        "target mount is not tmpfs (fs_magic=" +
        current_mount_stat.fs_magic.to_string() +
        ", expected TMPFS_MAGIC=" +
        TMPFS_MAGIC.to_string() +
        ")",
      ),
    )
  }
  if expected_dev_id <= 0L || current_mount_stat.dev_id != expected_dev_id {
    return Err(
      MountInvalid(
        "mount identity mismatch: observed dev_id=" +
        current_mount_stat.dev_id.to_string() +
        " expected=" +
        expected_dev_id.to_string(),
      ),
    )
  }
  if current_swap_policy != requested_swap_policy {
    return Err(
      UnsupportedOperation(
        "incompatible swap remount: cannot change swap policy from " +
        current_swap_policy.label() +
        " to " +
        requested_swap_policy.label() +
        " via remount; teardown and fresh mount required",
      ),
    )
  }
  if current_mount_stat.total_bytes <= 0L ||
    current_mount_stat.used_bytes < 0L ||
    current_mount_stat.total_inodes <= 0L ||
    current_mount_stat.used_inodes < 0L {
    return Err(MountInvalid("invalid mount capacity or usage counters"))
  }
  if requested_bytes <= 0L {
    return Err(InvalidInput("requested_bytes must be positive"))
  }
  let byte_ceiling = match compute_default_mount_bytes(mem_total_bytes) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  if requested_bytes >= mem_total_bytes {
    return Err(
      CapacityExceeded(
        "requested tmpfs resize must be strictly less than host MemTotal",
      ),
    )
  }
  let override_flag = if approved_override { 1 } else { 0 }
  if !@proofs.admit_resize_usage(
    current_mount_stat.used_bytes,
    requested_bytes,
    byte_ceiling,
    override_flag,
  ) {
    if requested_bytes <= current_mount_stat.used_bytes {
      return Err(
        CapacityExceeded(
          "cannot shrink tmpfs to or below live byte usage (requested=" +
          requested_bytes.to_string() +
          ", used=" +
          current_mount_stat.used_bytes.to_string() +
          ")",
        ),
      )
    }
    return Err(
      CapacityExceeded(
        "requested tmpfs byte size exceeds safe ceiling (" +
        byte_ceiling.to_string() +
        ") without owner override",
      ),
    )
  }
  let base_inode_ceiling = byte_ceiling / 4096L
  let (eff_requested_inodes, inode_ceiling, explicit_inodes) = match requested_inodes {
    Some(req_i) => {
      if req_i <= 0L {
        return Err(InvalidInput("requested_inodes must be positive"))
      }
      (req_i, base_inode_ceiling, true)
    }
    None => {
      let ceil = if current_mount_stat.total_inodes > base_inode_ceiling {
        current_mount_stat.total_inodes
      } else {
        base_inode_ceiling
      }
      (current_mount_stat.total_inodes, ceil, false)
    }
  }
  if !@proofs.admit_resize_usage(
    current_mount_stat.used_inodes,
    eff_requested_inodes,
    inode_ceiling,
    override_flag,
  ) {
    if eff_requested_inodes <= current_mount_stat.used_inodes {
      return Err(
        CapacityExceeded(
          "cannot shrink tmpfs to or below live inode usage (requested=" +
          eff_requested_inodes.to_string() +
          ", used=" +
          current_mount_stat.used_inodes.to_string() +
          ")",
        ),
      )
    }
    return Err(
      CapacityExceeded(
        "requested tmpfs inode count exceeds safe ceiling (" +
        inode_ceiling.to_string() +
        ") without owner override",
      ),
    )
  }
  let remount_options = if explicit_inodes {
    "remount,size=" +
    requested_bytes.to_string() +
    ",nr_inodes=" +
    eff_requested_inodes.to_string()
  } else {
    "remount,size=" + requested_bytes.to_string()
  }
  let remount_argv = ["mount", "-o", remount_options, clean_path]
  Ok({
    mount_path: clean_path,
    expected_dev_id,
    previous_bytes: current_mount_stat.total_bytes,
    requested_bytes,
    used_bytes: current_mount_stat.used_bytes,
    byte_ceiling,
    previous_inodes: current_mount_stat.total_inodes,
    requested_inodes: eff_requested_inodes,
    used_inodes: current_mount_stat.used_inodes,
    inode_ceiling,
    swap_policy: current_swap_policy,
    approved_override,
    remount_options,
    remount_argv,
  })
}

///|
/// Live host mount identity recheck (`TMPFS_MAGIC` + `dev_id`) before applying
/// an owner-approved change.
pub fn verify_live_mount_identity(
  mount_path : String,
  expected_dev_id : Int64,
) -> Result[MountStat, DreamscapeError] {
  let clean_path = match priv_mp_validate_mount_path(mount_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let st = match stat_mount(clean_path) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if st.fs_magic != TMPFS_MAGIC || !st.is_tmpfs {
    return Err(MountInvalid("live mount at " + clean_path + " is not tmpfs"))
  }
  if expected_dev_id <= 0L || st.dev_id != expected_dev_id {
    return Err(
      MountInvalid(
        "live mount identity mismatch at " +
        clean_path +
        ": dev_id=" +
        st.dev_id.to_string() +
        " expected=" +
        expected_dev_id.to_string(),
      ),
    )
  }
  Ok(st)
}

// ============================================================================
// Public API: Deterministic Setup Artifact Rendering (`SRC-010`)
// ============================================================================

///|
/// Convert an absolute mount path to its canonical systemd `.mount` unit name
/// matching `systemd-escape --path --suffix=mount`.
pub fn systemd_escape_mount_unit_name(
  mount_path : String,
) -> Result[String, DreamscapeError] {
  let clean = match priv_mp_validate_mount_path(mount_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let bytes = str_to_utf8(clean)
  let sb = StringBuilder()
  // Skip the leading '/' at index 0.
  for i = 1; i < bytes.length(); i = i + 1 {
    let b = bytes[i].to_int()
    if b == 47 {
      // '/' -> '-'
      sb.write_char('-')
    } else {
      let is_digit = b >= 48 && b <= 57
      let is_upper = b >= 65 && b <= 90
      let is_lower = b >= 97 && b <= 122
      let is_safe_punct = b == 95 || b == 58 || (b == 46 && i > 1) // '_', ':', non-leading '.'
      if is_digit || is_upper || is_lower || is_safe_punct {
        sb.write_char(Int::unsafe_to_char(b))
      } else {
        sb.write_string("\\x")
        sb.write_char(priv_mp_hex_chars[(b >> 4) & 0xF])
        sb.write_char(priv_mp_hex_chars[b & 0xF])
      }
    }
  }
  sb.write_string(".mount")
  Ok(sb.to_string())
}

///|
/// Construct a default `SetupArtifactConfig` sized from `mem_total_bytes`
/// with `noswap`, 15-minute checkpoints, and all standard profiles enabled.
pub fn default_setup_artifact_config(
  mem_total_bytes : Int64,
  mount_path? : String = "/mnt/ai-scratch",
  owner_uid? : Int = 1000,
  owner_gid? : Int = 1000,
  selune_bin_path? : String = "/usr/local/bin/selune",
) -> Result[SetupArtifactConfig, DreamscapeError] {
  let size_bytes = match compute_default_mount_bytes(mem_total_bytes) {
    Err(e) => return Err(e)
    Ok(sz) => sz
  }
  Ok({
    mount_path,
    size_bytes,
    max_inodes: priv_mp_default_inodes(size_bytes),
    swap_policy: NoSwap,
    owner_approved_swap: false,
    owner_uid,
    owner_gid,
    mode_octal: "0700",
    checkpoint_interval_minutes: DEFAULT_CHECKPOINT_INTERVAL_MIN,
    selune_bin_path,
    enable_mount_unit: true,
    enable_checkpoint_timer: true,
    enable_agent_env_hook: true,
    enable_shell_rc_hook: true,
    shell_rc_filename: ".bashrc",
    disk_fallback_dir: "$HOME/.cache/ai-scratch",
  })
}

///|
fn priv_mp_render_mount_unit(
  config : SetupArtifactConfig,
  eff_inodes : Int64,
) -> String {
  let opts = priv_mp_format_mount_options(
    config.size_bytes,
    eff_inodes,
    config.owner_uid,
    config.owner_gid,
    config.mode_octal,
    config.swap_policy,
  )
  let sb = StringBuilder()
  sb.write_string("# Managed by Selune Dreamscape (deterministic unit)\n")
  sb.write_string("[Unit]\n")
  sb.write_string("Description=Selune Dreamscape RAM Scratch Mount (" + config.mount_path + ")\n")
  sb.write_string("DefaultDependencies=no\n")
  sb.write_string("Conflicts=umount.target\n")
  sb.write_string("Before=local-fs.target umount.target\n")
  sb.write_string("\n")
  sb.write_string("[Mount]\n")
  sb.write_string("What=tmpfs\n")
  sb.write_string("Where=" + config.mount_path + "\n")
  sb.write_string("Type=tmpfs\n")
  sb.write_string("Options=" + opts + "\n")
  sb.write_string("\n")
  sb.write_string("[Install]\n")
  sb.write_string("WantedBy=local-fs.target\n")
  sb.to_string()
}

///|
fn priv_mp_render_checkpoint_service(config : SetupArtifactConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("# Managed by Selune Dreamscape (deterministic unit)\n")
  sb.write_string("[Unit]\n")
  sb.write_string("Description=Selune Dreamscape Staged Workspace Checkpoint\n")
  sb.write_string("After=local-fs.target\n")
  sb.write_string("Before=shutdown.target exit.target\n")
  sb.write_string("\n")
  sb.write_string("[Service]\n")
  sb.write_string("Type=oneshot\n")
  sb.write_string(
    "ExecStart=" +
    config.selune_bin_path +
    " ramdisk checkpoint --all --mount " +
    config.mount_path +
    "\n",
  )
  sb.write_string("MemoryMax=512M\n")
  sb.write_string("Nice=10\n")
  sb.write_string("NoNewPrivileges=yes\n")
  sb.to_string()
}

///|
fn priv_mp_render_checkpoint_timer(config : SetupArtifactConfig) -> String {
  let mins = config.checkpoint_interval_minutes.to_string()
  let sb = StringBuilder()
  sb.write_string("# Managed by Selune Dreamscape (deterministic unit)\n")
  sb.write_string("[Unit]\n")
  sb.write_string("Description=Periodic Selune Dreamscape Staged Checkpoint (" + mins + "m)\n")
  sb.write_string("\n")
  sb.write_string("[Timer]\n")
  sb.write_string("OnBootSec=" + mins + "min\n")
  sb.write_string("OnUnitActiveSec=" + mins + "min\n")
  sb.write_string("AccuracySec=30s\n")
  sb.write_string("Persistent=false\n")
  sb.write_string("Unit=dreamscape-checkpoint.service\n")
  sb.write_string("\n")
  sb.write_string("[Install]\n")
  sb.write_string("WantedBy=timers.target\n")
  sb.to_string()
}

///|
fn priv_mp_render_agent_env_hook(config : SetupArtifactConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("# Selune Dreamscape ai-scratch agent environment hook\n")
  sb.write_string("# Preserves 80% block-AND-inode fallback and disk governor STOP warning.\n")
  sb.write_string("ai_scratch_env() {\n")
  sb.write_string("  local stop=\"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP\"\n")
  sb.write_string("  [[ -f $stop ]] && echo \"DISK GOVERNOR STOP: $(cat \"$stop\"). Do not start builds or worktrees; free space first.\" >&2\n")
  sb.write_string("  local pane=${HERDR_PANE_ID:-shell}; pane=${pane//[^A-Za-z0-9_-]/_}\n")
  sb.write_string("  local mp=\"" + config.mount_path + "\" fstype bpct ipct\n")
  sb.write_string("  if mountpoint -q \"$mp\" 2>/dev/null; then\n")
  sb.write_string("    fstype=$(stat -f -c '%T' \"$mp\" 2>/dev/null || true)\n")
  sb.write_string("    if [[ $fstype != tmpfs ]]; then\n")
  sb.write_string("      echo \"ai-scratch: mount $mp is not tmpfs (${fstype:-unknown}), using normal temp and cache dirs\" >&2\n")
  sb.write_string("      return 0\n")
  sb.write_string("    fi\n")
  sb.write_string("    bpct=$(df --output=pcent \"$mp\" 2>/dev/null | tail -1 | tr -dc '0-9')\n")
  sb.write_string("    ipct=$(df --output=ipcent \"$mp\" 2>/dev/null | tail -1 | tr -dc '0-9')\n")
  sb.write_string("    if [[ -z $bpct || $bpct -ge 80 || -z $ipct || $ipct -ge 80 ]]; then\n")
  sb.write_string("      echo \"ai-scratch: RAM disk at ${bpct:-?}% blocks / ${ipct:-?}% inodes (>=80% cutover), using normal temp and cache dirs\" >&2\n")
  sb.write_string("      return 0\n")
  sb.write_string("    fi\n")
  sb.write_string("    export AI_SCRATCH_DIR=\"$mp\"\n")
  sb.write_string("    export TMPDIR=\"$mp/tmp/$pane\"\n")
  sb.write_string("    export UV_CACHE_DIR=\"$mp/caches/uv\"\n")
  sb.write_string("    export UV_LINK_MODE=copy\n")
  sb.write_string("    export PIP_CACHE_DIR=\"$mp/caches/pip\"\n")
  sb.write_string("    export TRITON_CACHE_DIR=\"$mp/caches/triton\"\n")
  sb.write_string("    export TORCHINDUCTOR_CACHE_DIR=\"$mp/caches/torchinductor\"\n")
  sb.write_string("    export CUDA_CACHE_PATH=\"$mp/caches/cuda\"\n")
  sb.write_string("    export PYTEST_DEBUG_TEMPROOT=\"$mp/caches/pytest\"\n")
  sb.write_string("    [[ ${SPARK_RAMDISK_CARGO_TARGET:-0} == 1 ]] && export CARGO_TARGET_DIR=\"$mp/caches/cargo\"\n")
  sb.write_string("    mkdir -p \"$TMPDIR\" \"$mp\"/caches/{uv,pip,triton,torchinductor,cuda,pytest} 2>/dev/null\n")
  sb.write_string("    return 0\n")
  sb.write_string("  fi\n")
  sb.write_string("  local AI_SCRATCH_DISK=1 AI_SCRATCH_DISK_DIR=\"" + config.disk_fallback_dir + "\" conf=\"$HOME/.config/ai-scratch/host.conf\" k v\n")
  sb.write_string("  if [[ -r $conf ]]; then\n")
  sb.write_string("    while IFS='=' read -r k v; do\n")
  sb.write_string("      v=${v//\\\"/}; v=${v/#\\~/$HOME}\n")
  sb.write_string("      case $k in\n")
  sb.write_string("        AI_SCRATCH_DISK) [[ $v == [01] ]] && AI_SCRATCH_DISK=$v ;;\n")
  sb.write_string("        AI_SCRATCH_DISK_DIR) [[ $v == /* ]] && AI_SCRATCH_DISK_DIR=$v ;;\n")
  sb.write_string("      esac\n")
  sb.write_string("    done < \"$conf\"\n")
  sb.write_string("  fi\n")
  sb.write_string("  [[ $AI_SCRATCH_DISK == 1 ]] || return 0\n")
  sb.write_string("  mkdir -p \"$AI_SCRATCH_DISK_DIR/tmp\" 2>/dev/null && [[ -w $AI_SCRATCH_DISK_DIR/tmp ]] || return 0\n")
  sb.write_string("  bpct=$(df --output=pcent \"$AI_SCRATCH_DISK_DIR\" 2>/dev/null | tail -1 | tr -dc '0-9')\n")
  sb.write_string("  ipct=$(df --output=ipcent \"$AI_SCRATCH_DISK_DIR\" 2>/dev/null | tail -1 | tr -dc '0-9')\n")
  sb.write_string("  if [[ -z $bpct || $bpct -ge 80 || ( -n $ipct && $ipct -ge 80 ) ]]; then\n")
  sb.write_string("    echo \"ai-scratch: disk at ${bpct:-?}% blocks / ${ipct:-n/a}% inodes (>=80% cutover), using normal temp dirs\" >&2\n")
  sb.write_string("    return 0\n")
  sb.write_string("  fi\n")
  sb.write_string("  export AI_SCRATCH_DIR=\"$AI_SCRATCH_DISK_DIR\"\n")
  sb.write_string("  export TMPDIR=\"$AI_SCRATCH_DISK_DIR/tmp/$pane\"\n")
  sb.write_string("  mkdir -p \"$TMPDIR\" 2>/dev/null || unset TMPDIR AI_SCRATCH_DIR\n")
  sb.write_string("  return 0\n")
  sb.write_string("}\n")
  sb.write_string("ai_scratch_env\n")
  sb.write_string("unset -f ai_scratch_env\n")
  sb.to_string()
}

///|
fn priv_mp_render_shell_rc_snippet() -> String {
  let sb = StringBuilder()
  sb.write_string("# Source Selune Dreamscape ai-scratch hook in managed panes\n")
  sb.write_string("if [ -n \"${HERDR_PANE_ID:-}\" ] && [ -r \"$HOME/.config/ai-scratch/agent-env.sh\" ]; then\n")
  sb.write_string("  . \"$HOME/.config/ai-scratch/agent-env.sh\"\n")
  sb.write_string("fi\n")
  sb.to_string()
}

///|
/// Deterministically render systemd `.mount`, periodic `dreamscape-checkpoint`
/// service + timer, `~/.config/ai-scratch/agent-env.sh`, and shell RC hook
/// artifacts for ONLY the explicitly enabled profiles (`SRC-010`).
pub fn render_setup_artifacts(
  config : SetupArtifactConfig,
) -> Result[RenderedSetupBundle, DreamscapeError] {
  match priv_mp_validate_mount_path(config.mount_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if config.size_bytes <= 0L {
    return Err(InvalidInput("setup artifact size_bytes must be positive"))
  }
  if config.max_inodes < 0L {
    return Err(InvalidInput("setup artifact max_inodes must be non-negative"))
  }
  if config.owner_uid < 0 || config.owner_gid < 0 {
    return Err(InvalidInput("owner_uid and owner_gid must be non-negative"))
  }
  match priv_mp_validate_mode_octal(config.mode_octal) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match config.swap_policy {
    OwnerApprovedSwap =>
      if !config.owner_approved_swap {
        return Err(
          AuthorizationDenied(
            "rendering swap-enabled mount unit requires explicit owner_approved_swap",
          ),
        )
      }
    NoSwap => ()
  }
  if config.checkpoint_interval_minutes < 1 || config.checkpoint_interval_minutes > 1440 {
    return Err(
      InvalidInput("checkpoint_interval_minutes must be between 1 and 1440"),
    )
  }
  match priv_mp_validate_exec_path(config.selune_bin_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if config.enable_shell_rc_hook && !is_safe_relative_path(config.shell_rc_filename) {
    return Err(
      InvalidInput(
        "shell_rc_filename must be a safe relative path: " + config.shell_rc_filename,
      ),
    )
  }
  let mount_unit_name = match systemd_escape_mount_unit_name(config.mount_path) {
    Err(e) => return Err(e)
    Ok(name) => name
  }
  let eff_inodes = if config.max_inodes > 0L {
    config.max_inodes
  } else {
    priv_mp_default_inodes(config.size_bytes)
  }
  let artifacts : Array[RenderedArtifact] = []
  if config.enable_mount_unit {
    let content = priv_mp_render_mount_unit(config, eff_inodes)
    artifacts.push({
      relative_path: "systemd/system/" + mount_unit_name,
      kind: "systemd_mount",
      content,
      sha256: sha256_hex(content),
      mode_octal: "0644",
    })
  }
  if config.enable_checkpoint_timer {
    let svc_content = priv_mp_render_checkpoint_service(config)
    artifacts.push({
      relative_path: ".config/systemd/user/dreamscape-checkpoint.service",
      kind: "systemd_service",
      content: svc_content,
      sha256: sha256_hex(svc_content),
      mode_octal: "0644",
    })
    let timer_content = priv_mp_render_checkpoint_timer(config)
    artifacts.push({
      relative_path: ".config/systemd/user/dreamscape-checkpoint.timer",
      kind: "systemd_timer",
      content: timer_content,
      sha256: sha256_hex(timer_content),
      mode_octal: "0644",
    })
  }
  if config.enable_agent_env_hook {
    let hook_content = priv_mp_render_agent_env_hook(config)
    artifacts.push({
      relative_path: ".config/ai-scratch/agent-env.sh",
      kind: "agent_env_hook",
      content: hook_content,
      sha256: sha256_hex(hook_content),
      mode_octal: "0644",
    })
  }
  let shell_hook_snippet = if config.enable_shell_rc_hook {
    priv_mp_render_shell_rc_snippet()
  } else {
    ""
  }
  let digest_in = StringBuilder()
  digest_in.write_string("dreamscape.setup_bundle.v1\n")
  digest_in.write_string("mount_unit=" + mount_unit_name + "\n")
  for art in artifacts {
    digest_in.write_string(
      art.relative_path + "|" + art.kind + "|" + art.sha256 + "\n",
    )
  }
  digest_in.write_string(
    "shell_rc=" + config.shell_rc_filename + "|" + sha256_hex(shell_hook_snippet) + "\n",
  )
  Ok({
    mount_unit_name,
    artifacts,
    shell_hook_snippet,
    shell_rc_filename: config.shell_rc_filename,
    bundle_digest_hex: sha256_hex(digest_in.to_string()),
  })
}

///|
/// Write a read-only preview of rendered units into an operator-selected output
/// directory without touching any running system unit (`SRC-010`).
pub fn write_render_preview_dir(
  output_dir : String,
  bundle : RenderedSetupBundle,
) -> Result[Array[String], DreamscapeError] {
  match priv_mp_validate_dir_path("output_dir", output_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match mkdir_p(output_dir, mode=0o755) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let written : Array[String] = []
  for art in bundle.artifacts {
    if !is_safe_relative_path(art.relative_path) {
      return Err(
        WorkspaceScopeError("unsafe artifact relative path: " + art.relative_path),
      )
    }
    let dst = path_join(output_dir, art.relative_path)
    if is_symlink(dst) {
      return Err(WorkspaceScopeError("refusing to overwrite symlink: " + dst))
    }
    match write_file_atomic(dst, art.content, mode=0o644) {
      Err(e) => return Err(e)
      Ok(_) => written.push(art.relative_path)
    }
  }
  if bundle.shell_hook_snippet.length() > 0 {
    let snippet_rel = "shell-hook-snippet.sh"
    let dst = path_join(output_dir, snippet_rel)
    if is_symlink(dst) {
      return Err(WorkspaceScopeError("refusing to overwrite symlink: " + dst))
    }
    match write_file_atomic(dst, bundle.shell_hook_snippet, mode=0o644) {
      Err(e) => return Err(e)
      Ok(_) => written.push(snippet_rel)
    }
  }
  Ok(written)
}

// ============================================================================
// Public API: Managed Marker Blocks & Reversible User Hook Install/Unlink
// ============================================================================

///|
/// Insert or replace the Selune Dreamscape managed marker block inside
/// `existing`, preserving all unrelated lines before and after verbatim.
pub fn upsert_managed_block(
  existing : String,
  body : String,
) -> Result[String, DreamscapeError] {
  let (body_lines, _) = priv_mp_lines_preserving_trailing(body)
  for line in body_lines {
    if line == MANAGED_HOOK_BEGIN || line == MANAGED_HOOK_END {
      return Err(InvalidInput("managed block body must not contain marker sentinels"))
    }
  }
  let (lines, had_trailing_nl) = priv_mp_lines_preserving_trailing(existing)
  let markers = match priv_mp_find_managed_markers(lines) {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  let out : Array[String] = []
  match markers {
    None => {
      for line in lines {
        out.push(line)
      }
      out.push(MANAGED_HOOK_BEGIN)
      for bl in body_lines {
        out.push(bl)
      }
      out.push(MANAGED_HOOK_END)
      Ok(priv_mp_join_lines(out, true))
    }
    Some((begin_idx, end_idx)) => {
      for i = 0; i < begin_idx; i = i + 1 {
        out.push(lines[i])
      }
      out.push(MANAGED_HOOK_BEGIN)
      for bl in body_lines {
        out.push(bl)
      }
      out.push(MANAGED_HOOK_END)
      for i = end_idx + 1; i < lines.length(); i = i + 1 {
        out.push(lines[i])
      }
      let out_trailing = if end_idx == lines.length() - 1 {
        true
      } else {
        had_trailing_nl
      }
      Ok(priv_mp_join_lines(out, out_trailing))
    }
  }
}

///|
/// Remove ONLY the Selune Dreamscape managed marker block from `existing`,
/// preserving all unrelated user lines before and after verbatim.
pub fn remove_managed_block(existing : String) -> Result[String, DreamscapeError] {
  let (lines, had_trailing_nl) = priv_mp_lines_preserving_trailing(existing)
  let markers = match priv_mp_find_managed_markers(lines) {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  match markers {
    None => Ok(existing)
    Some((begin_idx, end_idx)) => {
      let out : Array[String] = []
      for i = 0; i < begin_idx; i = i + 1 {
        out.push(lines[i])
      }
      for i = end_idx + 1; i < lines.length(); i = i + 1 {
        out.push(lines[i])
      }
      if out.length() == 0 {
        Ok("")
      } else {
        Ok(priv_mp_join_lines(out, had_trailing_nl))
      }
    }
  }
}

///|
/// Install selected user-scope hooks and user systemd units into `target_dir`
/// using managed begin/end marker blocks to preserve unrelated user hooks,
/// publishing a SHA-256-verified recoverable backup into `backup_dir` BEFORE
/// modifying any file in `target_dir` (`SRC-010`).
///
/// System `.mount` units (`kind == "systemd_mount"`) are NEVER written here and
/// are returned in `skipped_system_units`.
pub fn install_user_hooks_reversible(
  target_dir : String,
  artifacts : RenderedSetupBundle,
  backup_dir : String,
) -> Result[HookInstallReceipt, DreamscapeError] {
  match priv_mp_validate_dir_path("target_dir", target_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match priv_mp_validate_dir_path("backup_dir", backup_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if target_dir == backup_dir {
    return Err(InvalidInput("backup_dir must be distinct from target_dir"))
  }
  let ops : Array[PrivTargetOp] = []
  let skipped_system_units : Array[String] = []
  for art in artifacts.artifacts {
    if art.kind == "systemd_mount" {
      skipped_system_units.push(art.relative_path)
      continue
    }
    if !is_safe_relative_path(art.relative_path) {
      return Err(
        WorkspaceScopeError("unsafe artifact relative path: " + art.relative_path),
      )
    }
    let mode_kind = if art.kind == "agent_env_hook" {
      "managed_block"
    } else {
      "managed_file"
    }
    ops.push({
      rel_path: art.relative_path,
      mode_kind,
      body: art.content,
      file_mode: 0o644,
    })
  }
  if artifacts.shell_hook_snippet.length() > 0 {
    if !is_safe_relative_path(artifacts.shell_rc_filename) {
      return Err(
        WorkspaceScopeError(
          "unsafe shell_rc_filename: " + artifacts.shell_rc_filename,
        ),
      )
    }
    ops.push({
      rel_path: artifacts.shell_rc_filename,
      mode_kind: "managed_block",
      body: artifacts.shell_hook_snippet,
      file_mode: 0o644,
    })
  }

  // Phase 1: Pre-validate all target paths & compute final contents BEFORE any write.
  let planned_writes : Array[(String, String, Int, Bool, String)] = []
  for op in ops {
    let dst = path_join(target_dir, op.rel_path)
    if is_symlink(dst) {
      return Err(WorkspaceScopeError("refusing to modify symlink target: " + dst))
    }
    if is_dir(dst) {
      return Err(WorkspaceScopeError("target path is a directory: " + dst))
    }
    let (existed, existing_content) = if is_file(dst) {
      match read_file_text(dst) {
        Err(e) => return Err(e)
        Ok(txt) => (true, txt)
      }
    } else {
      (false, "")
    }
    let next_content = if op.mode_kind == "managed_block" {
      match upsert_managed_block(existing_content, op.body) {
        Err(e) => return Err(e)
        Ok(c) => c
      }
    } else {
      op.body
    }
    planned_writes.push((op.rel_path, next_content, op.file_mode, existed, existing_content))
  }

  // Phase 2: Publish durable recoverable backup BEFORE modifying any target file.
  match mkdir_p(backup_dir, mode=0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let manifest_path = path_join(backup_dir, "manifest.txt")
  let existing_entries : Array[PrivBackupEntry] = []
  let recorded_map : Map[String, Bool] = Map([])
  if is_file(manifest_path) {
    let raw_manifest = match read_file_text(manifest_path) {
      Err(e) => return Err(e)
      Ok(txt) => txt
    }
    match priv_mp_parse_and_verify_manifest(raw_manifest) {
      Err(e) => return Err(e)
      Ok((_, prev_entries, _)) =>
        for pe in prev_entries {
          existing_entries.push(pe)
          recorded_map[pe.rel_path] = true
        }
    }
  }
  let backed_up_files : Array[String] = []
  for i = 0; i < ops.length(); i = i + 1 {
    let op = ops[i]
    let (_, _, _, existed, existing_content) = planned_writes[i]
    if recorded_map.contains(op.rel_path) {
      if existed {
        backed_up_files.push(op.rel_path)
      }
      continue
    }
    if existed {
      let backup_copy_path = path_join(backup_dir, path_join("files", op.rel_path))
      match write_file_atomic(backup_copy_path, existing_content, mode=0o600) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let orig_sha = sha256_hex(existing_content)
      existing_entries.push({
        existed: true,
        rel_path: op.rel_path,
        orig_sha256: orig_sha,
        mode_kind: op.mode_kind,
      })
      backed_up_files.push(op.rel_path)
    } else {
      existing_entries.push({
        existed: false,
        rel_path: op.rel_path,
        orig_sha256: "",
        mode_kind: op.mode_kind,
      })
    }
    recorded_map[op.rel_path] = true
  }
  let (manifest_text, backup_digest_hex) = priv_mp_serialize_manifest(
    target_dir,
    existing_entries,
  )
  match write_file_atomic(manifest_path, manifest_text, mode=0o600) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Phase 3: Apply target file updates atomically (backup is already durable).
  let modified_files : Array[String] = []
  let created_files : Array[String] = []
  for item in planned_writes {
    let (rel_path, next_content, file_mode, existed, _) = item
    let dst = path_join(target_dir, rel_path)
    match write_file_atomic(dst, next_content, mode=file_mode) {
      Err(e) => return Err(e)
      Ok(_) =>
        if existed {
          modified_files.push(rel_path)
        } else {
          created_files.push(rel_path)
        }
    }
  }
  Ok({
    backup_manifest_path: manifest_path,
    backed_up_files,
    modified_files,
    created_files,
    skipped_system_units,
    backup_digest_hex,
  })
}

///|
/// Unlink installed user hooks and user systemd units (`SRC-010`):
/// - Verifies the published backup manifest integrity in `backup_dir`.
/// - For managed-block files, strips ONLY the Selune Dreamscape marker block,
///   preserving both pre-existing AND post-install unrelated user hooks.
/// - Removes files newly created by installation once empty of user lines.
/// - Restores pre-existing standalone unit files from verified backup copies.
pub fn unlink_user_hooks(
  target_dir : String,
  backup_dir : String,
) -> Result[HookUnlinkReceipt, DreamscapeError] {
  match priv_mp_validate_dir_path("target_dir", target_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match priv_mp_validate_dir_path("backup_dir", backup_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let manifest_path = path_join(backup_dir, "manifest.txt")
  if !is_file(manifest_path) {
    return Err(StorageError("backup manifest not found at " + manifest_path))
  }
  let raw_manifest = match read_file_text(manifest_path) {
    Err(e) => return Err(e)
    Ok(txt) => txt
  }
  let (_, entries, _) = match priv_mp_parse_and_verify_manifest(raw_manifest) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  let cleaned_files : Array[String] = []
  let removed_files : Array[String] = []
  let restored_files : Array[String] = []

  for entry in entries {
    let dst = path_join(target_dir, entry.rel_path)
    if is_symlink(dst) {
      return Err(WorkspaceScopeError("refusing to unlink symlink target: " + dst))
    }
    if entry.mode_kind == "managed_block" {
      if !is_file(dst) {
        continue
      }
      let current = match read_file_text(dst) {
        Err(e) => return Err(e)
        Ok(txt) => txt
      }
      let cleaned = match remove_managed_block(current) {
        Err(e) => return Err(e)
        Ok(c) => c
      }
      if !entry.existed && priv_mp_is_blank_text(cleaned) {
        match remove_file(dst) {
          Err(e) => return Err(e)
          Ok(_) => removed_files.push(entry.rel_path)
        }
      } else {
        match write_file_atomic(dst, cleaned, mode=0o644) {
          Err(e) => return Err(e)
          Ok(_) => cleaned_files.push(entry.rel_path)
        }
      }
    } else if entry.existed {
      let backup_copy_path = path_join(backup_dir, path_join("files", entry.rel_path))
      let saved = match read_file_text(backup_copy_path) {
        Err(e) => return Err(e)
        Ok(txt) => txt
      }
      if !constant_time_eq_str(sha256_hex(saved), entry.orig_sha256) {
        return Err(
          CorruptStorage(
            "backup file checksum mismatch for " + entry.rel_path,
          ),
        )
      }
      match write_file_atomic(dst, saved, mode=0o644) {
        Err(e) => return Err(e)
        Ok(_) => restored_files.push(entry.rel_path)
      }
    } else if is_file(dst) {
      match remove_file(dst) {
        Err(e) => return Err(e)
        Ok(_) => removed_files.push(entry.rel_path)
      }
    }
  }
  Ok({
    cleaned_files,
    removed_files,
    restored_files,
    backup_manifest_path: manifest_path,
  })
}

///|
/// Exact byte-for-byte recovery from the published SHA-256-verified backup in
/// `backup_dir`, restoring every pre-existing file verbatim and removing files
/// newly created during installation.
pub fn restore_user_hooks_from_backup(
  target_dir : String,
  backup_dir : String,
) -> Result[HookUnlinkReceipt, DreamscapeError] {
  match priv_mp_validate_dir_path("target_dir", target_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match priv_mp_validate_dir_path("backup_dir", backup_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let manifest_path = path_join(backup_dir, "manifest.txt")
  if !is_file(manifest_path) {
    return Err(StorageError("backup manifest not found at " + manifest_path))
  }
  let raw_manifest = match read_file_text(manifest_path) {
    Err(e) => return Err(e)
    Ok(txt) => txt
  }
  let (_, entries, _) = match priv_mp_parse_and_verify_manifest(raw_manifest) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Verify every backup copy's SHA-256 before restoring any file.
  let verified_copies : Array[(String, String)] = []
  for entry in entries {
    let dst = path_join(target_dir, entry.rel_path)
    if is_symlink(dst) {
      return Err(WorkspaceScopeError("refusing to restore onto symlink: " + dst))
    }
    if entry.existed {
      let backup_copy_path = path_join(backup_dir, path_join("files", entry.rel_path))
      let saved = match read_file_text(backup_copy_path) {
        Err(e) => return Err(e)
        Ok(txt) => txt
      }
      if !constant_time_eq_str(sha256_hex(saved), entry.orig_sha256) {
        return Err(
          CorruptStorage("backup copy checksum mismatch for " + entry.rel_path),
        )
      }
      verified_copies.push((entry.rel_path, saved))
    }
  }

  let restored_files : Array[String] = []
  let removed_files : Array[String] = []
  for item in verified_copies {
    let (rel_path, saved) = item
    let dst = path_join(target_dir, rel_path)
    match write_file_atomic(dst, saved, mode=0o644) {
      Err(e) => return Err(e)
      Ok(_) => restored_files.push(rel_path)
    }
  }
  for entry in entries {
    if !entry.existed {
      let dst = path_join(target_dir, entry.rel_path)
      if is_file(dst) {
        match remove_file(dst) {
          Err(e) => return Err(e)
          Ok(_) => removed_files.push(entry.rel_path)
        }
      }
    }
  }
  Ok({
    cleaned_files: [],
    removed_files,
    restored_files,
    backup_manifest_path: manifest_path,
  })
}
