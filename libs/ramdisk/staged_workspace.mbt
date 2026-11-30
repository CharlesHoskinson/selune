///|
/// Staged Non-Git Workspaces, Content+Metadata Manifest Scanning, Read-Only Diff,
/// Conflict-Checked Managed Atomic Generation Flush, Crash Recovery, and
/// Verified Periodic Checkpoints (`SRC-006`, `SRC-007`, `SRC-008`).

///|
pub const DEFAULT_CHECKPOINT_INTERVAL_SEC : Int64 = 900L // 15 minutes

///|
pub const DEFAULT_CHECKPOINT_KEEP_COUNT : Int = 3

///|
let wt_max_staged_file_bytes : Int64 = 67_108_864L // 64 MiB per file safety cap

// ============================================================================
// Private File/Parsing/Sync Helpers (`wt_` prefix)
// ============================================================================

///|
fn wt_parse_int64(s : String) -> Int64? {
  let trimmed = wt_trim(s)
  let chars = trimmed.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if chars[0] == '-' {
    neg = true
    idx = 1
  } else if chars[0] == '+' {
    idx = 1
  }
  if idx >= chars.length() {
    return None
  }
  let mut acc : Int64 = 0L
  while idx < chars.length() {
    let c = chars[idx]
    if c < '0' || c > '9' {
      return None
    }
    let digit = (c.to_int() - '0'.to_int()).to_int64()
    if acc > (9_223_372_036_854_775_807L - digit) / 10L {
      return None
    }
    acc = acc * 10L + digit
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn wt_parse_int(s : String) -> Int? {
  match wt_parse_int64(s) {
    Some(v) =>
      if v >= -2_147_483_648L && v <= 2_147_483_647L {
        Some(v.to_int())
      } else {
        None
      }
    None => None
  }
}

///|
fn wt_basename(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end = end - 1
  }
  let mut i = end - 1
  while i >= 0 {
    if chars[i] == '/' {
      let sb = StringBuilder()
      for j = i + 1; j < end; j = j + 1 {
        sb.write_char(chars[j])
      }
      return sb.to_string()
    }
    i = i - 1
  }
  let sb = StringBuilder()
  for j = 0; j < end; j = j + 1 {
    sb.write_char(chars[j])
  }
  sb.to_string()
}

///|
fn wt_is_safe_name_component(name : String) -> Bool {
  if name.length() == 0 || name == "." || name == ".." {
    return false
  }
  for c in name.to_array() {
    if c == '/' || c == '\u0000' || c == '\n' || c == '\r' {
      return false
    }
  }
  true
}

///|
fn wt_is_safe_workspace_id(id : String) -> Bool {
  if id.length() == 0 || id.length() > 128 || id == "." || id == ".." {
    return false
  }
  for c in id.to_array() {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.'
    if !(ok) {
      return false
    }
  }
  true
}

///|
fn wt_canonicalize_existing_dir(path : String) -> Result[String, DreamscapeError] {
  if path.length() == 0 || wt_has_nul(path) {
    return Err(InvalidInput("directory path must be non-empty without NUL"))
  }
  let kind = path_kind(path)
  if kind == 3 {
    return Err(
      WorkspaceScopeError("directory root cannot be a symlink: " + path),
    )
  }
  if kind != 2 {
    return Err(
      WorkspaceScopeError("path does not exist or is not a directory: " + path),
    )
  }
  let resolved = match canonicalize_path(path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  wt_normalize_abs_path(resolved)
}

///|
fn wt_compute_manifest_digest(
  entries : Array[ManifestEntry],
  root_mode~ : Int = -1,
  legacy~ : Bool = false,
) -> String {
  let sb = StringBuilder()
  if legacy {
    sb.write_string("SELUNE_MANIFEST_V1\n")
  } else if root_mode >= 0 {
    sb.write_string("SELUNE_MANIFEST_V3\nroot_mode=")
    sb.write_string(root_mode.to_string())
    sb.write_char('\n')
  } else {
    sb.write_string("SELUNE_MANIFEST_V2\n")
  }
  for e in entries {
    if legacy && e.kind == "dir" {
      continue
    }
    sb.write_string(e.rel_path)
    sb.write_char('\u0000')
    if !legacy {
      sb.write_string(e.kind)
      sb.write_char('\u0000')
      sb.write_string(e.mode.to_string())
      sb.write_char('\u0000')
    }
    sb.write_string(e.size_bytes.to_string())
    sb.write_char('\u0000')
    sb.write_string(e.sha256)
    sb.write_char('\n')
  }
  sha256_hex(sb.to_string())
}

///|
fn wt_all_manifest_entries(
  manifest : DirectoryManifest,
) -> Array[ManifestEntry] {
  let all = manifest.entries.copy()
  for directory in manifest.directories {
    all.push(directory)
  }
  all.sort_by(fn(a, b) { wt_lexical_compare(a.rel_path, b.rel_path) })
  all
}

///|
fn wt_manifest_entry_count(manifest : DirectoryManifest) -> Int32 {
  manifest.entries.length() + manifest.directories.length()
}

///|
fn wt_completion_matches(
  manifest : DirectoryManifest,
  digest : String,
  count : Int32,
  format_version : Int,
) -> Bool {
  if format_version == 1 {
    manifest.entries.length() == count &&
    constant_time_eq_str(
      wt_compute_manifest_digest(manifest.entries, legacy=true),
      digest,
    )
  } else if format_version == 2 {
    wt_manifest_entry_count(manifest) == count &&
    constant_time_eq_str(
      wt_compute_manifest_digest(
        wt_all_manifest_entries(manifest),
        root_mode=-1,
      ),
      digest,
    )
  } else {
    wt_manifest_entry_count(manifest) == count &&
    constant_time_eq_str(manifest.manifest_digest, digest)
  }
}

///|
fn wt_copy_tree_synced(
  src_dir : String,
  dst_dir : String,
  manifest : DirectoryManifest,
  max_files? : Int = -1,
) -> Result[Unit, DreamscapeError] {
  let canon_src = match wt_canonicalize_existing_dir(src_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if manifest.root_mode >= 0 {
    let live_root_mode = match file_mode(canon_src) {
      Ok(m) => m
      Err(e) => return Err(e)
    }
    if live_root_mode != manifest.root_mode || path_kind(canon_src) != 2 {
      return Err(
        StaleGeneration(
          "source root directory metadata changed during copy: " + canon_src,
        ),
      )
    }
  }
  match mkdir_p(dst_dir, mode=0o700) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_dst = match wt_canonicalize_existing_dir(dst_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let dirs : Array[(String, Int)] = []
  for i, entry in wt_all_manifest_entries(manifest) {
    if max_files >= 0 && i >= max_files {
      break
    }
    if !is_safe_relative_path(entry.rel_path) {
      return Err(
        WorkspaceScopeError("unsafe source path during copy: " + entry.rel_path),
      )
    }
    let st = match stat_confined(canon_src, entry.rel_path) {
      Ok(s) => s
      Err(WorkspaceScopeError(msg)) =>
        return Err(
          WorkspaceScopeError(
            "unsafe source path during copy: " + entry.rel_path + " (" + msg + ")",
          ),
        )
      Err(e) => return Err(e)
    }
    if st.kind == 3 || st.dev_id != st.base_dev_id {
      return Err(
        WorkspaceScopeError("unsafe source path during copy: " + entry.rel_path),
      )
    }
    let expected_kind = if entry.kind == "dir" { 2 } else { 1 }
    if st.mode != entry.mode || st.kind != expected_kind {
      return Err(
        StaleGeneration(
          "source metadata changed during copy: " + entry.rel_path,
        ),
      )
    }
    if entry.kind == "dir" {
      match mkdir_confined(canon_dst, entry.rel_path, mode=0o700) {
        Ok(_) => dirs.push((entry.rel_path, st.mode))
        Err(e) => return Err(e)
      }
    } else {
      let bytes = match
        read_file_confined(
          canon_src,
          entry.rel_path,
          max_bytes=wt_max_staged_file_bytes.to_int(),
        ) {
        Ok(data) => data
        Err(e) => return Err(e)
      }
      if bytes.length().to_int64() != entry.size_bytes ||
        bytes_to_hex(sha256_bytes(bytes)) != entry.sha256 {
        return Err(
          StaleGeneration(
            "source content changed during copy: " + entry.rel_path,
          ),
        )
      }
      match
        write_file_confined(canon_dst, entry.rel_path, bytes, mode=st.mode) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  // Apply final nested directory modes bottom-up after creating and syncing all
  // children, and fsync every modified directory (propagating any error).
  for i = dirs.length() - 1; i >= 0; i = i - 1 {
    let (rel_dir, mode) = dirs[i]
    match chmod_fsync_confined(canon_dst, rel_dir, mode) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    match fsync_path(path_join(canon_dst, rel_dir)) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  // Apply recorded root directory mode instead of hardcoding 0755, then fsync root.
  let target_root_mode = if manifest.root_mode >= 0 &&
    manifest.root_mode <= 0o7777 {
    manifest.root_mode
  } else {
    0o755
  }
  match chmod_fsync_confined(canon_dst, "", target_root_mode) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  fsync_path(canon_dst)
}

///|
fn wt_pad_gen_number(n : Int64) -> String {
  let raw = n.to_string()
  let sb = StringBuilder()
  let pad = 6 - raw.length()
  for _i = 0; _i < pad; _i = _i + 1 {
    sb.write_char('0')
  }
  sb.write_string(raw)
  sb.to_string()
}

///|
fn wt_parse_gen_dir_name(name : String) -> Int64? {
  match wt_strip_prefix(name, "gen-") {
    Some(rest) =>
      match wt_parse_int64(rest) {
        Some(n) => if n > 0L { Some(n) } else { None }
        None => None
      }
    None => None
  }
}

///|
fn wt_parse_ckpt_dir_name(name : String) -> Int64? {
  match wt_strip_prefix(name, "ckpt-") {
    Some(rest) =>
      match wt_parse_int64(rest) {
        Some(n) => if n > 0L { Some(n) } else { None }
        None => None
      }
    None => None
  }
}

///|
fn wt_parse_kv_lines(content : String) -> Map[String, String] {
  let kv : Map[String, String] = Map([])
  for raw_line in content.split("\n") {
    let line = wt_trim(raw_line.to_owned())
    if line.length() == 0 {
      continue
    }
    let chars = line.to_array()
    let mut eq_idx = -1
    for i = 0; i < chars.length(); i = i + 1 {
      if chars[i] == '=' {
        eq_idx = i
        break
      }
    }
    if eq_idx > 0 {
      let ksb = StringBuilder()
      for i = 0; i < eq_idx; i = i + 1 {
        ksb.write_char(chars[i])
      }
      let vsb = StringBuilder()
      for i = eq_idx + 1; i < chars.length(); i = i + 1 {
        vsb.write_char(chars[i])
      }
      kv[ksb.to_string()] = vsb.to_string()
    }
  }
  kv
}

// ============================================================================
// Manifest & Staged Workspace Types (`SRC-006`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct ManifestEntry {
  rel_path : String
  kind : String
  mode : Int32
  size_bytes : Int64
  mtime_ns : Int64
  sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct DirectoryManifest {
  root_path : String
  dev_id : Int64
  root_mode : Int
  entries : Array[ManifestEntry]
  directories : Array[ManifestEntry]
  manifest_digest : String
  registration_path : String
}

///|
#derive(Eq, Debug)
pub(all) struct StagedRegistration {
  origin_dir : String
  staged_dir : String
  origin_dev_id : Int64
  staged_dev_id : Int64
  staged_at_ms : Int64
  baseline : DirectoryManifest
}

///|
#derive(Eq, Debug)
pub(all) enum ConflictKind {
  OriginAdded
  OriginAddedBothPresent
  OriginModified
  BothModified
  OriginModifiedStagedDeleted
  OriginDeleted
  OriginDeletedStagedModified
  BothDeleted
}

///|
pub fn ConflictKind::label(self : ConflictKind) -> String {
  match self {
    OriginAdded => "origin_added"
    OriginAddedBothPresent => "origin_added_both_present"
    OriginModified => "origin_modified"
    BothModified => "both_modified"
    OriginModifiedStagedDeleted => "origin_modified_staged_deleted"
    OriginDeleted => "origin_deleted"
    OriginDeletedStagedModified => "origin_deleted_staged_modified"
    BothDeleted => "both_deleted"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct DiffConflict {
  rel_path : String
  kind : ConflictKind
  baseline_sha256 : String
  origin_sha256 : String
  staged_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct StagedDiff {
  added : Array[String]
  modified : Array[String]
  deleted : Array[String]
  conflicts : Array[DiffConflict]
  origin_manifest : DirectoryManifest
  staged_manifest : DirectoryManifest
  plan_digest : String
}

// ============================================================================
// Recursive Content + Metadata Scanner (`SRC-006`)
// ============================================================================

///|
fn wt_scan_dir_rec(
  canon_root : String,
  cur_dir : String,
  rel_prefix : String,
  root_dev_id : Int64,
  dev_probe : (String) -> Result[Int64, DreamscapeError],
  entries : Array[ManifestEntry],
) -> Result[Unit, DreamscapeError] {
  let children = match list_dir_confined(canon_root, rel_dir=rel_prefix) {
    Ok(xs) => xs
    Err(e) => return Err(e)
  }
  for name in children {
    if name == ".git" {
      return Err(
        WorkspaceScopeError(
          "Git directory/metadata is unsupported for unmanaged copy staging; use linked worktree: " +
          path_join(cur_dir, name),
        ),
      )
    }
    if !(wt_is_safe_name_component(name)) {
      return Err(
        WorkspaceScopeError("unsafe path component in directory scan: " + name),
      )
    }
    let rel_path = if rel_prefix.length() == 0 {
      name
    } else {
      rel_prefix + "/" + name
    }
    if !(is_safe_relative_path(rel_path)) {
      return Err(
        WorkspaceScopeError(
          "escaping or unsafe relative path rejected: " + rel_path,
        ),
      )
    }
    let full_path = path_join(cur_dir, name)
    let st = match stat_confined(canon_root, rel_path) {
      Ok(s) => s
      Err(StorageError(_)) =>
        return Err(
          StorageError("entry disappeared during manifest scan: " + rel_path),
        )
      Err(e) => return Err(e)
    }
    if st.kind == 3 {
      return Err(
        WorkspaceScopeError(
          "symlink rejected in staged directory tree: " + rel_path,
        ),
      )
    }
    if st.kind == 4 {
      return Err(
        WorkspaceScopeError(
          "unsupported special file rejected in staged directory tree: " +
          rel_path,
        ),
      )
    }
    if st.dev_id != st.base_dev_id {
      return Err(
        WorkspaceScopeError(
          "nested mount boundary detected (dev_id changed from " +
          st.base_dev_id.to_string() +
          " to " +
          st.dev_id.to_string() +
          ") at: " +
          rel_path,
        ),
      )
    }
    let entry_dev = match dev_probe(full_path) {
      Ok(d) => d
      Err(e) => return Err(e)
    }
    if entry_dev != root_dev_id {
      return Err(
        WorkspaceScopeError(
          "nested mount boundary detected (dev_id changed from " +
          root_dev_id.to_string() +
          " to " +
          entry_dev.to_string() +
          ") at: " +
          rel_path,
        ),
      )
    }
    let mode = st.mode
    let mtime_ns = if st.kind == 2 { 0L } else { st.mtime_ns }
    if st.kind == 2 {
      entries.push({
        rel_path,
        kind: "dir",
        mode,
        size_bytes: 0L,
        mtime_ns,
        sha256: sha256_hex(""),
      })
      match
        wt_scan_dir_rec(
          canon_root,
          full_path,
          rel_path,
          root_dev_id,
          dev_probe,
          entries,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else {
      let data = match
        read_file_confined(
          canon_root,
          rel_path,
          max_bytes=wt_max_staged_file_bytes.to_int(),
        ) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      entries.push({
        rel_path,
        kind: "file",
        mode,
        size_bytes: data.length().to_int64(),
        mtime_ns,
        sha256: bytes_to_hex(sha256_bytes(data)),
      })
    }
  }
  Ok(())
}

///|
pub fn scan_directory_manifest_with_dev_probe(
  root_dir : String,
  dev_probe : (String) -> Result[Int64, DreamscapeError],
) -> Result[DirectoryManifest, DreamscapeError] {
  if root_dir.length() == 0 || wt_has_nul(root_dir) {
    return Err(InvalidInput("root_dir must be non-empty"))
  }
  // Reject explicit escaping segments in the requested root string itself.
  for part in root_dir.split("/") {
    let seg = part.to_owned()
    if seg == ".." {
      return Err(
        WorkspaceScopeError(
          "escaping path segment '..' rejected in root_dir: " + root_dir,
        ),
      )
    }
  }
  if wt_basename(root_dir) == ".git" {
    return Err(
      WorkspaceScopeError(
        "Git directory cannot be staged in unmanaged copy mode: " + root_dir,
      ),
    )
  }
  let canon_root = match wt_canonicalize_existing_dir(root_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if wt_basename(canon_root) == ".git" {
    return Err(
      WorkspaceScopeError(
        "Git directory cannot be staged in unmanaged copy mode: " + canon_root,
      ),
    )
  }
  let root_dev_id = match dev_probe(canon_root) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let root_mode = match file_mode(canon_root) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let entries : Array[ManifestEntry] = []
  match
    wt_scan_dir_rec(canon_root, canon_root, "", root_dev_id, dev_probe, entries) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  entries.sort_by(fn(a, b) { wt_lexical_compare(a.rel_path, b.rel_path) })
  let manifest_digest = wt_compute_manifest_digest(entries, root_mode~)
  Ok({
    root_path: canon_root,
    dev_id: root_dev_id,
    root_mode,
    entries: entries.filter(fn(entry) { entry.kind == "file" }),
    directories: entries.filter(fn(entry) { entry.kind == "dir" }),
    manifest_digest,
    registration_path: "",
  })
}

///|
pub fn scan_directory_manifest(
  root_dir : String,
) -> Result[DirectoryManifest, DreamscapeError] {
  scan_directory_manifest_with_dev_probe(root_dir, fn(p) {
    match stat_mount(p) {
      Ok(st) => Ok(st.dev_id)
      Err(e) => Err(e)
    }
  })
}

// ============================================================================
// Registration Persistence & Staging (`SRC-006`)
// ============================================================================

///|
pub fn save_staged_registration(
  reg_file : String,
  reg : StagedRegistration,
) -> Result[Unit, DreamscapeError] {
  let sb = StringBuilder()
  let format_version = wt_manifest_format_version(reg.baseline)
  let legacy = format_version == 1
  if format_version == 1 {
    sb.write_string("SELUNE_STAGE_REG_V1\n")
  } else if format_version == 2 {
    sb.write_string("SELUNE_STAGE_REG_V2\n")
  } else {
    sb.write_string("SELUNE_STAGE_REG_V3\n")
  }
  sb.write_string("origin_dir=")
  sb.write_string(reg.origin_dir)
  sb.write_char('\n')
  sb.write_string("staged_dir=")
  sb.write_string(reg.staged_dir)
  sb.write_char('\n')
  sb.write_string("origin_dev_id=")
  sb.write_string(reg.origin_dev_id.to_string())
  sb.write_char('\n')
  sb.write_string("staged_dev_id=")
  sb.write_string(reg.staged_dev_id.to_string())
  sb.write_char('\n')
  sb.write_string("staged_at_ms=")
  sb.write_string(reg.staged_at_ms.to_string())
  sb.write_char('\n')
  if format_version == 3 {
    sb.write_string("root_mode=")
    sb.write_string(reg.baseline.root_mode.to_string())
    sb.write_char('\n')
  }
  sb.write_string("manifest_digest=")
  sb.write_string(reg.baseline.manifest_digest)
  sb.write_char('\n')
  sb.write_string("entry_count=")
  sb.write_string(wt_manifest_entry_count(reg.baseline).to_string())
  sb.write_char('\n')
  for e in wt_all_manifest_entries(reg.baseline) {
    sb.write_string("ENTRY ")
    if !legacy {
      sb.write_string(e.kind)
      sb.write_char(' ')
      sb.write_string(e.mode.to_string())
      sb.write_char(' ')
    }
    sb.write_string(e.size_bytes.to_string())
    sb.write_char(' ')
    sb.write_string(e.mtime_ns.to_string())
    sb.write_char(' ')
    sb.write_string(e.sha256)
    sb.write_char(' ')
    sb.write_string(e.rel_path)
    sb.write_char('\n')
  }
  write_file_atomic(reg_file, sb.to_string(), mode=0o600)
}

///|
fn wt_parse_reg_entry_line(
  rest : String,
  legacy : Bool,
) -> Result[ManifestEntry, DreamscapeError] {
  let fields = if legacy { 3 } else { 5 }
  let chars = rest.to_array()
  let spaces : Array[Int] = []
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == ' ' {
      spaces.push(i)
      if spaces.length() == fields {
        break
      }
    }
  }
  if spaces.length() != fields {
    return Err(CorruptStorage("malformed ENTRY line in registration file"))
  }
  fn slice_str(a : Int, b : Int) -> String {
    let sb = StringBuilder()
    for i = a; i < b; i = i + 1 {
      sb.write_char(chars[i])
    }
    sb.to_string()
  }
  let pos = if legacy { 0 } else { 2 }
  let kind = if legacy { "file" } else { slice_str(0, spaces[0]) }
  let mode = if legacy {
    -1
  } else {
    match wt_parse_int(slice_str(spaces[0] + 1, spaces[1])) {
      Some(m) if m >= 0 && m <= 0o7777 => m
      _ => return Err(CorruptStorage("invalid mode in registration"))
    }
  }
  let start = if legacy { 0 } else { spaces[1] + 1 }
  let sz_str = slice_str(start, spaces[pos])
  let mt_str = slice_str(spaces[pos] + 1, spaces[pos + 1])
  let sha = slice_str(spaces[pos + 1] + 1, spaces[pos + 2])
  let rel = slice_str(spaces[pos + 2] + 1, chars.length())
  let size_bytes = match wt_parse_int64(sz_str) {
    Some(v) => v
    None => return Err(CorruptStorage("invalid size_bytes in registration"))
  }
  let mtime_ns = match wt_parse_int64(mt_str) {
    Some(v) => v
    None => return Err(CorruptStorage("invalid mtime_ns in registration"))
  }
  if !is_safe_relative_path(rel) ||
    sha.length() != 64 ||
    (kind != "file" && kind != "dir") {
    return Err(CorruptStorage("invalid entry path or sha256 in registration"))
  }
  Ok({ rel_path: rel, kind, mode, size_bytes, mtime_ns, sha256: sha, })
}

///|
fn wt_load_raw_registration(
  reg_file : String,
) -> Result[StagedRegistration, DreamscapeError] {
  let raw = match read_file_text(reg_file) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let lines : Array[String] = []
  for part in raw.split("\n") {
    let l = part.to_owned()
    if l.length() > 0 {
      lines.push(l)
    }
  }
  if lines.length() == 0 ||
    (
      lines[0] != "SELUNE_STAGE_REG_V1" &&
      lines[0] != "SELUNE_STAGE_REG_V2" &&
      lines[0] != "SELUNE_STAGE_REG_V3"
    ) {
    return Err(CorruptStorage("invalid registration header in " + reg_file))
  }
  let format_version = if lines[0] == "SELUNE_STAGE_REG_V1" {
    1
  } else if lines[0] == "SELUNE_STAGE_REG_V2" {
    2
  } else {
    3
  }
  let legacy = format_version == 1
  let kv : Map[String, String] = Map([])
  let entries : Array[ManifestEntry] = []
  for i = 1; i < lines.length(); i = i + 1 {
    let line = lines[i]
    match wt_strip_prefix(line, "ENTRY ") {
      Some(rest) =>
        match wt_parse_reg_entry_line(rest, legacy) {
          Ok(e) => entries.push(e)
          Err(err) => return Err(err)
        }
      None => {
        let chars = line.to_array()
        let mut eq_idx = -1
        for j = 0; j < chars.length(); j = j + 1 {
          if chars[j] == '=' {
            eq_idx = j
            break
          }
        }
        if eq_idx > 0 {
          let ksb = StringBuilder()
          for j = 0; j < eq_idx; j = j + 1 {
            ksb.write_char(chars[j])
          }
          let vsb = StringBuilder()
          for j = eq_idx + 1; j < chars.length(); j = j + 1 {
            vsb.write_char(chars[j])
          }
          kv[ksb.to_string()] = vsb.to_string()
        }
      }
    }
  }
  let origin_dir = match kv.get("origin_dir") {
    Some(v) => v
    None => return Err(CorruptStorage("missing origin_dir in registration"))
  }
  let staged_dir = match kv.get("staged_dir") {
    Some(v) => v
    None => return Err(CorruptStorage("missing staged_dir in registration"))
  }
  let origin_dev_id = match kv.get("origin_dev_id") {
    Some(v) =>
      match wt_parse_int64(v) {
        Some(n) => n
        None => return Err(CorruptStorage("invalid origin_dev_id"))
      }
    None => return Err(CorruptStorage("missing origin_dev_id"))
  }
  let staged_dev_id = match kv.get("staged_dev_id") {
    Some(v) =>
      match wt_parse_int64(v) {
        Some(n) => n
        None => return Err(CorruptStorage("invalid staged_dev_id"))
      }
    None => return Err(CorruptStorage("missing staged_dev_id"))
  }
  let staged_at_ms = match kv.get("staged_at_ms") {
    Some(v) =>
      match wt_parse_int64(v) {
        Some(n) => n
        None => return Err(CorruptStorage("invalid staged_at_ms"))
      }
    None => return Err(CorruptStorage("missing staged_at_ms"))
  }
  let expected_digest = match kv.get("manifest_digest") {
    Some(v) => v
    None => return Err(CorruptStorage("missing manifest_digest"))
  }
  let expected_count = match kv.get("entry_count") {
    Some(v) =>
      match wt_parse_int(v) {
        Some(n) => n
        None => return Err(CorruptStorage("invalid entry_count"))
      }
    None => return Err(CorruptStorage("missing entry_count"))
  }
  let root_mode = if format_version == 3 {
    match kv.get("root_mode") {
      Some(v) =>
        match wt_parse_int(v) {
          Some(m) if m >= 0 && m <= 0o7777 => m
          _ => return Err(CorruptStorage("invalid root_mode in registration"))
        }
      None => return Err(CorruptStorage("missing root_mode in registration"))
    }
  } else {
    -1
  }
  if entries.length() != expected_count {
    return Err(CorruptStorage("registration entry_count mismatch"))
  }
  entries.sort_by(fn(a, b) { wt_lexical_compare(a.rel_path, b.rel_path) })
  let recomputed = wt_compute_manifest_digest(entries, root_mode~, legacy~)
  if !(constant_time_eq_str(recomputed, expected_digest)) {
    return Err(CorruptStorage("registration manifest_digest mismatch"))
  }
  Ok({
    origin_dir,
    staged_dir,
    origin_dev_id,
    staged_dev_id,
    staged_at_ms,
    baseline: {
      root_path: origin_dir,
      dev_id: origin_dev_id,
      root_mode,
      entries: entries.filter(fn(entry) { entry.kind == "file" }),
      directories: entries.filter(fn(entry) { entry.kind == "dir" }),
      manifest_digest: recomputed,
      registration_path: reg_file,
    },
  })
}

///|
fn wt_baseline_binding(
  registration_path : String,
  staged_dir : String,
  baseline_digest : String,
) -> String {
  sha256_hex(
    registration_path + "\u0000" + staged_dir + "\u0000" + baseline_digest,
  )
}

///|
pub fn load_staged_registration(
  reg_file : String,
) -> Result[StagedRegistration, DreamscapeError] {
  let reg = match wt_load_raw_registration(reg_file) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let gens_dir = parent_dir(reg.origin_dir)
  if wt_basename(gens_dir) != "generations" ||
    wt_parse_gen_dir_name(wt_basename(reg.origin_dir)) is None {
    return Ok(reg)
  }
  let (name, number, digest) = match
    wt_read_current_gen_pointer(parent_dir(gens_dir)) {
    Ok(p) => p
    Err(_) => return Ok(reg)
  }
  if wt_basename(reg.origin_dir) == name {
    return Ok(reg)
  }
  let marker = match read_file_text(wt_gen_marker_path(gens_dir, name)) {
    Ok(text) => wt_parse_kv_lines(text)
    Err(_) => return Ok(reg)
  }
  let binding = wt_baseline_binding(
    reg_file,
    reg.staged_dir,
    reg.baseline.manifest_digest,
  )
  match marker.get("baseline_binding") {
    Some(record) if constant_time_eq_str(record, binding) => ()
    _ => return Ok(reg)
  }
  let committed = match wt_verify_managed_generation(gens_dir, name, number) {
    Ok(m) if constant_time_eq_str(m.manifest_digest, digest) => m
    _ =>
      return Err(CorruptStorage("could not verify committed staged baseline"))
  }
  Ok({
    ..reg,
    origin_dir: committed.root_path,
    origin_dev_id: committed.dev_id,
    baseline: { ..committed, registration_path: reg_file, },
  })
}

///|
pub fn stage_directory(
  origin_dir : String,
  staged_dir : String,
  reg_file : String,
) -> Result[StagedRegistration, DreamscapeError] {
  if origin_dir.length() == 0 || staged_dir.length() == 0 || reg_file.length() == 0 {
    return Err(
      InvalidInput("origin_dir, staged_dir, and reg_file must be non-empty"),
    )
  }
  // Scan & validate origin COMPLETELY before creating staged_dir or reg_file!
  let baseline = match scan_directory_manifest(origin_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if is_symlink(staged_dir) {
    return Err(
      WorkspaceScopeError("staged_dir cannot be a symlink: " + staged_dir),
    )
  }
  let norm_staged_req = match wt_normalize_abs_path(staged_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if wt_paths_overlap(baseline.root_path, norm_staged_req) {
    return Err(
      WorkspaceScopeError(
        "staged_dir and origin_dir must not overlap: " +
        baseline.root_path +
        " vs " +
        norm_staged_req,
      ),
    )
  }
  if path_exists(norm_staged_req) {
    if !(is_dir(norm_staged_req)) {
      return Err(
        WorkspaceScopeError("staged_dir exists and is not a directory: " + norm_staged_req),
      )
    }
    let existing = match list_dir(norm_staged_req) {
      Ok(xs) => xs
      Err(e) => return Err(e)
    }
    if existing.length() > 0 {
      return Err(
        WorkspaceScopeError(
          "staged_dir already exists and is non-empty: " + norm_staged_req,
        ),
      )
    }
  }
  match mkdir_p(norm_staged_req, mode=0o700) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_staged = match wt_canonicalize_existing_dir(norm_staged_req) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if wt_paths_overlap(baseline.root_path, canon_staged) {
    return Err(
      WorkspaceScopeError(
        "canonical staged_dir and origin_dir overlap: " +
        baseline.root_path +
        " vs " +
        canon_staged,
      ),
    )
  }
  match wt_copy_tree_synced(baseline.root_path, canon_staged, baseline) {
    Ok(_) => ()
    Err(e) => {
      ignore(wt_remove_tree_safe(canon_staged, canon_staged))
      return Err(e)
    }
  }
  let staged_stat = match stat_mount(canon_staged) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let reg : StagedRegistration = {
    origin_dir: baseline.root_path,
    staged_dir: canon_staged,
    origin_dev_id: baseline.dev_id,
    staged_dev_id: staged_stat.dev_id,
    staged_at_ms: clock_realtime_ms(),
    baseline: { ..baseline, registration_path: reg_file, },
  }
  match save_staged_registration(reg_file, reg) {
    Ok(_) => Ok(reg)
    Err(e) => Err(e)
  }
}

// ============================================================================
// Read-Only Staged Workspace Diff (`SRC-006`) — ZERO Writes to Origin
// ============================================================================

///|
fn wt_entry_content_equal(a : ManifestEntry, b : ManifestEntry) -> Bool {
  a.kind == b.kind &&
  a.mode == b.mode &&
  a.size_bytes == b.size_bytes &&
  a.sha256 == b.sha256
}

///|
fn wt_compute_diff_plan_digest(
  baseline_digest : String,
  origin_digest : String,
  staged_digest : String,
  added : Array[String],
  modified : Array[String],
  deleted : Array[String],
  conflicts : Array[DiffConflict],
  staged_map : Map[String, ManifestEntry],
) -> String {
  let sb = StringBuilder()
  sb.write_string("SELUNE_DIFF_PLAN_V1\n")
  sb.write_string("baseline=")
  sb.write_string(baseline_digest)
  sb.write_string("\norigin=")
  sb.write_string(origin_digest)
  sb.write_string("\nstaged=")
  sb.write_string(staged_digest)
  sb.write_char('\n')
  for p in added {
    sb.write_string("A:")
    sb.write_string(p)
    match staged_map.get(p) {
      Some(e) => {
        sb.write_char(':')
        sb.write_string(e.sha256)
      }
      None => ()
    }
    sb.write_char('\n')
  }
  for p in modified {
    sb.write_string("M:")
    sb.write_string(p)
    match staged_map.get(p) {
      Some(e) => {
        sb.write_char(':')
        sb.write_string(e.sha256)
      }
      None => ()
    }
    sb.write_char('\n')
  }
  for p in deleted {
    sb.write_string("D:")
    sb.write_string(p)
    sb.write_char('\n')
  }
  for c in conflicts {
    sb.write_string("C:")
    sb.write_string(c.rel_path)
    sb.write_char(':')
    sb.write_string(c.kind.label())
    sb.write_char(':')
    sb.write_string(c.baseline_sha256)
    sb.write_char(':')
    sb.write_string(c.origin_sha256)
    sb.write_char(':')
    sb.write_string(c.staged_sha256)
    sb.write_char('\n')
  }
  sha256_hex(sb.to_string())
}

///|
fn wt_manifest_format_version(manifest : DirectoryManifest) -> Int {
  if constant_time_eq_str(
      wt_compute_manifest_digest(manifest.entries, legacy=true),
      manifest.manifest_digest,
    ) {
    1
  } else if manifest.root_mode < 0 &&
    constant_time_eq_str(
      wt_compute_manifest_digest(
        wt_all_manifest_entries(manifest),
        root_mode=-1,
      ),
      manifest.manifest_digest,
    ) {
    2
  } else {
    3
  }
}

///|
fn wt_upgrade_baseline(
  baseline : DirectoryManifest,
  live_origin : DirectoryManifest,
) -> Result[DirectoryManifest, DreamscapeError] {
  let version = wt_manifest_format_version(baseline)
  if version == 3 {
    return Ok(baseline)
  }
  // V1/V2 omitted directory or root_mode metadata. Read from the verified baseline tree.
  let old_tree = if live_origin.root_path == baseline.root_path {
    live_origin
  } else {
    match scan_directory_manifest(baseline.root_path) {
      Ok(m) => m
      Err(_) =>
        return Err(
          StaleGeneration(
            "legacy baseline tree is unavailable; stage the workspace again",
          ),
        )
    }
  }
  let expected_count = if version == 1 {
    baseline.entries.length()
  } else {
    wt_manifest_entry_count(baseline)
  }
  if !wt_completion_matches(
      old_tree,
      baseline.manifest_digest,
      expected_count,
      version,
    ) {
    return Err(
      StaleGeneration(
        "legacy baseline tree has changed; stage the workspace again",
      ),
    )
  }
  Ok(old_tree)
}

///|
pub fn diff_staged_workspace(
  origin_dir : String,
  staged_dir : String,
  baseline : DirectoryManifest,
) -> Result[StagedDiff, DreamscapeError] {
  let origin_manifest = match scan_directory_manifest(origin_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let staged_manifest = match scan_directory_manifest(staged_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }

  let baseline = match wt_upgrade_baseline(baseline, origin_manifest) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let base_map : Map[String, ManifestEntry] = Map([])
  let orig_map : Map[String, ManifestEntry] = Map([])
  let stag_map : Map[String, ManifestEntry] = Map([])
  let all_set : Map[String, Bool] = Map([])
  let all_paths : Array[String] = []

  for e in wt_all_manifest_entries(baseline) {
    base_map[e.rel_path] = e
    if !(all_set.contains(e.rel_path)) {
      all_set[e.rel_path] = true
      all_paths.push(e.rel_path)
    }
  }
  for e in wt_all_manifest_entries(origin_manifest) {
    orig_map[e.rel_path] = e
    if !(all_set.contains(e.rel_path)) {
      all_set[e.rel_path] = true
      all_paths.push(e.rel_path)
    }
  }
  for e in wt_all_manifest_entries(staged_manifest) {
    stag_map[e.rel_path] = e
    if !(all_set.contains(e.rel_path)) {
      all_set[e.rel_path] = true
      all_paths.push(e.rel_path)
    }
  }
  all_paths.sort_by(wt_lexical_compare)

  let added : Array[String] = []
  let modified : Array[String] = []
  let deleted : Array[String] = []
  let conflicts : Array[DiffConflict] = []

  if baseline.root_mode >= 0 {
    let orig_root_same = origin_manifest.root_mode == baseline.root_mode
    let stag_root_same = staged_manifest.root_mode == baseline.root_mode
    if orig_root_same && !stag_root_same {
      modified.push(".")
    } else if !orig_root_same && stag_root_same {
      conflicts.push({
        rel_path: ".",
        kind: OriginModified,
        baseline_sha256: sha256_hex("root_mode:" + baseline.root_mode.to_string()),
        origin_sha256: sha256_hex(
          "root_mode:" + origin_manifest.root_mode.to_string(),
        ),
        staged_sha256: sha256_hex(
          "root_mode:" + staged_manifest.root_mode.to_string(),
        ),
      })
    } else if !orig_root_same && !stag_root_same {
      conflicts.push({
        rel_path: ".",
        kind: BothModified,
        baseline_sha256: sha256_hex("root_mode:" + baseline.root_mode.to_string()),
        origin_sha256: sha256_hex(
          "root_mode:" + origin_manifest.root_mode.to_string(),
        ),
        staged_sha256: sha256_hex(
          "root_mode:" + staged_manifest.root_mode.to_string(),
        ),
      })
    }
  }

  for rel in all_paths {
    match (base_map.get(rel), orig_map.get(rel), stag_map.get(rel)) {
      (None, None, Some(_)) => added.push(rel)
      (None, Some(o), None) =>
        conflicts.push({
          rel_path: rel,
          kind: OriginAdded,
          baseline_sha256: "",
          origin_sha256: o.sha256,
          staged_sha256: "",
        })
      (None, Some(o), Some(s)) =>
        conflicts.push({
          rel_path: rel,
          kind: OriginAddedBothPresent,
          baseline_sha256: "",
          origin_sha256: o.sha256,
          staged_sha256: s.sha256,
        })
      (Some(b), Some(o), Some(s)) => {
        let orig_same = wt_entry_content_equal(o, b)
        let stag_same = wt_entry_content_equal(s, b)
        if orig_same && stag_same {
          ()
        } else if orig_same && !(stag_same) {
          modified.push(rel)
        } else if !(orig_same) && stag_same {
          conflicts.push({
            rel_path: rel,
            kind: OriginModified,
            baseline_sha256: b.sha256,
            origin_sha256: o.sha256,
            staged_sha256: s.sha256,
          })
        } else {
          conflicts.push({
            rel_path: rel,
            kind: BothModified,
            baseline_sha256: b.sha256,
            origin_sha256: o.sha256,
            staged_sha256: s.sha256,
          })
        }
      }
      (Some(b), Some(o), None) =>
        if wt_entry_content_equal(o, b) {
          deleted.push(rel)
        } else {
          conflicts.push({
            rel_path: rel,
            kind: OriginModifiedStagedDeleted,
            baseline_sha256: b.sha256,
            origin_sha256: o.sha256,
            staged_sha256: "",
          })
        }
      (Some(b), None, Some(s)) =>
        if wt_entry_content_equal(s, b) {
          conflicts.push({
            rel_path: rel,
            kind: OriginDeleted,
            baseline_sha256: b.sha256,
            origin_sha256: "",
            staged_sha256: s.sha256,
          })
        } else {
          conflicts.push({
            rel_path: rel,
            kind: OriginDeletedStagedModified,
            baseline_sha256: b.sha256,
            origin_sha256: "",
            staged_sha256: s.sha256,
          })
        }
      (Some(b), None, None) =>
        conflicts.push({
          rel_path: rel,
          kind: BothDeleted,
          baseline_sha256: b.sha256,
          origin_sha256: "",
          staged_sha256: "",
        })
      (None, None, None) => ()
    }
  }

  let plan_digest = wt_compute_diff_plan_digest(
    baseline.manifest_digest,
    origin_manifest.manifest_digest,
    staged_manifest.manifest_digest,
    added,
    modified,
    deleted,
    conflicts,
    stag_map,
  )
  Ok({
    added,
    modified,
    deleted,
    conflicts,
    origin_manifest,
    staged_manifest,
    plan_digest,
  })
}

// ============================================================================
// Managed Origin Atomic Generation Publication & Crash Recovery (`SRC-007`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum PublicationBarrier {
  NoFault
  CrashDuringTreeCopy
  CrashAfterTreeBeforeMark
  CrashAfterMarkBeforeSwap
  CrashAfterSwapBeforeDirSync
}

///|
#derive(Eq, Debug)
pub(all) enum FlushStatus {
  Committed
  UncertainPostSwitch(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ManagedFlushResult {
  managed_root : String
  previous_generation : String
  new_generation : String
  new_gen_number : Int64
  new_generation_dir : String
  new_manifest : DirectoryManifest
  diff : StagedDiff
  status : FlushStatus
}

///|
#derive(Eq, Debug)
pub(all) enum GenerationHealth {
  CommittedCurrent
  CompletePrior
  CompleteProposed
  IncompletePartial
}

///|
#derive(Eq, Debug)
pub(all) struct GenerationStatus {
  name : String
  gen_number : Int64
  path : String
  health : GenerationHealth
  manifest_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ManagedRecoveryReport {
  managed_root : String
  committed_generation : String
  committed_gen_number : Int64
  committed_digest : String
  committed_dir : String
  prior_complete_generations : Array[GenerationStatus]
  proposed_complete_generations : Array[GenerationStatus]
  incomplete_generations : Array[GenerationStatus]
  all_generations : Array[GenerationStatus]
}

///|
fn wt_gen_marker_path(gens_dir : String, gen_name : String) -> String {
  path_join(gens_dir, gen_name + ".complete.sha256")
}

///|
fn wt_write_gen_complete_marker(
  gens_dir : String,
  gen_name : String,
  gen_number : Int64,
  manifest : DirectoryManifest,
  baseline_binding~ : String = "",
) -> Result[Unit, DreamscapeError] {
  let sb = StringBuilder()
  sb.write_string("SELUNE_GEN_COMPLETE_V3\n")
  sb.write_string("generation_name=")
  sb.write_string(gen_name)
  sb.write_char('\n')
  sb.write_string("generation_number=")
  sb.write_string(gen_number.to_string())
  sb.write_char('\n')
  sb.write_string("root_mode=")
  sb.write_string(manifest.root_mode.to_string())
  sb.write_char('\n')
  sb.write_string("manifest_digest=")
  sb.write_string(manifest.manifest_digest)
  sb.write_char('\n')
  sb.write_string("entry_count=")
  sb.write_string(wt_manifest_entry_count(manifest).to_string())
  sb.write_char('\n')
  if baseline_binding.length() > 0 {
    sb.write_string("baseline_binding=")
    sb.write_string(baseline_binding)
    sb.write_char('\n')
  }
  write_file_atomic(
    wt_gen_marker_path(gens_dir, gen_name),
    sb.to_string(),
    mode=0o644,
  )
}

///|
fn wt_verify_managed_generation(
  gens_dir : String,
  gen_name : String,
  expected_gen_num : Int64,
) -> Result[DirectoryManifest, DreamscapeError] {
  let gen_dir = path_join(gens_dir, gen_name)
  let marker_path = wt_gen_marker_path(gens_dir, gen_name)
  if !(is_dir(gen_dir)) || !(is_file(marker_path)) {
    return Err(
      CorruptStorage("generation missing directory or completion marker: " + gen_name),
    )
  }
  let raw_marker = match read_file_text(marker_path) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let format_version = if wt_starts_with(raw_marker, "SELUNE_GEN_COMPLETE_V1\n") {
    1
  } else if wt_starts_with(raw_marker, "SELUNE_GEN_COMPLETE_V2\n") {
    2
  } else if wt_starts_with(raw_marker, "SELUNE_GEN_COMPLETE_V3\n") {
    3
  } else {
    return Err(CorruptStorage("invalid generation marker header"))
  }
  let kv = wt_parse_kv_lines(raw_marker)
  match kv.get("generation_name") {
    Some(n) => if n != gen_name { return Err(CorruptStorage("marker name mismatch")) }
    None => return Err(CorruptStorage("missing generation_name in marker"))
  }
  match kv.get("generation_number") {
    Some(ns) =>
      match wt_parse_int64(ns) {
        Some(n) =>
          if n != expected_gen_num {
            return Err(CorruptStorage("marker number mismatch"))
          }
        None => return Err(CorruptStorage("invalid generation_number"))
      }
    None => return Err(CorruptStorage("missing generation_number in marker"))
  }
  let marker_digest = match kv.get("manifest_digest") {
    Some(d) => d
    None => return Err(CorruptStorage("missing manifest_digest in marker"))
  }
  let marker_count = match kv.get("entry_count") {
    Some(cs) =>
      match wt_parse_int(cs) {
        Some(c) => c
        None => return Err(CorruptStorage("invalid entry_count in marker"))
      }
    None => return Err(CorruptStorage("missing entry_count in marker"))
  }
  let actual = match scan_directory_manifest(gen_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !wt_completion_matches(actual, marker_digest, marker_count, format_version) {
    return Err(
      CorruptStorage(
        "generation content does not match completion marker: " + gen_name,
      ),
    )
  }
  Ok({ ..actual, manifest_digest: marker_digest, })
}

///|
fn wt_read_current_gen_pointer(
  managed_root : String,
) -> Result[(String, Int64, String), DreamscapeError] {
  let ptr_path = path_join(managed_root, "current.gen")
  if !(is_file(ptr_path)) {
    return Err(
      UnsupportedOperation(
        "origin is not a managed generation layout (missing current.gen): " +
        managed_root,
      ),
    )
  }
  let raw = match read_file_text(ptr_path) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let kv = wt_parse_kv_lines(raw)
  let gen_name = match kv.get("generation") {
    Some(g) => g
    None => return Err(CorruptStorage("malformed current.gen: missing generation"))
  }
  let gen_num = match wt_parse_gen_dir_name(gen_name) {
    Some(n) => n
    None =>
      return Err(CorruptStorage("malformed current.gen generation name: " + gen_name))
  }
  let digest = match kv.get("manifest_digest") {
    Some(d) => d
    None =>
      return Err(CorruptStorage("malformed current.gen: missing manifest_digest"))
  }
  Ok((gen_name, gen_num, digest))
}

///|
fn wt_write_current_gen_pointer_at_barrier(
  managed_root : String,
  gen_name : String,
  manifest_digest : String,
  barrier : PublicationBarrier,
) -> Result[FlushStatus, DreamscapeError] {
  let ptr_path = path_join(managed_root, "current.gen")
  let suffix = match os_random_hex(16) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tmp_path = ptr_path + ".tmp." + suffix
  let body = "SELUNE_CURRENT_GEN_V1\ngeneration=" +
    gen_name +
    "\nmanifest_digest=" +
    manifest_digest +
    "\n"
  let tb = str_to_utf8(tmp_path)
  let db = str_to_utf8(body)
  if ffi_ds_write_file_exclusive(tb, tb.length(), db, db.length(), 0o644) != 0 {
    return Err(StorageError("failed to write+sync temp current.gen pointer"))
  }
  match atomic_rename(tmp_path, ptr_path) {
    Ok(_) => ()
    Err(e) => {
      ignore(remove_file(tmp_path))
      return Err(e)
    }
  }
  // Pointer switch has now occurred! Any sync error after this barrier is
  // classified as uncertain and resolved against durable state.
  if barrier == CrashAfterSwapBeforeDirSync {
    return Ok(
      UncertainPostSwitch(
        "simulated parent fsync interruption after atomic current.gen swap; resolve against durable state",
      ),
    )
  }
  match fsync_path(managed_root) {
    Ok(_) => Ok(Committed)
    Err(e) =>
      Ok(
        UncertainPostSwitch(
          "parent directory fsync failed after atomic pointer switch (" +
          e.message() +
          "); resolve against durable state",
        ),
      )
  }
}

///|
pub fn init_managed_origin(
  managed_origin_root : String,
  source_dir : String,
) -> Result[ManagedRecoveryReport, DreamscapeError] {
  if managed_origin_root.length() == 0 || source_dir.length() == 0 {
    return Err(
      InvalidInput("managed_origin_root and source_dir must be non-empty"),
    )
  }
  let src_manifest = match scan_directory_manifest(source_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let norm_root = match wt_normalize_abs_path(managed_origin_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if wt_paths_overlap(src_manifest.root_path, norm_root) {
    return Err(
      WorkspaceScopeError("managed_origin_root and source_dir must not overlap"),
    )
  }
  let gens_dir = path_join(norm_root, "generations")
  match mkdir_p(gens_dir, mode=0o755) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_root = match wt_canonicalize_existing_dir(norm_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let lock = match flock_acquire(path_join(canon_root, ".writer.lock")) {
    Ok(fd) => fd
    Err(e) => return Err(e)
  }
  defer ignore(flock_release(lock))
  let canon_gens = path_join(canon_root, "generations")
  let gen_name = "gen-1"
  let gen_dir = path_join(canon_gens, gen_name)
  if path_exists(gen_dir) || path_exists(path_join(canon_root, "current.gen")) {
    return Err(
      WorkspaceScopeError(
        "managed origin is already initialized: " + canon_root,
      ),
    )
  }
  match wt_copy_tree_synced(src_manifest.root_path, gen_dir, src_manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let verified = match scan_directory_manifest(gen_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !(constant_time_eq_str(verified.manifest_digest, src_manifest.manifest_digest)) {
    return Err(CorruptStorage("copied gen-1 digest mismatch during init"))
  }
  match wt_write_gen_complete_marker(canon_gens, gen_name, 1L, verified) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match fsync_path(canon_gens) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match write_file_atomic(path_join(canon_root, ".managed.v1"), "version=1\n", mode=0o644) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    wt_write_current_gen_pointer_at_barrier(
      canon_root,
      gen_name,
      verified.manifest_digest,
      NoFault,
    ) {
    Ok(Committed) => recover_managed_origin(canon_root)
    Ok(UncertainPostSwitch(msg)) => Err(StorageError(msg))
    Err(e) => Err(e)
  }
}

///|
pub fn recover_managed_origin(
  managed_origin_root : String,
) -> Result[ManagedRecoveryReport, DreamscapeError] {
  let canon_root = match wt_canonicalize_existing_dir(managed_origin_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let gens_dir = path_join(canon_root, "generations")
  if !(is_dir(gens_dir)) {
    return Err(
      UnsupportedOperation(
        "origin is not a managed generation layout (missing generations/): " +
        canon_root,
      ),
    )
  }
  let (cur_name, cur_num, cur_digest) = match
    wt_read_current_gen_pointer(canon_root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Verify the committed generation pointed to by current.gen is genuinely complete!
  let committed_manifest = match
    wt_verify_managed_generation(gens_dir, cur_name, cur_num) {
    Ok(m) => m
    Err(e) =>
      return Err(
        CorruptStorage(
          "current.gen points to incomplete or invalid generation " +
          cur_name +
          ": " +
          e.message(),
        ),
      )
  }
  if !(constant_time_eq_str(committed_manifest.manifest_digest, cur_digest)) {
    return Err(
      CorruptStorage(
        "current.gen digest does not match verified generation tree: " + cur_name,
      ),
    )
  }

  let children = match list_dir(gens_dir) {
    Ok(xs) => xs
    Err(e) => return Err(e)
  }
  let parsed_dirs : Array[(Int64, String)] = []
  for name in children {
    match wt_parse_gen_dir_name(name) {
      Some(num) =>
        if is_dir(path_join(gens_dir, name)) {
          parsed_dirs.push((num, name))
        }
      None => ()
    }
  }
  parsed_dirs.sort_by(fn(a, b) { a.0.compare(b.0) })

  let prior_complete : Array[GenerationStatus] = []
  let proposed_complete : Array[GenerationStatus] = []
  let incomplete : Array[GenerationStatus] = []
  let all_gens : Array[GenerationStatus] = []

  for item in parsed_dirs {
    let gen_num = item.0
    let gen_name = item.1
    let gen_path = path_join(gens_dir, gen_name)
    if gen_num == cur_num && gen_name == cur_name {
      let st : GenerationStatus = {
        name: gen_name,
        gen_number: gen_num,
        path: gen_path,
        health: CommittedCurrent,
        manifest_digest: committed_manifest.manifest_digest,
      }
      all_gens.push(st)
      continue
    }
    match wt_verify_managed_generation(gens_dir, gen_name, gen_num) {
      Ok(m) => {
        let health = if gen_num < cur_num {
          CompletePrior
        } else {
          CompleteProposed
        }
        let st : GenerationStatus = {
          name: gen_name,
          gen_number: gen_num,
          path: gen_path,
          health,
          manifest_digest: m.manifest_digest,
        }
        all_gens.push(st)
        if gen_num < cur_num {
          prior_complete.push(st)
        } else {
          proposed_complete.push(st)
        }
      }
      Err(_) => {
        let st : GenerationStatus = {
          name: gen_name,
          gen_number: gen_num,
          path: gen_path,
          health: IncompletePartial,
          manifest_digest: "",
        }
        all_gens.push(st)
        incomplete.push(st)
      }
    }
  }

  Ok({
    managed_root: canon_root,
    committed_generation: cur_name,
    committed_gen_number: cur_num,
    committed_digest: committed_manifest.manifest_digest,
    committed_dir: path_join(gens_dir, cur_name),
    prior_complete_generations: prior_complete,
    proposed_complete_generations: proposed_complete,
    incomplete_generations: incomplete,
    all_generations: all_gens,
  })
}

///|
pub fn managed_origin_active_dir(
  managed_origin_root : String,
) -> Result[String, DreamscapeError] {
  match recover_managed_origin(managed_origin_root) {
    Ok(rep) => Ok(rep.committed_dir)
    Err(e) => Err(e)
  }
}

///|
pub fn stage_managed_origin(
  managed_origin_root : String,
  staged_dir : String,
  reg_file : String,
) -> Result[StagedRegistration, DreamscapeError] {
  let active_dir = match managed_origin_active_dir(managed_origin_root) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  stage_directory(active_dir, staged_dir, reg_file)
}

///|
pub fn diff_managed_staged_workspace(
  managed_origin_root : String,
  staged_dir : String,
  baseline : DirectoryManifest,
) -> Result[StagedDiff, DreamscapeError] {
  let active_dir = match managed_origin_active_dir(managed_origin_root) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  diff_staged_workspace(active_dir, staged_dir, baseline)
}

///|
fn wt_update_flush_registration(
  baseline : DirectoryManifest,
  staged_dir : String,
  manifest : DirectoryManifest,
) -> Result[Unit, DreamscapeError] {
  if baseline.registration_path.length() == 0 {
    return Ok(())
  }
  let reg = match load_staged_registration(baseline.registration_path) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if reg.staged_dir != staged_dir ||
    (
      reg.baseline.manifest_digest != baseline.manifest_digest &&
      reg.baseline.manifest_digest != manifest.manifest_digest
    ) {
    return Err(StaleGeneration("staged registration changed during flush"))
  }
  save_staged_registration(baseline.registration_path, {
    ..reg,
    origin_dir: manifest.root_path,
    origin_dev_id: manifest.dev_id,
    baseline: manifest,
  })
}

///|
fn wt_prune_flushed_generations(
  gens_dir : String,
  previous : ManagedRecoveryReport,
  dev_id : Int64,
) -> Result[Unit, DreamscapeError] {
  let keep_generations = 3
  let retained : Map[String, Bool] = Map([])
  retained[previous.committed_generation] = true
  // Keep the previously committed generation and the newest verified fallback.
  for i = previous.prior_complete_generations.length() - 1
      i >= 0 && retained.length() < keep_generations - 1
      i = i - 1 {
    retained[previous.prior_complete_generations[i].name] = true
  }
  for generation in previous.all_generations {
    if retained.contains(generation.name) {
      continue
    }
    match
      wt_remove_tree_safe(
        gens_dir,
        generation.path,
        writable_dirs_on_dev=dev_id,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    match remove_file(wt_gen_marker_path(gens_dir, generation.name)) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  fsync_path(gens_dir)
}

///|
pub fn flush_staged_managed_at_barrier(
  managed_origin_root : String,
  staged_dir : String,
  baseline : DirectoryManifest,
  barrier : PublicationBarrier,
  owner_delete_manifest_digest? : String,
) -> Result[ManagedFlushResult, DreamscapeError] {
  let canon_managed = match wt_canonicalize_existing_dir(managed_origin_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let canon_staged = match wt_canonicalize_existing_dir(staged_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let gens_dir = path_join(canon_managed, "generations")
  if !(is_dir(gens_dir)) || !(is_file(path_join(canon_managed, "current.gen"))) {
    return Err(
      UnsupportedOperation(
        "origin does not have a managed generation publication layout: " +
        canon_managed,
      ),
    )
  }

  // Acquire both SSD managed-origin and scratch staged-workspace writer locks.
  let ssd_lock = match flock_acquire(path_join(canon_managed, ".writer.lock")) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  defer ignore(flock_release(ssd_lock))

  let scratch_lock = match flock_acquire(canon_staged + ".writer.lock") {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  defer ignore(flock_release(scratch_lock))

  // Resolve and verify current durable state inside writer exclusion.
  let state = match recover_managed_origin(canon_managed) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  // Re-check origin baseline vs current committed generation and staged workspace.
  let diff = match diff_staged_workspace(state.committed_dir, canon_staged, baseline) {
    Ok(d) => d
    Err(e) => return Err(e)
  }

  // Enforce conflict and deletion authorization rules strictly.
  let has_conflicts = diff.conflicts.length() > 0
  let has_deletions = diff.deleted.length() > 0
  if has_conflicts {
    match owner_delete_manifest_digest {
      None =>
        return Err(
          StaleGeneration(
            "origin changed since baseline (" +
            diff.conflicts.length().to_string() +
            " conflict(s)); keeping prior durable generation " +
            state.committed_generation +
            " and retaining staged edits (reviewed plan digest: " +
            diff.plan_digest +
            ")",
          ),
        )
      Some(auth) =>
        if !(constant_time_eq_str(auth, diff.plan_digest)) {
          return Err(
            AuthorizationDenied(
              "owner authorization digest does not match re-checked conflict manifest",
            ),
          )
        }
    }
  }
  if has_deletions {
    match owner_delete_manifest_digest {
      None =>
        return Err(
          OwnerActionRequired(
            "flush proposes " +
            diff.deleted.length().to_string() +
            " deletion(s); explicit owner authorization required for manifest digest: " +
            diff.plan_digest,
          ),
        )
      Some(auth) =>
        if !(constant_time_eq_str(auth, diff.plan_digest)) {
          return Err(
            AuthorizationDenied(
              "owner authorization digest does not match re-checked deletion manifest",
            ),
          )
        }
    }
  }

  // Compute strictly increasing next generation above ALL existing gen-* dirs
  // using the verified proof kernel `next_generation_if_current`.
  let mut max_gen = state.committed_gen_number
  for g in state.all_generations {
    if g.gen_number > max_gen {
      max_gen = g.gen_number
    }
  }
  let (cas_ok, next_num) = @proofs.next_generation_if_current(max_gen, max_gen)
  if !(cas_ok) {
    return Err(CapacityExceeded("managed generation counter overflow"))
  }
  let new_gen_name = "gen-" + next_num.to_string()
  let new_gen_dir = path_join(gens_dir, new_gen_name)

  // Barrier 1: Prepare complete immutable generation directory and sync all files+dirs.
  if barrier == CrashDuringTreeCopy {
    let partial_limit = wt_manifest_entry_count(diff.staged_manifest) / 2
    ignore(
      wt_copy_tree_synced(
        canon_staged,
        new_gen_dir,
        diff.staged_manifest,
        max_files=partial_limit,
      ),
    )
    return Err(
      StorageError(
        "simulated crash during generation tree copy for " + new_gen_name,
      ),
    )
  }

  match wt_copy_tree_synced(canon_staged, new_gen_dir, diff.staged_manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let verified_new = match scan_directory_manifest(new_gen_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !(
    constant_time_eq_str(
      verified_new.manifest_digest,
      diff.staged_manifest.manifest_digest,
    ),
  ) {
    return Err(
      CorruptStorage("prepared generation digest mismatch before marker write"),
    )
  }

  // Barrier 2: Write verified completion marker for the new generation.
  if barrier == CrashAfterTreeBeforeMark {
    return Err(
      StorageError(
        "simulated crash after tree copy before completion marker for " +
        new_gen_name,
      ),
    )
  }
  let baseline_binding = wt_baseline_binding(
    baseline.registration_path,
    canon_staged,
    baseline.manifest_digest,
  )
  match
    wt_write_gen_complete_marker(
      gens_dir,
      new_gen_name,
      next_num,
      verified_new,
      baseline_binding~,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match fsync_path(gens_dir) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Barrier 3: Atomically switch current.gen pointer file + fsync parent.
  if barrier == CrashAfterMarkBeforeSwap {
    return Err(
      StorageError(
        "simulated crash after completion marker before current.gen pointer swap for " +
        new_gen_name,
      ),
    )
  }
  let mut flush_status = match
    wt_write_current_gen_pointer_at_barrier(
      canon_managed,
      new_gen_name,
      verified_new.manifest_digest,
      barrier,
    ) {
    Ok(st) => st
    Err(e) => return Err(e)
  }

  let new_manifest = {
    ..verified_new,
    registration_path: baseline.registration_path,
  }
  if flush_status == Committed {
    match wt_update_flush_registration(baseline, canon_staged, new_manifest) {
      Ok(_) => ()
      Err(e) =>
        flush_status = UncertainPostSwitch(
          "current.gen switched but staged baseline publication failed: " +
          e.message(),
        )
    }
  }
  if flush_status == Committed {
    match wt_prune_flushed_generations(gens_dir, state, verified_new.dev_id) {
      Ok(_) => ()
      Err(e) =>
        flush_status = UncertainPostSwitch(
          "current.gen switched but generation retention failed: " + e.message(),
        )
    }
  }
  Ok({
    managed_root: canon_managed,
    previous_generation: state.committed_generation,
    new_generation: new_gen_name,
    new_gen_number: next_num,
    new_generation_dir: new_gen_dir,
    new_manifest,
    diff,
    status: flush_status,
  })
}

///|
pub fn flush_staged_managed(
  managed_origin_root : String,
  staged_dir : String,
  baseline : DirectoryManifest,
  owner_delete_manifest_digest? : String,
) -> Result[ManagedFlushResult, DreamscapeError] {
  flush_staged_managed_at_barrier(
    managed_origin_root,
    staged_dir,
    baseline,
    NoFault,
    owner_delete_manifest_digest?,
  )
}

// ============================================================================
// Periodic Staged Checkpoints & Verified Retention (`SRC-008`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct CheckpointInfo {
  checkpoint_id : String
  workspace_id : String
  generation : Int64
  checkpoint_dir : String
  tree_dir : String
  manifest_digest : String
  entry_count : Int
  created_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct CheckpointInventory {
  workspace_id : String
  verified : Array[CheckpointInfo]
  incomplete : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct CheckpointRetentionReport {
  workspace_id : String
  retained : Array[CheckpointInfo]
  retired : Array[String]
  ignored_incomplete : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct CheckpointResult {
  created : CheckpointInfo
  retention : CheckpointRetentionReport
}

///|
#derive(Eq, Debug)
pub(all) struct CheckpointRestoreReport {
  restored_checkpoint : CheckpointInfo
  restore_dir : String
  restored_manifest : DirectoryManifest
  ignored_incomplete : Array[String]
  unsaved_changes_after_checkpoint : Array[String]
}

///|
fn wt_verify_checkpoint_dir(
  workspace_id : String,
  ckpt_name : String,
  expected_gen : Int64,
  ckpt_dir : String,
) -> Result[CheckpointInfo, DreamscapeError] {
  let marker_path = path_join(ckpt_dir, ".complete.sha256")
  let tree_dir = path_join(ckpt_dir, "tree")
  if !(is_file(marker_path)) || !(is_dir(tree_dir)) {
    return Err(
      CorruptStorage("incomplete checkpoint missing .complete.sha256 or tree/"),
    )
  }
  let raw = match read_file_text(marker_path) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let format_version = if wt_starts_with(raw, "SELUNE_CKPT_V1\n") {
    1
  } else if wt_starts_with(raw, "SELUNE_CKPT_V2\n") {
    2
  } else if wt_starts_with(raw, "SELUNE_CKPT_V3\n") {
    3
  } else {
    return Err(CorruptStorage("invalid checkpoint marker header"))
  }
  let kv = wt_parse_kv_lines(raw)
  match kv.get("checkpoint_id") {
    Some(id) => if id != ckpt_name { return Err(CorruptStorage("checkpoint_id mismatch")) }
    None => return Err(CorruptStorage("missing checkpoint_id"))
  }
  match kv.get("workspace_id") {
    Some(ws) => if ws != workspace_id { return Err(CorruptStorage("workspace_id mismatch")) }
    None => return Err(CorruptStorage("missing workspace_id"))
  }
  let gen_num = match kv.get("generation") {
    Some(gs) =>
      match wt_parse_int64(gs) {
        Some(n) =>
          if n == expected_gen {
            n
          } else {
            return Err(CorruptStorage("checkpoint generation mismatch"))
          }
        None => return Err(CorruptStorage("invalid checkpoint generation"))
      }
    None => return Err(CorruptStorage("missing checkpoint generation"))
  }
  let expected_digest = match kv.get("manifest_digest") {
    Some(d) => d
    None => return Err(CorruptStorage("missing manifest_digest"))
  }
  let expected_count = match kv.get("entry_count") {
    Some(cs) =>
      match wt_parse_int(cs) {
        Some(c) => c
        None => return Err(CorruptStorage("invalid entry_count"))
      }
    None => return Err(CorruptStorage("missing entry_count"))
  }
  let created_at_ms = match kv.get("created_at_ms") {
    Some(ts) =>
      match wt_parse_int64(ts) {
        Some(t) => t
        None => 0L
      }
    None => 0L
  }
  let tree_manifest = match scan_directory_manifest(tree_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !wt_completion_matches(
      tree_manifest, expected_digest, expected_count, format_version,
    ) {
    return Err(
      CorruptStorage(
        "checkpoint tree content does not match .complete.sha256: " + ckpt_name,
      ),
    )
  }
  Ok({
    checkpoint_id: ckpt_name,
    workspace_id,
    generation: gen_num,
    checkpoint_dir: ckpt_dir,
    tree_dir,
    manifest_digest: expected_digest,
    entry_count: tree_manifest.entries.length(),
    created_at_ms,
  })
}

///|
pub fn list_verified_checkpoints(
  workspace_id : String,
  checkpoint_root : String,
) -> Result[CheckpointInventory, DreamscapeError] {
  if !(wt_is_safe_workspace_id(workspace_id)) {
    return Err(InvalidInput("unsafe workspace_id: " + workspace_id))
  }
  let norm_root = match wt_normalize_abs_path(checkpoint_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let ws_dir = path_join(norm_root, workspace_id)
  if !(path_exists(ws_dir)) {
    return Ok({ workspace_id, verified: [], incomplete: [] })
  }
  if !(is_dir(ws_dir)) {
    return Err(
      WorkspaceScopeError("checkpoint workspace path is not a directory: " + ws_dir),
    )
  }
  let children = match list_dir(ws_dir) {
    Ok(xs) => xs
    Err(e) => return Err(e)
  }
  let candidates : Array[(Int64, String)] = []
  let incomplete : Array[String] = []

  for name in children {
    let full = path_join(ws_dir, name)
    match wt_parse_ckpt_dir_name(name) {
      Some(gen_num) =>
        if is_dir(full) {
          candidates.push((gen_num, name))
        } else {
          incomplete.push(name)
        }
      None => ()
    }
  }
  candidates.sort_by(fn(a, b) { a.0.compare(b.0) })

  let verified : Array[CheckpointInfo] = []
  for item in candidates {
    let gen_num = item.0
    let ckpt_name = item.1
    let ckpt_dir = path_join(ws_dir, ckpt_name)
    match wt_verify_checkpoint_dir(workspace_id, ckpt_name, gen_num, ckpt_dir) {
      Ok(info) => verified.push(info)
      Err(_) => incomplete.push(ckpt_name)
    }
  }
  incomplete.sort_by(wt_lexical_compare)
  Ok({ workspace_id, verified, incomplete })
}

///|
pub fn prune_checkpoints(
  workspace_id : String,
  checkpoint_root : String,
  keep_count? : Int = DEFAULT_CHECKPOINT_KEEP_COUNT,
) -> Result[CheckpointRetentionReport, DreamscapeError] {
  if keep_count < 1 {
    return Err(InvalidInput("checkpoint keep_count must be at least 1"))
  }
  let norm_root = match wt_normalize_abs_path(checkpoint_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let ws_dir = path_join(norm_root, workspace_id)
  let inv = match list_verified_checkpoints(workspace_id, norm_root) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  // Retention counts ONLY verified complete checkpoints against `keep_count`.
  // Interrupted / unmarked partial checkpoints are ignored and NEVER retire a good checkpoint!
  let checkpoint_dev = if inv.verified.length() > 0 {
    match stat_mount(ws_dir) {
      Ok(st) => st.dev_id
      Err(e) => return Err(e)
    }
  } else {
    0L
  }
  let total_verified = inv.verified.length()
  let retire_count = if total_verified > keep_count {
    total_verified - keep_count
  } else {
    0
  }
  let retained : Array[CheckpointInfo] = []
  let retired : Array[String] = []
  for i = 0; i < total_verified; i = i + 1 {
    let info = inv.verified[i]
    if i < retire_count {
      match
        wt_remove_tree_safe(
          ws_dir,
          info.checkpoint_dir,
          writable_dirs_on_dev=checkpoint_dev,
        ) {
        Ok(_) => retired.push(info.checkpoint_id)
        Err(e) => return Err(e)
      }
    } else {
      retained.push(info)
    }
  }
  if retired.length() > 0 && is_dir(ws_dir) {
    match fsync_path(ws_dir) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok({
    workspace_id,
    retained,
    retired,
    ignored_incomplete: inv.incomplete,
  })
}

///|
pub fn checkpoint_staged_workspace(
  workspace_id : String,
  staged_dir : String,
  checkpoint_root : String,
  keep_count? : Int = DEFAULT_CHECKPOINT_KEEP_COUNT,
) -> Result[CheckpointResult, DreamscapeError] {
  if !(wt_is_safe_workspace_id(workspace_id)) {
    return Err(InvalidInput("unsafe workspace_id: " + workspace_id))
  }
  if keep_count < 1 {
    return Err(InvalidInput("checkpoint keep_count must be at least 1"))
  }
  let canon_staged = match wt_canonicalize_existing_dir(staged_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let scratch_lock = match flock_acquire(canon_staged + ".writer.lock") {
    Ok(fd) => fd
    Err(e) => return Err(e)
  }
  defer ignore(flock_release(scratch_lock))
  let staged_manifest = match scan_directory_manifest(canon_staged) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let norm_root = match wt_normalize_abs_path(checkpoint_root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let ws_dir = path_join(norm_root, workspace_id)
  match mkdir_p(ws_dir, mode=0o755) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let checkpoint_lock = match flock_acquire(path_join(ws_dir, ".writer.lock")) {
    Ok(fd) => fd
    Err(e) => return Err(e)
  }
  defer ignore(flock_release(checkpoint_lock))
  // Find highest existing generation number across BOTH complete and interrupted checkpoints
  // so a new checkpoint never collides with an interrupted partial directory.
  let existing = match list_dir(ws_dir) {
    Ok(xs) => xs
    Err(e) => return Err(e)
  }
  let mut max_gen : Int64 = 0L
  for name in existing {
    match wt_parse_ckpt_dir_name(name) {
      Some(n) => if n > max_gen { max_gen = n }
      None => ()
    }
  }
  let (cas_ok, next_gen) = @proofs.next_generation_if_current(max_gen, max_gen)
  if !(cas_ok) {
    return Err(CapacityExceeded("checkpoint generation counter overflow"))
  }
  let ckpt_id = "ckpt-" + wt_pad_gen_number(next_gen)
  let ckpt_dir = path_join(ws_dir, ckpt_id)
  let tree_dir = path_join(ckpt_dir, "tree")

  match wt_copy_tree_synced(staged_manifest.root_path, tree_dir, staged_manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let verified_tree = match scan_directory_manifest(tree_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !(
    constant_time_eq_str(
      verified_tree.manifest_digest,
      staged_manifest.manifest_digest,
    ),
  ) {
    return Err(
      CorruptStorage("checkpoint tree digest mismatch before marker write"),
    )
  }
  let created_at_ms = clock_realtime_ms()
  let marker_body = "SELUNE_CKPT_V3\ncheckpoint_id=" +
    ckpt_id +
    "\nworkspace_id=" +
    workspace_id +
    "\ngeneration=" +
    next_gen.to_string() +
    "\ncreated_at_ms=" +
    created_at_ms.to_string() +
    "\nroot_mode=" +
    verified_tree.root_mode.to_string() +
    "\nmanifest_digest=" +
    verified_tree.manifest_digest +
    "\nentry_count=" +
    wt_manifest_entry_count(verified_tree).to_string() +
    "\n"
  match
    write_file_atomic(
      path_join(ckpt_dir, ".complete.sha256"),
      marker_body,
      mode=0o644,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match fsync_path(ws_dir) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let created : CheckpointInfo = {
    checkpoint_id: ckpt_id,
    workspace_id,
    generation: next_gen,
    checkpoint_dir: ckpt_dir,
    tree_dir,
    manifest_digest: verified_tree.manifest_digest,
    entry_count: verified_tree.entries.length(),
    created_at_ms,
  }
  let retention = match prune_checkpoints(workspace_id, norm_root, keep_count~) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok({ created, retention })
}

///|
pub fn restore_latest_checkpoint(
  workspace_id : String,
  checkpoint_root : String,
  restore_dir : String,
  post_checkpoint_manifest? : DirectoryManifest,
) -> Result[CheckpointRestoreReport, DreamscapeError] {
  if !(wt_is_safe_workspace_id(workspace_id)) {
    return Err(InvalidInput("unsafe workspace_id: " + workspace_id))
  }
  let norm_restore = match wt_normalize_abs_path(restore_dir) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if is_symlink(norm_restore) {
    return Err(WorkspaceScopeError("restore_dir cannot be a symlink"))
  }
  let inv = match list_verified_checkpoints(workspace_id, checkpoint_root) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  if inv.verified.length() == 0 {
    return Err(
      StorageError(
        "no verified complete checkpoint available for workspace: " + workspace_id,
      ),
    )
  }
  let latest = inv.verified[inv.verified.length() - 1]
  let ckpt_manifest = match scan_directory_manifest(latest.tree_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !constant_time_eq_str(
      ckpt_manifest.manifest_digest,
      latest.manifest_digest,
    ) &&
    !wt_completion_matches(
      ckpt_manifest,
      latest.manifest_digest,
      wt_manifest_entry_count(ckpt_manifest),
      2,
    ) &&
    !wt_completion_matches(
      ckpt_manifest,
      latest.manifest_digest,
      latest.entry_count,
      1,
    ) {
    return Err(
      CorruptStorage("latest checkpoint failed digest re-verification"),
    )
  }
  if path_exists(norm_restore) {
    let existing = match list_dir(norm_restore) {
      Ok(xs) => xs
      Err(e) => return Err(e)
    }
    if existing.length() > 0 {
      return Err(
        WorkspaceScopeError(
          "restore_dir must be empty or nonexistent: " + norm_restore,
        ),
      )
    }
  }
  match wt_copy_tree_synced(latest.tree_dir, norm_restore, ckpt_manifest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let restored_manifest = match scan_directory_manifest(norm_restore) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if !(
    constant_time_eq_str(
      restored_manifest.manifest_digest,
      ckpt_manifest.manifest_digest,
    ),
  ) {
    return Err(CorruptStorage("restored checkpoint tree digest mismatch"))
  }

  // Report any changes that occurred after the restored checkpoint generation as unsaved.
  let unsaved : Array[String] = []
  match post_checkpoint_manifest {
    Some(later) => {
      if ckpt_manifest.root_mode != later.root_mode {
        unsaved.push("modified:.")
      }
      let ckpt_map : Map[String, ManifestEntry] = Map([])
      let later_map : Map[String, ManifestEntry] = Map([])
      let seen : Map[String, Bool] = Map([])
      let keys : Array[String] = []
      for e in wt_all_manifest_entries(ckpt_manifest) {
        ckpt_map[e.rel_path] = e
        if !(seen.contains(e.rel_path)) {
          seen[e.rel_path] = true
          keys.push(e.rel_path)
        }
      }
      for e in wt_all_manifest_entries(later) {
        later_map[e.rel_path] = e
        if !(seen.contains(e.rel_path)) {
          seen[e.rel_path] = true
          keys.push(e.rel_path)
        }
      }
      keys.sort_by(wt_lexical_compare)
      for k in keys {
        match (ckpt_map.get(k), later_map.get(k)) {
          (None, Some(_)) => unsaved.push("added:" + k)
          (Some(_), None) => unsaved.push("deleted:" + k)
          (Some(a), Some(b)) =>
            if !(wt_entry_content_equal(a, b)) {
              unsaved.push("modified:" + k)
            }
          (None, None) => ()
        }
      }
    }
    None => ()
  }

  Ok({
    restored_checkpoint: latest,
    restore_dir: norm_restore,
    restored_manifest,
    ignored_incomplete: inv.incomplete,
    unsaved_changes_after_checkpoint: unsaved,
  })
}
