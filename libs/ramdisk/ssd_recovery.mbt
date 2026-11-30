///|
/// Portable Online SSD Backups, Crash & Corruption Recovery, and 80% Cutover
/// Read-Origin Routing (`SRC-015`, `SRC-018`).

// ============================================================================
// SRC-018: Scratch Admission, 80% Block/Inode Cutover & SSD Fallback
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum FallbackReason {
  ScratchAbsent
  ScratchNotTmpfs
  MountIdentityChanged
  ScratchBytesAtCutover
  ScratchInodesAtCutover
  RamProjectionAbsent
  RamGenerationMismatch
  InvalidGeneration
}

///|
pub fn FallbackReason::label(self : FallbackReason) -> String {
  match self {
    ScratchAbsent => "scratch_absent"
    ScratchNotTmpfs => "scratch_not_tmpfs"
    MountIdentityChanged => "mount_identity_changed"
    ScratchBytesAtCutover => "scratch_bytes_at_cutover"
    ScratchInodesAtCutover => "scratch_inodes_at_cutover"
    RamProjectionAbsent => "ram_projection_absent"
    RamGenerationMismatch => "ram_generation_mismatch"
    InvalidGeneration => "invalid_generation"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ReadOriginDecision {
  origin : StorageOrigin
  target_generation : Int64
  suspend_volatile_growth : Bool
  fallback_reason : FallbackReason?
}

///|
/// Routes recall to `RamTmpfsProjection` ONLY when:
/// 1. `ssd_gen >= 0`
/// 2. `mount_stat_opt` is present, verified `tmpfs` (`is_tmpfs && fs_magic == TMPFS_MAGIC`)
/// 3. Mount device identity matches (`expected_dev_id > 0 && dev_id == expected_dev_id`)
/// 4. BOTH block bytes AND inodes are strictly below the 80% `@proofs.scratch_cutover` threshold
/// 5. `ram_gen_opt` equals `Some(ssd_gen)`
/// Otherwise routes cleanly to `SsdAuthoritativeFallback` at the exact `ssd_gen`.
pub fn select_read_origin(
  mount_stat_opt : MountStat?,
  expected_dev_id : Int64,
  ram_gen_opt : Int64?,
  ssd_gen : Int64,
) -> ReadOriginDecision {
  if ssd_gen < 0L {
    return {
      origin: SsdAuthoritativeFallback,
      target_generation: ssd_gen,
      suspend_volatile_growth: true,
      fallback_reason: Some(InvalidGeneration),
    }
  }

  let ms = match mount_stat_opt {
    None =>
      return {
        origin: SsdAuthoritativeFallback,
        target_generation: ssd_gen,
        suspend_volatile_growth: true,
        fallback_reason: Some(ScratchAbsent),
      }
    Some(s) => s
  }

  if !ms.is_tmpfs || ms.fs_magic != TMPFS_MAGIC {
    return {
      origin: SsdAuthoritativeFallback,
      target_generation: ssd_gen,
      suspend_volatile_growth: true,
      fallback_reason: Some(ScratchNotTmpfs),
    }
  }

  if expected_dev_id <= 0L || ms.dev_id <= 0L || ms.dev_id != expected_dev_id {
    return {
      origin: SsdAuthoritativeFallback,
      target_generation: ssd_gen,
      suspend_volatile_growth: true,
      fallback_reason: Some(MountIdentityChanged),
    }
  }

  if @proofs.scratch_cutover(ms.total_bytes, ms.used_bytes) {
    return {
      origin: SsdAuthoritativeFallback,
      target_generation: ssd_gen,
      suspend_volatile_growth: true,
      fallback_reason: Some(ScratchBytesAtCutover),
    }
  }

  // Linux tmpfs mounted with nr_inodes=0 reports total_inodes == 0 (unlimited inodes).
  // Treat total_inodes == 0 as unlimited (NOT over cutover); negative values still fail closed.
  if ms.total_inodes < 0L ||
    (ms.total_inodes > 0L && @proofs.scratch_cutover(ms.total_inodes, ms.used_inodes)) {
    return {
      origin: SsdAuthoritativeFallback,
      target_generation: ssd_gen,
      suspend_volatile_growth: true,
      fallback_reason: Some(ScratchInodesAtCutover),
    }
  }

  match ram_gen_opt {
    None =>
      {
        origin: SsdAuthoritativeFallback,
        target_generation: ssd_gen,
        suspend_volatile_growth: false,
        fallback_reason: Some(RamProjectionAbsent),
      }
    Some(ram_gen) =>
      if ram_gen == ssd_gen {
        {
          origin: RamTmpfsProjection,
          target_generation: ssd_gen,
          suspend_volatile_growth: false,
          fallback_reason: None,
        }
      } else {
        {
          origin: SsdAuthoritativeFallback,
          target_generation: ssd_gen,
          suspend_volatile_growth: false,
          fallback_reason: Some(RamGenerationMismatch),
        }
      }
  }
}

///|
/// Returns true iff volatile writes/rebuilds may target the configured scratch mount
/// under SRC-018 (verified tmpfs, matching device identity, and < 80% bytes and inodes).
pub fn can_admit_volatile_write(
  mount_stat_opt : MountStat?,
  expected_dev_id : Int64,
) -> Bool {
  let decision = select_read_origin(mount_stat_opt, expected_dev_id, Some(0L), 0L)
  !decision.suspend_volatile_growth
}

// ============================================================================
// SRC-015: Portable Online SSD Backups & Integrity-Verified Crash Recovery
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct BackupManifest {
  workspace_id : String
  backup_path : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  record_count : Int
  receipt_count : Int
  file_bytes : Int64
  integrity_ok : Bool
  published_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum RecoveryStatus {
  VerifiedPrimary
  FencedCorruptPrimary
}

///|
#derive(Eq, Debug)
pub(all) struct RecoveryReport {
  status : RecoveryStatus
  ssd_path : String
  workspace_id : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  record_count : Int
  receipt_count : Int
  backup_verified : Bool
  backup_generation : Int64?
  protected_ops_fenced : Bool
  needs_ram_rebuild : Bool
  legacy_schema_migration_needed : Bool
}

///|
const DREAMSCAPE_BACKUP_MARKER_KEY : String = "dreamscape_portable_backup_v1"

///|
fn ssd_trim_trailing_slashes(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = 0; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn ssd_split_parent_leaf(path : String) -> (String, String) {
  let chars = path.to_array()
  let mut last_slash = -1
  for i = chars.length() - 1; i >= 0; i = i - 1 {
    if chars[i] == '/' {
      last_slash = i
      break
    }
  }
  if last_slash < 0 {
    (".", path)
  } else if last_slash == 0 {
    let lsb = StringBuilder()
    for i = 1; i < chars.length(); i = i + 1 {
      lsb.write_char(chars[i])
    }
    ("/", lsb.to_string())
  } else {
    let psb = StringBuilder()
    for i = 0; i < last_slash; i = i + 1 {
      psb.write_char(chars[i])
    }
    let lsb = StringBuilder()
    for i = last_slash + 1; i < chars.length(); i = i + 1 {
      lsb.write_char(chars[i])
    }
    (psb.to_string(), lsb.to_string())
  }
}

///|
/// Canonicalizes a filesystem path via native `realpath(3)` FFI
/// (`canonicalize_existing_or_parent_path` / `canonicalize_path`) with zero
/// subprocess invocation, strictly FAILING CLOSED on any error (NEVER falling
/// back to lexical path comparison).
fn ssd_canonicalize_path(path : String) -> Result[String, DreamscapeError] {
  if path == ":memory:" {
    return Ok(path)
  }
  if path.length() == 0 || ssd_has_null_byte(path) {
    return Err(InvalidInput("cannot canonicalize empty or NUL-bearing path"))
  }
  match canonicalize_existing_or_parent_path(path) {
    Ok(canon) =>
      if canon.length() == 0 || canon.to_array()[0] != '/' {
        Err(
          StorageError(
            "path canonicalization produced non-absolute output for '" +
            path +
            "'",
          ),
        )
      } else {
        Ok(canon)
      }
    Err(InvalidInput(m)) => Err(InvalidInput(m))
    Err(WorkspaceScopeError(m)) => Err(WorkspaceScopeError(m))
    Err(first_err) => {
      // Walk upward peeling validated non-existent leaf components until an
      // existing ancestor directory resolves via native `canonicalize_path`
      // (e.g., when a backup target lives under an uncreated `backups/` dir).
      let pending_leaves : Array[String] = []
      let mut cur = ssd_trim_trailing_slashes(path)
      let mut resolved_base : String? = None
      for _step = 0; _step < 64; _step = _step + 1 {
        if is_symlink(cur) {
          return Err(
            WorkspaceScopeError(
              "dangling symlink cannot be canonicalized: " + cur,
            ),
          )
        }
        match canonicalize_path(cur) {
          Ok(base) => {
            if !is_dir(base) {
              return Err(
                WorkspaceScopeError("parent path is not a directory: " + base),
              )
            }
            resolved_base = Some(base)
            break
          }
          Err(_) => ()
        }
        if path_exists(cur) {
          return Err(first_err)
        }
        let (parent, leaf) = ssd_split_parent_leaf(cur)
        if leaf.length() == 0 || leaf == "." || leaf == ".." {
          return Err(
            InvalidInput("invalid uncreated path component in: " + path),
          )
        }
        for c in leaf.to_array() {
          if c == '/' || c == '\u0000' {
            return Err(
              InvalidInput("invalid character in path component: " + path),
            )
          }
        }
        pending_leaves.push(leaf)
        if parent == cur {
          return Err(first_err)
        }
        cur = ssd_trim_trailing_slashes(parent)
      }
      match resolved_base {
        None => Err(first_err)
        Some(base) => {
          if base.length() == 0 || base.to_array()[0] != '/' {
            return Err(
              StorageError(
                "path canonicalization produced non-absolute output for '" +
                path +
                "'",
              ),
            )
          }
          let mut out = base
          for i = pending_leaves.length() - 1; i >= 0; i = i - 1 {
            out = path_join(out, pending_leaves[i])
          }
          Ok(out)
        }
      }
    }
  }
}

///|
fn ssd_paths_alias_or_sidecar_conflict(
  src_path : String,
  dst_path : String,
) -> Result[Bool, DreamscapeError] {
  if src_path == ":memory:" || dst_path == ":memory:" {
    return Ok(false)
  }
  let c_src = match ssd_canonicalize_path(src_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let c_dst = match ssd_canonicalize_path(dst_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  if c_src == c_dst {
    return Ok(true)
  }
  if c_dst == c_src + "-wal" ||
    c_dst == c_src + "-shm" ||
    c_dst == c_src + "-journal" {
    return Ok(true)
  }
  if c_src == c_dst + "-wal" ||
    c_src == c_dst + "-shm" ||
    c_src == c_dst + "-journal" {
    return Ok(true)
  }
  Ok(false)
}

///|
fn ssd_has_managed_backup_marker(
  db : SqlDb,
  expected_workspace_id : String,
) -> Result[Bool, DreamscapeError] {
  let has_tbl = match
    db.prepare(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name='dreamscape_backup_marker';",
    ) {
    Err(e) => return Err(e)
    Ok(st) => {
      defer st.finalize()
      st.step() == SQLITE_ROW
    }
  }
  if !has_tbl {
    return Ok(false)
  }
  match
    db.prepare(
      "SELECT workspace_id FROM dreamscape_backup_marker WHERE marker = ?1;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, DREAMSCAPE_BACKUP_MARKER_KEY) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if st.step() == SQLITE_ROW {
        Ok(st.col_text(0) == expected_workspace_id)
      } else {
        Ok(false)
      }
    }
  }
}

///|
fn ssd_write_managed_backup_marker(
  db : SqlDb,
  workspace_id : String,
  published_ms : Int64,
) -> Result[Unit, DreamscapeError] {
  match
    db.exec(
      "CREATE TABLE IF NOT EXISTS dreamscape_backup_marker (marker TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, published_ms INTEGER NOT NULL);",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    db.prepare(
      "INSERT OR REPLACE INTO dreamscape_backup_marker(marker, workspace_id, published_ms) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, DREAMSCAPE_BACKUP_MARKER_KEY) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(2, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(3, published_ms) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_DONE {
        Ok(())
      } else {
        Err(
          StorageError(
            "failed writing dreamscape_backup_marker (\{rc}): " + db.errmsg(),
          ),
        )
      }
    }
  }
}

///|
/// Verifies the SQLite3 file header is standalone rollback-journal mode (`bytes[18] == 1 && bytes[19] == 1`)
/// BEFORE opening any read-write connection, so inspecting a closed WAL-mode database can never
/// materialize `-wal` / `-shm` sidecars (`Sol H8`).
fn ssd_has_sqlite_rollback_header(path : String) -> Result[Bool, DreamscapeError] {
  let sz = file_size(path)
  if sz < 0L {
    return Err(StorageError("cannot stat sqlite file: " + path))
  }
  if sz < 100L {
    return Ok(false)
  }
  let pb = str_to_utf8(path)
  let buf : FixedArray[Byte] = FixedArray::make(20, b'\x00')
  let n = ffi_ds_read_file(pb, pb.length(), buf, 20)
  if n < 20 {
    return Ok(false)
  }
  let expected = str_to_utf8("SQLite format 3")
  for i = 0; i < 15; i = i + 1 {
    if buf[i] != expected[i] {
      return Ok(false)
    }
  }
  Ok(buf[15] == b'\x00' && buf[18] == b'\x01' && buf[19] == b'\x01')
}

///|
/// Fail-closed check that ZERO SQLite sidecars (`-wal`, `-shm`, `-journal`) —
/// regular files, directories, or symlinks — exist at `backup_path` (`Sol H8`).
fn ssd_check_no_destination_sidecars(
  backup_path : String,
) -> Result[Unit, DreamscapeError] {
  for suffix in ["-wal", "-shm", "-journal"] {
    let sc = backup_path + suffix
    if is_symlink(sc) {
      return Err(
        InvalidInput("refusing symlink at backup sidecar destination: " + sc),
      )
    }
    if path_exists(sc) {
      return Err(
        InvalidInput(
          "refusing backup publication while destination SQLite sidecar exists (preserving sidecars untouched): " +
            sc,
        ),
      )
    }
  }
  Ok(())
}

///|
/// Verifies exclusive destination safety BEFORE staging or publishing:
/// - Canonicalizes both `backup_path` and its parent directory fail-closed.
/// - Refuses symlinks OR any existing `-wal`/`-shm`/`-journal` sidecars at `backup_path`
///   (even when `backup_path` itself does not exist yet!) without modifying or unlinking them.
/// - If `backup_path` already exists, REFUSES to overwrite unless `allow_overwrite_managed`
///   is enabled AND the existing file is verified strictly read-only to be a portable
///   DELETE-mode managed Dreamscape backup for `expected_workspace_id` with zero active
///   WAL/SHM/journal sidecars (never overwriting a live or unrelated SQLite DB or user file).
fn ssd_verify_backup_destination_safe(
  backup_path : String,
  expected_workspace_id : String,
  allow_overwrite_managed : Bool,
) -> Result[String, DreamscapeError] {
  if backup_path.length() == 0 ||
    backup_path == ":memory:" ||
    ssd_has_null_byte(backup_path) {
    return Err(InvalidInput("invalid backup_path: " + backup_path))
  }
  if is_symlink(backup_path) {
    return Err(
      InvalidInput("refusing symlink backup destination: " + backup_path),
    )
  }
  if is_dir(backup_path) {
    return Err(
      InvalidInput("refusing directory backup destination: " + backup_path),
    )
  }
  let canon_dst = match ssd_canonicalize_path(backup_path) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let parent = parent_dir(backup_path)
  let sync_parent = if parent.length() > 0 { parent } else { "." }
  match ssd_canonicalize_path(sync_parent) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ssd_check_no_destination_sidecars(backup_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if canon_dst != backup_path {
    match ssd_check_no_destination_sidecars(canon_dst) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if path_exists(backup_path) {
    if !allow_overwrite_managed {
      return Err(
        InvalidInput(
          "refusing to overwrite existing backup destination (exclusive new target required): " +
            backup_path,
        ),
      )
    }
    if !is_file(backup_path) {
      return Err(
        InvalidInput(
          "refusing non-regular existing backup destination: " + backup_path,
        ),
      )
    }
    match ssd_has_sqlite_magic(backup_path) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing non-SQLite file at backup destination: " +
              backup_path,
          ),
        )
    }
    match ssd_has_sqlite_rollback_header(backup_path) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing non-portable SQLite database (non-DELETE header): " +
              backup_path,
          ),
        )
    }
    let ro = match sql_open(backup_path, read_only=true) {
      Err(_) =>
        return Err(
          InvalidInput(
            "refusing to overwrite unreadable existing file at backup destination: " +
              backup_path,
          ),
        )
      Ok(d) => d
    }
    defer ro.close()
    match ssd_query_pragma_text(ro, "PRAGMA journal_mode;") {
      Ok(mode) =>
        if mode != "delete" && mode != "DELETE" {
          return Err(
            InvalidInput(
              "refusing to overwrite existing non-portable SQLite database (journal_mode='" +
                mode +
                "'): " +
                backup_path,
            ),
          )
        }
      Err(_) =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing SQLite database with unreadable journal_mode: " +
              backup_path,
          ),
        )
    }
    match ssd_has_managed_backup_marker(ro, expected_workspace_id) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing live or unrelated SQLite database lacking managed backup marker for workspace '" +
              expected_workspace_id +
              "': " +
              backup_path,
          ),
        )
    }
    match ssd_verify_authority_contents_on_sql(ro, expected_workspace_id) {
      Ok(_) => ()
      Err(e) =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing destination that failed managed backup verification: " +
              e.message(),
          ),
        )
    }
  }
  Ok(canon_dst)
}

///|
fn ssd_remove_sqlite_sidecars(path : String) -> Result[Unit, DreamscapeError] {
  for suffix in ["-wal", "-shm", "-journal"] {
    match remove_file(path + suffix) {
      Err(e) =>
        return Err(
          StorageError(
            "failed to remove SQLite sidecar '" +
              path +
              suffix +
              "': " +
              e.message(),
          ),
        )
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
fn ssd_cleanup_temp_sqlite_files(tmp_path : String) -> Unit {
  ignore(remove_file(tmp_path))
  ignore(remove_file(tmp_path + "-wal"))
  ignore(remove_file(tmp_path + "-shm"))
  ignore(remove_file(tmp_path + "-journal"))
}

///|
fn ssd_inspect_op_receipts_schema(
  db : SqlDb,
) -> Result[(Bool, Bool), DreamscapeError] {
  let mut table_exists = false
  let mut has_view_rev_col = false
  match db.prepare("PRAGMA table_info(op_receipts);") {
    Err(e) =>
      Err(
        CorruptStorage(
          "failed to inspect op_receipts schema: " + e.message(),
        ),
      )
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        table_exists = true
        if st.col_text(1) == "result_authority_view_rev" {
          has_view_rev_col = true
        }
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(
          CorruptStorage(
            "PRAGMA table_info(op_receipts) failed (\{rc}): " + db.errmsg(),
          ),
        )
      } else {
        Ok((table_exists, has_view_rev_col))
      }
    }
  }
}

///|
fn ssd_verify_authority_contents_on_sql_inner(
  db : SqlDb,
  expected_workspace_id : String,
) -> Result[(WorkspaceMeta, Int, Int, Bool), DreamscapeError] {
  match ssd_run_integrity_check_on_sql(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Verify single-workspace workspace_meta row.
  let metas : Array[WorkspaceMeta] = []
  let meta_scan : Result[Unit, DreamscapeError] = match
    db.prepare(
      "SELECT workspace_id, generation, authority_view_rev, schema_version, updated_ms FROM workspace_meta;",
    ) {
    Err(e) =>
      Err(
        CorruptStorage(
          "workspace_meta table missing or unreadable: " + e.message(),
        ),
      )
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        metas.push({
          workspace_id: st.col_text(0),
          generation: st.col_int64(1),
          authority_view_rev: st.col_int64(2),
          schema_version: st.col_int64(3).to_int(),
          updated_ms: st.col_int64(4),
        })
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(CorruptStorage("workspace_meta scan failed (\{rc}): " + db.errmsg()))
      } else {
        Ok(())
      }
    }
  }
  match meta_scan {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if metas.length() != 1 {
    return Err(
      CorruptStorage(
        "expected exactly 1 workspace_meta row, found \{metas.length()}",
      ),
    )
  }
  let meta = metas[0]
  if expected_workspace_id.length() > 0 && meta.workspace_id != expected_workspace_id {
    return Err(
      CorruptStorage(
        "workspace_meta mismatch: expected '" +
          expected_workspace_id +
          "', found '" +
          meta.workspace_id +
          "'",
      ),
    )
  }
  if meta.generation < 0L || meta.authority_view_rev < 0L {
    return Err(
      CorruptStorage(
        "negative generation/view_rev in workspace_meta: gen=\{meta.generation}, rev=\{meta.authority_view_rev}",
      ),
    )
  }
  if meta.schema_version != AUTHORITY_SCHEMA_VERSION {
    return Err(
      CorruptStorage(
        "unexpected schema_version \{meta.schema_version} (expected \{AUTHORITY_SCHEMA_VERSION})",
      ),
    )
  }

  // Verify every authority_records row belongs to meta.workspace_id and has an
  // intact content_digest.
  let mut record_count = 0
  let rec_scan : Result[Unit, DreamscapeError] = match
    db.prepare(
      "SELECT workspace_id, record_id, tier, revision, superseded_by, trust_class, title, body, content_digest FROM authority_records;",
    ) {
    Err(e) =>
      Err(
        CorruptStorage(
          "authority_records table missing or unreadable: " + e.message(),
        ),
      )
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        let ws = st.col_text(0)
        if ws != meta.workspace_id {
          return Err(
            CorruptStorage(
              "cross-workspace record '" +
                ws +
                "' found inside database for '" +
                meta.workspace_id +
                "'",
            ),
          )
        }
        let rec_id = st.col_text(1)
        let tier = match ssd_tier_from_int(st.col_int64(2)) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let rev = st.col_int64(3)
        let sup : String? = if st.col_is_null(4) {
          None
        } else {
          Some(st.col_text(4))
        }
        let trust = match ssd_trust_class_from_label(st.col_text(5)) {
          Ok(tc) => tc
          Err(e) => return Err(e)
        }
        let title = st.col_text(6)
        let body = st.col_text(7)
        let stored_digest = st.col_text(8)
        let expected_digest = ssd_compute_content_digest(
          rec_id, tier, rev, sup, trust, title, body,
        )
        if !constant_time_eq_str(stored_digest, expected_digest) {
          return Err(
            CorruptStorage(
              "content_digest mismatch for record '" +
                rec_id +
                "' rev \{rev}",
            ),
          )
        }
        record_count = record_count + 1
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(
          CorruptStorage("authority_records scan failed (\{rc}): " + db.errmsg()),
        )
      } else {
        Ok(())
      }
    }
  }
  match rec_scan {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Inspect op_receipts schema BEFORE querying `result_authority_view_rev` so
  // read-only recovery of an unmigrated legacy database never fails on a
  // missing column (`Sol M3`) and explicitly reports `legacy_schema_migration_needed`.
  let (receipts_table_exists, has_view_rev_col) = match
    ssd_inspect_op_receipts_schema(db) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if !receipts_table_exists {
    return Err(CorruptStorage("op_receipts table missing"))
  }
  let mut legacy_schema_migration_needed = !has_view_rev_col

  // Verify every op_receipts row belongs to meta.workspace_id and does not
  // exceed committed meta.generation or meta.authority_view_rev.
  let mut receipt_count = 0
  let receipt_sql = if has_view_rev_col {
    "SELECT workspace_id, op_id, result_generation, result_authority_view_rev FROM op_receipts;"
  } else {
    "SELECT workspace_id, op_id, result_generation FROM op_receipts;"
  }
  let receipt_scan : Result[Unit, DreamscapeError] = match
    db.prepare(receipt_sql) {
    Err(e) =>
      Err(
        CorruptStorage(
          "op_receipts table missing or unreadable: " + e.message(),
        ),
      )
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        let ws = st.col_text(0)
        if ws != meta.workspace_id {
          return Err(
            CorruptStorage(
              "cross-workspace receipt '" +
                ws +
                "' found inside database for '" +
                meta.workspace_id +
                "'",
            ),
          )
        }
        let rgen = st.col_int64(2)
        if rgen < 1L || rgen > meta.generation {
          return Err(
            CorruptStorage(
              "op_receipts generation \{rgen} out of bounds for workspace generation \{meta.generation}",
            ),
          )
        }
        if has_view_rev_col {
          let rrev = st.col_int64(3)
          let is_legacy_unknown = rrev == LEGACY_UNKNOWN_AUTHORITY_VIEW_REV
          if !is_legacy_unknown && (rrev < 0L || rrev > meta.authority_view_rev) {
            return Err(
              CorruptStorage(
                "op_receipts authority_view_rev \{rrev} out of bounds for workspace authority_view_rev \{meta.authority_view_rev}",
              ),
            )
          }
          if rrev == 0L && meta.authority_view_rev > 0L {
            legacy_schema_migration_needed = true
          }
        }
        receipt_count = receipt_count + 1
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(CorruptStorage("op_receipts scan failed (\{rc}): " + db.errmsg()))
      } else {
        Ok(())
      }
    }
  }
  match receipt_scan {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  Ok((meta, record_count, receipt_count, legacy_schema_migration_needed))
}

///|
/// Validates integrity, workspace metadata, records, and receipts inside ONE
/// pinned SQLite read transaction (`BEGIN DEFERRED ... COMMIT`) so a concurrent
/// commit can never make metadata and receipts appear inconsistent.
fn ssd_verify_authority_contents_on_sql(
  db : SqlDb,
  expected_workspace_id : String,
) -> Result[(WorkspaceMeta, Int, Int, Bool), DreamscapeError] {
  match db.exec("BEGIN DEFERRED;") {
    Err(e) =>
      return Err(
        CorruptStorage(
          "failed to begin pinned read transaction for authority verification: " +
            e.message(),
        ),
      )
    Ok(_) => ()
  }
  match ssd_verify_authority_contents_on_sql_inner(db, expected_workspace_id) {
    Err(e) => {
      ssd_rollback_quietly(db)
      Err(e)
    }
    Ok(res) =>
      match db.exec("COMMIT;") {
        Err(e) => {
          ssd_rollback_quietly(db)
          Err(
            CorruptStorage(
              "failed to finish pinned read transaction for authority verification: " +
                e.message(),
            ),
          )
        }
        Ok(_) => Ok(res)
      }
  }
}

///|
/// Verifies a standalone portable backup SQLite file strictly read-only.
pub fn verify_backup_integrity(
  backup_path : String,
  expected_workspace_id? : String = "",
) -> Result[BackupManifest, DreamscapeError] {
  if backup_path.length() == 0 || ssd_has_null_byte(backup_path) {
    return Err(InvalidInput("backup_path must be non-empty"))
  }
  if !is_file(backup_path) {
    return Err(CorruptStorage("backup file missing at " + backup_path))
  }
  match ssd_has_sqlite_magic(backup_path) {
    Err(e) => return Err(CorruptStorage("cannot read backup header: " + e.message()))
    Ok(false) =>
      return Err(
        CorruptStorage("backup file does not have valid SQLite3 header: " + backup_path),
      )
    Ok(true) => ()
  }
  let ro = match sql_open(backup_path, read_only=true) {
    Err(e) =>
      return Err(CorruptStorage("cannot open backup read-only: " + e.message()))
    Ok(d) => d
  }
  defer ro.close()
  match ssd_verify_authority_contents_on_sql(ro, expected_workspace_id) {
    Err(e) => Err(e)
    Ok((meta, rec_count, receipt_count, _legacy_needed)) =>
      Ok({
        workspace_id: meta.workspace_id,
        backup_path,
        generation: meta.generation,
        authority_view_rev: meta.authority_view_rev,
        schema_version: meta.schema_version,
        record_count: rec_count,
        receipt_count,
        file_bytes: file_size(backup_path),
        integrity_ok: true,
        published_ms: meta.updated_ms,
      })
  }
}

///|
/// Verifies a staged backup file, converts it to standalone rollback-journal
/// format (no WAL/SHM sidecars required), checks `PRAGMA integrity_check` and
/// workspace schema/digests, fsyncs the file, atomically renames it over
/// `backup_path`, and fsyncs the parent directory.
/// Any failure before rename removes the staged file and leaves any prior
/// complete backup at `backup_path` intact.
///|
const SSD_BACKUP_LOCK_FILENAME : String = ".dreamscape-backup.lock"

///|
fn ssd_path_basename(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end = end - 1
  }
  let mut last_slash = -1
  for i = end - 1; i >= 0; i = i - 1 {
    if chars[i] == '/' {
      last_slash = i
      break
    }
  }
  let sb = StringBuilder()
  let start = last_slash + 1
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Acquires an exclusive OS `flock` on `<canonical_backup_parent>/.dreamscape-backup.lock`
/// (`Sol H8`) so preflight destination ownership checks, staging, atomic rename,
/// destination sidecar cleanup, and parent `fsync` execute under one continuous
/// exclusive lock. Returns `(lock_fd, canon_parent, dst_leaf)`.
fn ssd_acquire_backup_parent_lock(
  backup_path : String,
  create_parent : Bool,
) -> Result[(Int32, String, String), DreamscapeError] {
  if backup_path.length() == 0 ||
    backup_path == ":memory:" ||
    ssd_has_null_byte(backup_path) {
    return Err(InvalidInput("invalid backup_path: " + backup_path))
  }
  if is_symlink(backup_path) {
    return Err(
      InvalidInput("refusing symlink backup destination: " + backup_path),
    )
  }
  if is_dir(backup_path) {
    return Err(
      InvalidInput("refusing directory backup destination: " + backup_path),
    )
  }
  let dst_leaf = ssd_path_basename(backup_path)
  if dst_leaf.length() == 0 ||
    dst_leaf == "." ||
    dst_leaf == ".." ||
    dst_leaf == SSD_BACKUP_LOCK_FILENAME {
    return Err(
      InvalidInput("invalid backup destination filename: " + backup_path),
    )
  }
  let parent = parent_dir(backup_path)
  let sync_parent = if parent.length() > 0 { parent } else { "." }
  if is_symlink(sync_parent) {
    return Err(
      InvalidInput("refusing symlink backup parent directory: " + sync_parent),
    )
  }
  if create_parent && sync_parent != "." && !path_exists(sync_parent) {
    match mkdir_p(sync_parent, mode=0o700) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let canon_parent = match ssd_canonicalize_path(sync_parent) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  if !is_dir(canon_parent) {
    return Err(
      InvalidInput("backup parent is not a directory: " + canon_parent),
    )
  }
  let lock_path = path_join(canon_parent, SSD_BACKUP_LOCK_FILENAME)
  if is_symlink(lock_path) {
    return Err(
      InvalidInput("refusing symlink backup lock file: " + lock_path),
    )
  }
  let lock_fd = match flock_acquire(lock_path) {
    Err(e) => return Err(e)
    Ok(fd) => fd
  }
  Ok((lock_fd, canon_parent, dst_leaf))
}

///|
/// Whitebox test hook invoked strictly between backup verification and checked
/// rename publication so tests can deterministically exercise concurrent
/// destination modification races (`Sol H8`). Always `None` in production.
let ssd_backup_pre_publish_hook : Ref[(() -> Unit)?] = { val: None }

///|
fn ssd_publish_verified_staged_backup_locked(
  staged_tmp_path : String,
  backup_path : String,
  expected_workspace_id : String,
  allow_overwrite_managed : Bool,
  canon_sync_parent : String,
  dst_leaf : String,
) -> Result[BackupManifest, DreamscapeError] {
  if staged_tmp_path.length() == 0 || backup_path.length() == 0 {
    return Err(InvalidInput("staged_tmp_path and backup_path must be non-empty"))
  }
  if backup_path == ":memory:" ||
    ssd_has_null_byte(backup_path) ||
    ssd_has_null_byte(staged_tmp_path) {
    return Err(InvalidInput("invalid backup_path: " + backup_path))
  }
  if is_symlink(backup_path) {
    return Err(
      InvalidInput("refusing symlink backup destination: " + backup_path),
    )
  }
  if is_symlink(staged_tmp_path) {
    return Err(
      InvalidInput("refusing symlink staged backup source: " + staged_tmp_path),
    )
  }
  match ssd_paths_alias_or_sidecar_conflict(staged_tmp_path, backup_path) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        InvalidInput(
          "staged backup path aliases destination backup path or sidecars: " +
            backup_path,
        ),
      )
    Ok(false) => ()
  }
  // Verify zero destination SQLite sidecars (`-wal`, `-shm`, `-journal`) exist BEFORE
  // locking/verifying (`Sol H8`); any existing sidecar aborts fail-closed untouched!
  let canon_dst_path = path_join(canon_sync_parent, dst_leaf)
  match ssd_check_no_destination_sidecars(canon_dst_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Acquire an exclusive lock on any existing destination DB file itself (in
  // addition to the parent backup lock) and record its `(dev, ino, size,
  // mtime_ns, ctime_ns)` fingerprint BEFORE verification (`Sol H8`).
  // When destination does not exist, `dst_fp.exists == false` forces kernel
  // `renameat2(RENAME_NOREPLACE)` at publish time.
  let dst_fp = match lock_existing_file_stat(canon_dst_path) {
    Err(e) => return Err(e)
    Ok(fp) => fp
  }
  defer {
    if dst_fp.exists && dst_fp.fd >= 0 {
      ignore(flock_release(dst_fp.fd))
    }
  }
  // When destination already exists, ALSO acquire and hold an exclusive SQLite
  // `BEGIN EXCLUSIVE` transaction (blocking all SQLite readers/writers across
  // processes) for the ENTIRE verification and atomic `RENAME_EXCHANGE` window!
  // Perform header checks BEFORE opening `dst_lock_db` so we never close a second
  // fd to the same inode while holding SQLite's POSIX `fcntl` exclusive lock.
  let mut dst_lock_db_opt : SqlDb? = None
  defer {
    match dst_lock_db_opt {
      Some(ldb) => {
        ssd_rollback_quietly(ldb)
        ldb.close()
      }
      None => ()
    }
  }
  if dst_fp.exists {
    if !allow_overwrite_managed {
      return Err(
        InvalidInput(
          "refusing to overwrite existing backup destination (exclusive new target required): " +
            backup_path,
        ),
      )
    }
    if !is_file(canon_dst_path) {
      return Err(
        InvalidInput(
          "refusing non-regular existing backup destination: " + backup_path,
        ),
      )
    }
    match ssd_check_no_destination_sidecars(canon_dst_path) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match ssd_has_sqlite_magic(canon_dst_path) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing non-SQLite file at backup destination: " +
              backup_path,
          ),
        )
    }
    match ssd_has_sqlite_rollback_header(canon_dst_path) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing non-portable SQLite database (non-DELETE header): " +
              backup_path,
          ),
        )
    }
    let ldb = match
      sql_open_with_timeout(canon_dst_path, 1, read_only=false) {
      Err(_) =>
        return Err(
          InvalidInput(
            "refusing to overwrite unreadable or unwritable file at backup destination: " +
              backup_path,
          ),
        )
      Ok(d) => d
    }
    dst_lock_db_opt = Some(ldb)
    match ldb.exec("BEGIN EXCLUSIVE;") {
      Err(_) =>
        return Err(
          AuthorityConflict(
            "backup destination is currently locked by an active SQLite connection: " +
              backup_path,
          ),
        )
      Ok(_) => ()
    }
    match ssd_query_pragma_text(ldb, "PRAGMA journal_mode;") {
      Ok(mode) =>
        if mode != "delete" && mode != "DELETE" {
          return Err(
            InvalidInput(
              "refusing to overwrite existing non-portable SQLite database (journal_mode='" +
                mode +
                "'): " +
                backup_path,
            ),
          )
        }
      Err(_) =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing SQLite database with unreadable journal_mode: " +
              backup_path,
          ),
        )
    }
    match ssd_has_managed_backup_marker(ldb, expected_workspace_id) {
      Ok(true) => ()
      _ =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing live or unrelated SQLite database lacking managed backup marker for workspace '" +
              expected_workspace_id +
              "': " +
              backup_path,
          ),
        )
    }
    match ssd_verify_authority_contents_on_sql_inner(ldb, expected_workspace_id) {
      Ok(_) => ()
      Err(e) =>
        return Err(
          InvalidInput(
            "refusing to overwrite existing destination that failed managed backup verification: " +
              e.message(),
          ),
        )
    }
    match ssd_check_no_destination_sidecars(canon_dst_path) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  } else {
    match ssd_check_no_destination_sidecars(canon_dst_path) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if !is_file(staged_tmp_path) {
    return Err(
      CorruptStorage("staged backup file missing: " + staged_tmp_path),
    )
  }
  match ssd_has_sqlite_magic(staged_tmp_path) {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(CorruptStorage("staged backup unreadable: " + e.message()))
    }
    Ok(false) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(
        CorruptStorage(
          "staged backup failed SQLite3 header verification; existing backup preserved",
        ),
      )
    }
    Ok(true) => ()
  }

  let published_ms = clock_realtime_ms()
  let verify_res : Result[(WorkspaceMeta, Int, Int, Bool), DreamscapeError] = match
    sql_open(staged_tmp_path, read_only=false) {
    Err(e) =>
      Err(
        CorruptStorage("failed to open staged backup for verification: " + e.message()),
      )
    Ok(tmp_db) => {
      defer tmp_db.close()
      // Normalize journal_mode to DELETE so the published snapshot is a single
      // portable SQLite file that opens independently (including read-only)
      // without requiring -wal or -shm sidecars.
      match ssd_query_pragma_text(tmp_db, "PRAGMA journal_mode = DELETE;") {
        Err(e) =>
          Err(
            CorruptStorage(
              "failed to normalize staged backup journal_mode: " + e.message(),
            ),
          )
        Ok(mode) =>
          if mode != "delete" && mode != "DELETE" {
            Err(
              CorruptStorage(
                "staged backup journal_mode normalization returned '" +
                  mode +
                  "', expected delete",
              ),
            )
          } else {
            match
              ssd_verify_authority_contents_on_sql(tmp_db, expected_workspace_id) {
              Err(e) => Err(e)
              Ok(verified) => {
                let (vmeta, _, _, _) = verified
                match
                  ssd_write_managed_backup_marker(
                    tmp_db,
                    vmeta.workspace_id,
                    published_ms,
                  ) {
                  Err(e) => Err(e)
                  Ok(_) => Ok(verified)
                }
              }
            }
          }
      }
    }
  }

  let (meta, rec_count, receipt_count, _legacy_needed) = match verify_res {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(e)
    }
    Ok(v) => v
  }

  // Remove any leftover SQLite sidecars on the staged temp path before fsync+rename;
  // propagate any cleanup error instead of discarding it.
  match ssd_remove_sqlite_sidecars(staged_tmp_path) {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(e)
    }
    Ok(_) => ()
  }

  match fsync_path(staged_tmp_path) {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(e)
    }
    Ok(_) => ()
  }

  let staged_parent = parent_dir(staged_tmp_path)
  let sync_staged_parent = if staged_parent.length() > 0 {
    staged_parent
  } else {
    "."
  }
  let canon_staged_parent = match ssd_canonicalize_path(sync_staged_parent) {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      return Err(e)
    }
    Ok(p) => p
  }
  let staged_leaf = ssd_path_basename(staged_tmp_path)

  // Whitebox race hook (None in production) for deterministic H8 race testing.
  match ssd_backup_pre_publish_hook.val {
    Some(hook) => hook()
    None => ()
  }

  // Publish atomically under parent lock + destination flock + SQLite BEGIN EXCLUSIVE (`Sol H8`):
  // - ALWAYS verifies destination `-wal`/`-shm`/`-journal` are ENOENT immediately before
  //   publishing and NEVER unlinks destination sidecars!
  // - New destination: kernel `renameat2(RENAME_NOREPLACE)` aborts on concurrent create.
  // - Existing managed destination: verifies unchanged `(dev, ino, size, mtime_ns, ctime_ns)`,
  //   performs atomic `renameat2(RENAME_EXCHANGE)`, confirms the swapped-out inode matches
  //   the verified backup and destination sidecars remain ENOENT (rolling back untouched on race!).
  let rename_res = if canon_staged_parent == canon_sync_parent &&
    staged_leaf.length() > 0 {
    rename_confined_checked(canon_sync_parent, staged_leaf, dst_leaf, dst_fp)
  } else {
    rename_path_checked(staged_tmp_path, canon_sync_parent, dst_leaf, dst_fp)
  }
  match rename_res {
    Err(e) => {
      // On rollback-failed (`-5`), a displaced managed backup (or conflicting file)
      // may remain at `staged_tmp_path`; NEVER delete `staged_tmp_path` (`Sol Confirm5 H8`)!
      let preserve_staged = match e {
        StorageError(msg) => msg.has_prefix(BACKUP_RENAME_ROLLBACK_FAILED_PREFIX)
        _ => false
      }
      if !preserve_staged {
        ssd_cleanup_temp_sqlite_files(staged_tmp_path)
      }
      return Err(e)
    }
    Ok(_) => ()
  }

  match fsync_path(canon_sync_parent) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if canon_staged_parent != canon_sync_parent {
    match fsync_path(canon_staged_parent) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }

  Ok({
    workspace_id: meta.workspace_id,
    backup_path,
    generation: meta.generation,
    authority_view_rev: meta.authority_view_rev,
    schema_version: meta.schema_version,
    record_count: rec_count,
    receipt_count,
    file_bytes: file_size(path_join(canon_sync_parent, dst_leaf)),
    integrity_ok: true,
    published_ms,
  })
}

///|
pub fn publish_portable_ssd_backup_from_staged(
  staged_tmp_path : String,
  backup_path : String,
  expected_workspace_id : String,
  allow_overwrite_managed? : Bool = true,
) -> Result[BackupManifest, DreamscapeError] {
  if staged_tmp_path.length() == 0 || backup_path.length() == 0 {
    return Err(InvalidInput("staged_tmp_path and backup_path must be non-empty"))
  }
  if backup_path == ":memory:" ||
    ssd_has_null_byte(backup_path) ||
    ssd_has_null_byte(staged_tmp_path) {
    return Err(InvalidInput("invalid backup_path: " + backup_path))
  }
  if is_symlink(backup_path) {
    return Err(
      InvalidInput("refusing symlink backup destination: " + backup_path),
    )
  }
  if is_symlink(staged_tmp_path) {
    return Err(
      InvalidInput("refusing symlink staged backup source: " + staged_tmp_path),
    )
  }
  match ssd_paths_alias_or_sidecar_conflict(staged_tmp_path, backup_path) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        InvalidInput(
          "staged backup path aliases destination backup path or sidecars: " +
            backup_path,
        ),
      )
    Ok(false) => ()
  }
  let (lock_fd, canon_parent, dst_leaf) = match
    ssd_acquire_backup_parent_lock(backup_path, false) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer ignore(flock_release(lock_fd))
  ssd_publish_verified_staged_backup_locked(
    staged_tmp_path,
    backup_path,
    expected_workspace_id,
    allow_overwrite_managed,
    canon_parent,
    dst_leaf,
  )
}

///|
/// Creates a verified, portable, standalone SQLite backup of a live WAL
/// `AuthorityDb` using SQLite's Online Backup API (`db.backup_to_file`),
/// exclusive parent `flock`, `PRAGMA integrity_check`, `fsync_path`,
/// confined `renameat`, sidecar cleanup, and parent dir fsync (`Sol H8`).
pub fn publish_portable_ssd_backup(
  db : AuthorityDb,
  backup_path : String,
  allow_overwrite_managed? : Bool = true,
) -> Result[BackupManifest, DreamscapeError] {
  if db.is_fenced() {
    return Err(
      CorruptStorage(
        "refusing backup while authority db is fenced: " + db.fence_reason(),
      ),
    )
  }
  if backup_path.length() == 0 || backup_path == ":memory:" || ssd_has_null_byte(backup_path) {
    return Err(InvalidInput("invalid backup_path: " + backup_path))
  }
  if is_symlink(backup_path) {
    return Err(
      InvalidInput("refusing symlink backup destination: " + backup_path),
    )
  }
  // Reject canonical source == destination aliasing (or sidecar overlap) fail-closed
  // BEFORE creating directories or writing temp files so a backup can never overwrite
  // its own live authority database or delete its active WAL/SHM sidecars.
  match ssd_paths_alias_or_sidecar_conflict(db.db_path, backup_path) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        InvalidInput(
          "backup_path aliases live authority database or its SQLite sidecars: " +
            backup_path,
        ),
      )
    Ok(false) => ()
  }
  // Acquire exclusive OS `flock` on canonical backup parent's `.dreamscape-backup.lock`
  // BEFORE preflight verification, staging, atomic rename, sidecar cleanup, and parent fsync!
  let (lock_fd, canon_parent, dst_leaf) = match
    ssd_acquire_backup_parent_lock(backup_path, true) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  defer ignore(flock_release(lock_fd))

  // Verify exclusive destination ownership UNDER THE HELD LOCK BEFORE staging temp files
  // so an existing live or unrelated SQLite DB is never overwritten.
  match
    ssd_verify_backup_destination_safe(
      backup_path, db.workspace_id, allow_overwrite_managed,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let rand_suffix = match os_random_hex(8) {
    Err(e) =>
      return Err(
        StorageError(
          "failed to allocate exclusive backup staging entropy: " + e.message(),
        ),
      )
    Ok(hex) => hex
  }
  let tmp_leaf = dst_leaf +
    ".tmp." +
    getpid().to_string() +
    "." +
    clock_monotonic_ns().to_string() +
    "." +
    rand_suffix
  let tmp_path = path_join(canon_parent, tmp_leaf)
  if path_exists(tmp_path) || is_symlink(tmp_path) {
    return Err(
      StorageError(
        "refusing non-exclusive staged backup path already present: " + tmp_path,
      ),
    )
  }
  match ssd_paths_alias_or_sidecar_conflict(db.db_path, tmp_path) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        InvalidInput(
          "staged backup path aliases live authority database: " + tmp_path,
        ),
      )
    Ok(false) => ()
  }

  match db.db.backup_to_file(tmp_path) {
    Err(e) => {
      ssd_cleanup_temp_sqlite_files(tmp_path)
      return Err(e)
    }
    Ok(_) => ()
  }

  ssd_publish_verified_staged_backup_locked(
    tmp_path,
    backup_path,
    db.workspace_id,
    allow_overwrite_managed,
    canon_parent,
    dst_leaf,
  )
}

///|
fn ssd_format_backup_preservation_note(backup_path : String?) -> String {
  match backup_path {
    None => "no backup path supplied"
    Some(bp) =>
      if !is_file(bp) {
        "backup path absent (" + bp + ")"
      } else {
        match verify_backup_integrity(bp) {
          Ok(bm) =>
            "backup preserved and verified at gen=\{bm.generation} (" + bp + ")"
          Err(_) => "backup file preserved untouched (" + bp + ")"
        }
      }
  }
}

///|
/// Verifies and recovers an authoritative SSD SQLite database (including
/// replaying committed WAL frames via SQLite recovery) and optionally validates
/// an accompanying backup read-only.
/// On any corruption or integrity failure:
/// - Preserves the corrupt SSD file untouched (never overwrites or deletes it)
/// - Preserves any backup file untouched
/// - Returns `Err(CorruptStorage(...))` signaling protected ops must be fenced.
pub fn verify_and_recover_authority(
  ssd_path : String,
  backup_path? : String? = None,
) -> Result[RecoveryReport, DreamscapeError] {
  if ssd_path.length() == 0 || ssd_has_null_byte(ssd_path) {
    return Err(InvalidInput("ssd_path must be non-empty"))
  }
  if !is_file(ssd_path) {
    let bnote = ssd_format_backup_preservation_note(backup_path)
    return Err(
      CorruptStorage(
        "authoritative SSD database missing at " +
          ssd_path +
          "; protected operations fenced; " +
          bnote,
      ),
    )
  }

  // Verify SQLite3 file magic BEFORE opening read-write so corrupt/truncated
  // files are preserved byte-for-byte without creating any sidecar files.
  match ssd_has_sqlite_magic(ssd_path) {
    Err(e) => {
      let bnote = ssd_format_backup_preservation_note(backup_path)
      return Err(
        CorruptStorage(
          "authoritative SSD file unreadable (" +
            e.message() +
            "); corrupt file preserved; protected operations fenced; " +
            bnote,
        ),
      )
    }
    Ok(false) => {
      let bnote = ssd_format_backup_preservation_note(backup_path)
      return Err(
        CorruptStorage(
          "authoritative SSD header corrupted at " +
            ssd_path +
            "; corrupt file preserved; protected operations fenced; " +
            bnote,
        ),
      )
    }
    Ok(true) => ()
  }

  // Open suspect authoritative database strictly read-only so recovery NEVER
  // checkpoints or mutates a corrupt WAL or primary database file, and validate
  // metadata, records, and receipts inside one pinned BEGIN DEFERRED snapshot.
  let db = match sql_open(ssd_path, read_only=true) {
    Err(e) => {
      let bnote = ssd_format_backup_preservation_note(backup_path)
      return Err(
        CorruptStorage(
          "failed to open authoritative SSD db for recovery (" +
            e.message() +
            "); corrupt file preserved; protected operations fenced; " +
            bnote,
        ),
      )
    }
    Ok(d) => d
  }
  defer db.close()

  let (meta, rec_count, receipt_count, legacy_schema_migration_needed) = match
    ssd_verify_authority_contents_on_sql(db, "") {
    Err(e) => {
      let bnote = ssd_format_backup_preservation_note(backup_path)
      return Err(
        CorruptStorage(
          e.message() +
            "; corrupt file preserved at " +
            ssd_path +
            "; protected operations fenced; " +
            bnote,
        ),
      )
    }
    Ok(v) => v
  }

  let (backup_verified, backup_generation) : (Bool, Int64?) = match backup_path {
    None => (false, None)
    Some(bp) =>
      match verify_backup_integrity(bp, expected_workspace_id=meta.workspace_id) {
        Ok(bm) => (true, Some(bm.generation))
        Err(_) => (false, None)
      }
  }

  Ok({
    status: VerifiedPrimary,
    ssd_path,
    workspace_id: meta.workspace_id,
    generation: meta.generation,
    authority_view_rev: meta.authority_view_rev,
    schema_version: meta.schema_version,
    record_count: rec_count,
    receipt_count,
    backup_verified,
    backup_generation,
    protected_ops_fenced: false,
    needs_ram_rebuild: true,
    legacy_schema_migration_needed,
  })
}

///|
/// Verifies an open `AuthorityDb` and fences it against further protected writes,
/// reads, or backups if corruption is detected.
pub fn verify_authority_db_or_fence(
  db : AuthorityDb,
  backup_path? : String? = None,
) -> Result[RecoveryReport, DreamscapeError] {
  match db.check_integrity() {
    Err(e) => {
      db.fence(e.message())
      return Err(e)
    }
    Ok(_) => ()
  }
  if db.db_path == ":memory:" {
    match ssd_verify_authority_contents_on_sql(db.db, db.workspace_id) {
      Err(e) => {
        db.fence(e.message())
        Err(e)
      }
      Ok((meta, rec_count, receipt_count, legacy_schema_migration_needed)) =>
        Ok({
          status: VerifiedPrimary,
          ssd_path: db.db_path,
          workspace_id: meta.workspace_id,
          generation: meta.generation,
          authority_view_rev: meta.authority_view_rev,
          schema_version: meta.schema_version,
          record_count: rec_count,
          receipt_count,
          backup_verified: false,
          backup_generation: None,
          protected_ops_fenced: false,
          needs_ram_rebuild: true,
          legacy_schema_migration_needed,
        })
    }
  } else {
    match verify_and_recover_authority(db.db_path, backup_path~) {
      Err(e) => {
        db.fence(e.message())
        Err(e)
      }
      Ok(rep) => Ok(rep)
    }
  }
}
