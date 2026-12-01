///|
/// Native C-FFI bindings and typed host / SQLite3 wrappers for Dreamscape.

// ============================================================================
// Raw C-FFI Declarations (`dreamscape_stub.c`)
// ============================================================================

///|
#borrow(path_buf)
extern "c" fn ffi_ds_sql_open(path_buf : Bytes, path_len : Int, read_only : Int) -> Int64 = "ds_sql_open"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_sql_open_with_timeout(
  path_buf : Bytes,
  path_len : Int,
  read_only : Int,
  busy_timeout_ms : Int,
) -> Int64 = "ds_sql_open_with_timeout"

///|
#borrow(rel_buf)
extern "c" fn ffi_ds_sql_open_readonly_at_dirfd(
  mount_dirfd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  expected_dev_id : Int64,
  expected_mnt_id : Int64,
  require_tmpfs : Int,
  busy_timeout_ms : Int,
) -> Int64 = "ds_sql_open_readonly_at_dirfd"

///|
extern "c" fn ffi_ds_sql_set_busy_timeout(
  db : Int64,
  busy_timeout_ms : Int,
) -> Int = "ds_sql_set_busy_timeout"

///|
extern "c" fn ffi_ds_sql_close(db : Int64) -> Int = "ds_sql_close"

///|
extern "c" fn ffi_ds_sql_set_deadline_ms(
  db : Int64,
  deadline_mono_ms : Int64,
) -> Int = "ds_sql_set_deadline_ms"

///|
extern "c" fn ffi_ds_sql_clear_deadline(db : Int64) -> Int = "ds_sql_clear_deadline"

///|
extern "c" fn ffi_ds_sql_file_dev_id(db : Int64) -> Int64 = "ds_sql_file_dev_id"

///|
extern "c" fn ffi_ds_sql_file_mnt_id(db : Int64) -> Int64 = "ds_sql_file_mnt_id"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_sql_open_nofollow_bound(
  path_buf : Bytes,
  path_len : Int,
  busy_timeout_ms : Int,
) -> Int64 = "ds_sql_open_nofollow_bound"

///|
#borrow(out2)
extern "c" fn ffi_ds_sql_bound_file_dev_ino(
  db : Int64,
  out2 : FixedArray[Int64],
) -> Int = "ds_sql_bound_file_dev_ino"

///|
#borrow(out_buf)
extern "c" fn ffi_ds_sql_db_filename(
  db : Int64,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "ds_sql_db_filename"

///|
extern "c" fn ffi_ds_sql_in_transaction(db : Int64) -> Int = "ds_sql_in_transaction"

///|
#borrow(sql_buf)
extern "c" fn ffi_ds_sql_exec(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int = "ds_sql_exec"

///|
#borrow(sql_buf)
extern "c" fn ffi_ds_sql_prepare(db : Int64, sql_buf : Bytes, sql_len : Int) -> Int64 = "ds_sql_prepare"

///|
extern "c" fn ffi_ds_sql_finalize(stmt : Int64) -> Int = "ds_sql_finalize"

///|
extern "c" fn ffi_ds_sql_reset(stmt : Int64) -> Int = "ds_sql_reset"

///|
#borrow(val_buf)
extern "c" fn ffi_ds_sql_bind_text(stmt : Int64, idx : Int, val_buf : Bytes, val_len : Int) -> Int = "ds_sql_bind_text"

///|
#borrow(val_buf)
extern "c" fn ffi_ds_sql_bind_blob(stmt : Int64, idx : Int, val_buf : Bytes, val_len : Int) -> Int = "ds_sql_bind_blob"

///|
extern "c" fn ffi_ds_sql_bind_int64(stmt : Int64, idx : Int, val : Int64) -> Int = "ds_sql_bind_int64"

///|
extern "c" fn ffi_ds_sql_bind_double(stmt : Int64, idx : Int, val : Double) -> Int = "ds_sql_bind_double"

///|
extern "c" fn ffi_ds_sql_bind_null(stmt : Int64, idx : Int) -> Int = "ds_sql_bind_null"

///|
extern "c" fn ffi_ds_sql_step(stmt : Int64) -> Int = "ds_sql_step"

///|
extern "c" fn ffi_ds_sql_col_type(stmt : Int64, col : Int) -> Int = "ds_sql_col_type"

///|
extern "c" fn ffi_ds_sql_col_int64(stmt : Int64, col : Int) -> Int64 = "ds_sql_col_int64"

///|
extern "c" fn ffi_ds_sql_col_double(stmt : Int64, col : Int) -> Double = "ds_sql_col_double"

///|
extern "c" fn ffi_ds_sql_col_bytes_len(stmt : Int64, col : Int) -> Int = "ds_sql_col_bytes_len"

///|
#borrow(out_buf)
extern "c" fn ffi_ds_sql_col_text(stmt : Int64, col : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "ds_sql_col_text"

///|
#borrow(out_buf)
extern "c" fn ffi_ds_sql_col_blob(stmt : Int64, col : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "ds_sql_col_blob"

///|
extern "c" fn ffi_ds_sql_changes(db : Int64) -> Int = "ds_sql_changes"

///|
#borrow(out_buf)
extern "c" fn ffi_ds_sql_errmsg(db : Int64, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "ds_sql_errmsg"

///|
#borrow(dst_buf)
extern "c" fn ffi_ds_sql_backup_to_file(src_db : Int64, dst_buf : Bytes, dst_len : Int) -> Int = "ds_sql_backup_to_file"

///|
extern "c" fn ffi_ds_sql_libversion_num() -> Int = "ds_sql_libversion_num"

///|
extern "c" fn ffi_ds_sql_has_fts5() -> Int = "ds_sql_has_fts5"

///|
extern "c" fn ffi_ds_clock_boottime_ms() -> Int64 = "ds_clock_boottime_ms"

///|
extern "c" fn ffi_ds_clock_monotonic_ns() -> Int64 = "ds_clock_monotonic_ns"

///|
extern "c" fn ffi_ds_clock_realtime_ms() -> Int64 = "ds_clock_realtime_ms"

///|
#borrow(path_buf, out64)
extern "c" fn ffi_ds_stat_mount(path_buf : Bytes, path_len : Int, out64 : FixedArray[Int64]) -> Int = "ds_stat_mount"

///|
#borrow(path_buf, out64)
extern "c" fn ffi_ds_stat_uid_mode(
  path_buf : Bytes,
  path_len : Int,
  out64 : FixedArray[Int64],
) -> Int = "ds_stat_uid_mode"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_ds_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ds_realpath"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_is_executable(path_buf : Bytes, path_len : Int) -> Int = "ds_is_executable"

///|
#borrow(base_buf, rel_buf, out64)
extern "c" fn ffi_ds_stat_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  out64 : FixedArray[Int64],
) -> Int = "ds_stat_confined"

///|
#borrow(base_buf, rel_buf, out_buf)
extern "c" fn ffi_ds_list_dir_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ds_list_dir_confined"

///|
#borrow(base_buf, rel_buf, out_buf)
extern "c" fn ffi_ds_read_file_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ds_read_file_confined"

///|
#borrow(base_buf, rel_buf, data_buf)
extern "c" fn ffi_ds_write_file_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  data_buf : Bytes,
  data_len : Int,
  mode : Int,
) -> Int = "ds_write_file_confined"

///|
#borrow(base_buf, rel_buf)
extern "c" fn ffi_ds_mkdir_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  mode : Int,
) -> Int = "ds_mkdir_confined"

///|
#borrow(base_buf, rel_buf)
extern "c" fn ffi_ds_chmod_fsync_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  mode : Int,
) -> Int = "ds_chmod_fsync_confined"

///|
#borrow(base_buf, src_rel_buf, dst_rel_buf)
extern "c" fn ffi_ds_rename_confined(
  base_buf : Bytes,
  base_len : Int,
  src_rel_buf : Bytes,
  src_rel_len : Int,
  dst_rel_buf : Bytes,
  dst_rel_len : Int,
) -> Int = "ds_rename_confined"

///|
#borrow(base_buf, rel_buf)
extern "c" fn ffi_ds_unlink_confined(
  base_buf : Bytes,
  base_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
  ignore_missing : Int,
) -> Int = "ds_unlink_confined"

///|
#borrow(path_buf, out32)
extern "c" fn ffi_ds_sha256_file(
  path_buf : Bytes,
  path_len : Int,
  out32 : FixedArray[Byte],
) -> Int = "ds_sha256_file"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_fsync_path(path_buf : Bytes, path_len : Int) -> Int = "ds_fsync_path"

///|
#borrow(src_buf, dst_buf)
extern "c" fn ffi_ds_atomic_rename(src_buf : Bytes, src_len : Int, dst_buf : Bytes, dst_len : Int) -> Int = "ds_atomic_rename"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_mkdir_p(path_buf : Bytes, path_len : Int, mode : Int) -> Int = "ds_mkdir_p"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_path_kind(path_buf : Bytes, path_len : Int) -> Int = "ds_path_kind"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_file_size(path_buf : Bytes, path_len : Int) -> Int64 = "ds_file_size"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_file_mtime_ns(path_buf : Bytes, path_len : Int) -> Int64 = "ds_file_mtime_ns"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_ds_read_file(
  path_buf : Bytes,
  path_len : Int32,
  out_buf : FixedArray[Byte],
  out_cap : Int32,
) -> Int32 = "ds_read_file_prefix"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_ds_read_file_exact(
  path_buf : Bytes,
  path_len : Int32,
  out_buf : FixedArray[Byte],
  out_cap : Int32,
) -> Int32 = "ds_read_file"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_ds_write_file_exclusive(
  path_buf : Bytes,
  path_len : Int32,
  data_buf : Bytes,
  data_len : Int32,
  mode : Int32,
) -> Int32 = "ds_write_file_exclusive"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_flock_acquire(path_buf : Bytes, path_len : Int32) -> Int32 = "ds_flock_acquire"

///|
extern "c" fn ffi_ds_flock_release(fd : Int32) -> Int32 = "ds_flock_release"

///|
#borrow(out_buf)
extern "c" fn ffi_ds_getrandom_bytes(
  out_buf : FixedArray[Byte],
  nbytes : Int32,
) -> Int32 = "ds_getrandom_bytes"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_file_mode(path_buf : Bytes, path_len : Int32) -> Int32 = "ds_file_mode"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_chmod(
  path_buf : Bytes,
  path_len : Int32,
  mode : Int32,
) -> Int32 = "ds_chmod"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_ds_write_file_sync(path_buf : Bytes, path_len : Int, data_buf : Bytes, data_len : Int, mode : Int) -> Int = "ds_write_file_sync"

///|
#borrow(root_buf, rel_buf)
extern "c" fn ffi_ds_purge_tree(
  root_buf : Bytes,
  root_len : Int32,
  rel_buf : Bytes,
  rel_len : Int32,
  expected_dev_id : Int64,
) -> Int32 = "ds_purge_tree"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_remove_file(path_buf : Bytes, path_len : Int) -> Int = "ds_remove_file"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_ds_list_dir(path_buf : Bytes, path_len : Int, out_buf : FixedArray[Byte], out_cap : Int) -> Int = "ds_list_dir"

///|
extern "c" fn ffi_ds_getuid() -> Int = "ds_getuid"

///|
extern "c" fn ffi_ds_geteuid() -> Int = "ds_geteuid"

///|
extern "c" fn ffi_ds_getpid() -> Int = "ds_getpid"

///|
#borrow(argv_buf, cwd_buf, out_buf, err_buf, lens_out)
extern "c" fn ffi_ds_run_argv(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
  err_buf : FixedArray[Byte],
  err_cap : Int32,
  lens_out : FixedArray[Int32],
  timeout_ms : Int32,
) -> Int32 = "ds_run_argv"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_stat_mount_id(path_buf : Bytes, path_len : Int) -> Int64 = "ds_stat_mount_id"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_ds_read_and_fsync_checkpoint(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ds_read_and_fsync_checkpoint"

///|
#borrow(path_buf)
extern "c" fn ffi_ds_open_mount_dirfd(
  path_buf : Bytes,
  path_len : Int,
  expected_dev_id : Int64,
  expected_mnt_id : Int64,
  require_tmpfs : Int,
) -> Int = "ds_open_mount_dirfd"

///|
extern "c" fn ffi_ds_close_fd(fd : Int) -> Int = "ds_close_fd"

///|
#borrow(out64)
extern "c" fn ffi_ds_dirfd_identity(
  dirfd : Int,
  out64 : FixedArray[Int64],
) -> Int = "ds_dirfd_identity"

///|
#borrow(rel_buf, out64)
extern "c" fn ffi_ds_stat_at_dirfd(
  base_fd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  out64 : FixedArray[Int64],
) -> Int = "ds_stat_at_dirfd"

///|
#borrow(rel_buf)
extern "c" fn ffi_ds_mkdir_at_dirfd(
  base_fd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  mode : Int,
) -> Int = "ds_mkdir_at_dirfd"

///|
#borrow(rel_buf, data_buf)
extern "c" fn ffi_ds_write_file_at_dirfd(
  base_fd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  data_buf : Bytes,
  data_len : Int,
  mode : Int,
) -> Int = "ds_write_file_at_dirfd"

///|
#borrow(rel_buf)
extern "c" fn ffi_ds_chmod_fsync_at_dirfd(
  base_fd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  mode : Int,
) -> Int = "ds_chmod_fsync_at_dirfd"

///|
#borrow(src_rel_buf, dst_rel_buf)
extern "c" fn ffi_ds_rename_at_dirfd(
  base_fd : Int,
  src_rel_buf : Bytes,
  src_rel_len : Int,
  dst_rel_buf : Bytes,
  dst_rel_len : Int,
) -> Int = "ds_rename_at_dirfd"

///|
#borrow(rel_buf)
extern "c" fn ffi_ds_unlink_at_dirfd(
  base_fd : Int,
  rel_buf : Bytes,
  rel_len : Int,
  ignore_missing : Int,
) -> Int = "ds_unlink_at_dirfd"

///|
#borrow(path_buf, out64)
extern "c" fn ffi_ds_lock_existing_file_stat(
  path_buf : Bytes,
  path_len : Int,
  out64 : FixedArray[Int64],
) -> Int = "ds_lock_existing_file_stat"

///|
#borrow(base_buf, src_rel_buf, dst_rel_buf)
extern "c" fn ffi_ds_rename_confined_checked(
  base_buf : Bytes,
  base_len : Int,
  src_rel_buf : Bytes,
  src_rel_len : Int,
  dst_rel_buf : Bytes,
  dst_rel_len : Int,
  noreplace : Int,
  expected_dst_fd : Int,
  expected_dev : Int64,
  expected_ino : Int64,
  expected_size : Int64,
  expected_mtime_ns : Int64,
  expected_ctime_ns : Int64,
) -> Int = "ds_rename_confined_checked"

///|
#borrow(src_buf, dst_parent_buf, dst_leaf_buf)
extern "c" fn ffi_ds_rename_path_checked(
  src_buf : Bytes,
  src_len : Int,
  dst_parent_buf : Bytes,
  dst_parent_len : Int,
  dst_leaf_buf : Bytes,
  dst_leaf_len : Int,
  noreplace : Int,
  expected_dst_fd : Int,
  expected_dev : Int64,
  expected_ino : Int64,
  expected_size : Int64,
  expected_mtime_ns : Int64,
  expected_ctime_ns : Int64,
) -> Int = "ds_rename_path_checked"

// ============================================================================
// High-Level Safe Wrappers
// ============================================================================

///|
pub const SQLITE_OK : Int = 0

///|
pub const SQLITE_INTERRUPT : Int = 9

///|
pub const SQLITE_ROW : Int = 100

///|
pub const SQLITE_DONE : Int = 101

///|
pub const SQLITE_NULL : Int = 5

///|
pub const TMPFS_MAGIC : Int64 = 0x01021994L

///|
pub fn str_to_utf8(s : String) -> Bytes {
  @utf8.encode(s[:])
}

///|
pub fn fixed_bytes_to_string(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let bs = Bytes::makei(len, fn(i) { buf[i] })
  @utf8.decode_lossy(bs[:])
}

///|
pub struct SqlDb {
  handle : Int64
  path : String
  read_only : Bool
}

///|
pub struct SqlStmt {
  handle : Int64
  db_handle : Int64
}

///|
pub fn sql_libversion_num() -> Int {
  ffi_ds_sql_libversion_num()
}

///|
pub fn sql_has_fts5() -> Bool {
  ffi_ds_sql_has_fts5() != 0
}

///|
pub fn sql_open(path : String, read_only? : Bool = false) -> Result[SqlDb, DreamscapeError] {
  let pb = str_to_utf8(path)
  let h = ffi_ds_sql_open(pb, pb.length(), if read_only { 1 } else { 0 })
  if h < 0L {
    Err(StorageError("failed to open sqlite db at " + path))
  } else {
    Ok({ handle: h, path, read_only })
  }
}

///|
pub fn sql_open_with_timeout(
  path : String,
  busy_timeout_ms : Int,
  read_only? : Bool = false,
) -> Result[SqlDb, DreamscapeError] {
  if busy_timeout_ms <= 0 {
    return Err(InvalidInput("busy_timeout_ms must be positive"))
  }
  let pb = str_to_utf8(path)
  let h = ffi_ds_sql_open_with_timeout(
    pb,
    pb.length(),
    if read_only { 1 } else { 0 },
    busy_timeout_ms,
  )
  if h < 0L {
    Err(StorageError("failed to open sqlite db at " + path))
  } else {
    Ok({ handle: h, path, read_only })
  }
}

///|
pub fn sql_open_readonly_at_dirfd(
  mount_dir : PinnedMountDir,
  rel_path : String,
  expected_dev_id? : Int64 = 0L,
  expected_mnt_id? : Int64 = 0L,
  require_tmpfs? : Bool = true,
  busy_timeout_ms? : Int = 250,
) -> Result[SqlDb, DreamscapeError] {
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative sqlite path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  let eff_dev = if expected_dev_id > 0L {
    expected_dev_id
  } else {
    mount_dir.dev_id
  }
  let eff_mnt = if expected_mnt_id > 0L {
    expected_mnt_id
  } else {
    mount_dir.mnt_id
  }
  let h = ffi_ds_sql_open_readonly_at_dirfd(
    mount_dir.fd,
    rb,
    rb.length(),
    eff_dev,
    eff_mnt,
    if require_tmpfs { 1 } else { 0 },
    busy_timeout_ms,
  )
  if h < 0L {
    Err(
      MountInvalid(
        "failed pinned read-only sqlite open under mount dirfd: " + rel_path,
      ),
    )
  } else {
    Ok({ handle: h, path: path_join(mount_dir.mount_path, rel_path), read_only: true })
  }
}

///|
pub fn SqlDb::close(self : SqlDb) -> Unit {
  ignore(ffi_ds_sql_close(self.handle))
}

///|
pub fn SqlDb::set_busy_timeout(self : SqlDb, busy_timeout_ms : Int) -> Unit {
  ignore(ffi_ds_sql_set_busy_timeout(self.handle, busy_timeout_ms))
}

///|
pub fn SqlDb::set_deadline_ms(self : SqlDb, deadline_ms : Int64) -> Unit {
  ignore(ffi_ds_sql_set_deadline_ms(self.handle, deadline_ms))
}

///|
pub fn SqlDb::clear_deadline(self : SqlDb) -> Unit {
  ignore(ffi_ds_sql_clear_deadline(self.handle))
}

///|
pub fn SqlDb::file_dev_id(self : SqlDb) -> Result[Int64, DreamscapeError] {
  let dev = ffi_ds_sql_file_dev_id(self.handle)
  if dev <= 0L {
    Err(
      StorageError(
        "failed to verify pinned sqlite backing file dev_id via fstat: " +
        self.path,
      ),
    )
  } else {
    Ok(dev)
  }
}

///|
pub fn SqlDb::file_mnt_id(self : SqlDb) -> Result[Int64, DreamscapeError] {
  let mnt = ffi_ds_sql_file_mnt_id(self.handle)
  if mnt <= 0L {
    Err(
      StorageError(
        "failed to verify pinned deserialized sqlite backing file mnt_id: " +
        self.path,
      ),
    )
  } else {
    Ok(mnt)
  }
}

///|
/// Confined, symlink-refusing read-write SQLite open with live handle-to-inode
/// binding (`N-1`): walks every path component with `O_NOFOLLOW`, opens SQLite
/// with `SQLITE_OPEN_NOFOLLOW`, proves the live SQLite handle writes directly
/// to the `O_NOFOLLOW` descriptor via a 62-bit OS-random header checkpoint
/// verified by `pread`, and pins `(st_dev, st_ino)` onto the returned `SqlDb`.
pub fn sql_open_nofollow_bound(
  path : String,
  busy_timeout_ms? : Int = 15000,
) -> Result[SqlDb, DreamscapeError] {
  if busy_timeout_ms <= 0 {
    return Err(InvalidInput("busy_timeout_ms must be positive"))
  }
  let pb = str_to_utf8(path)
  let h = ffi_ds_sql_open_nofollow_bound(pb, pb.length(), busy_timeout_ms)
  if h < 0L {
    Err(
      StorageError(
        "failed symlink-refusing bound sqlite open at " + path,
      ),
    )
  } else {
    Ok({ handle: h, path, read_only: false })
  }
}

///|
/// Returns the exact `(st_dev, st_ino)` bound to this `SqlDb` handle's live
/// OS file descriptor at open time (`sql_open_nofollow_bound`). Fails closed
/// for handles that were not opened with live descriptor binding.
pub fn SqlDb::bound_file_dev_ino(
  self : SqlDb,
) -> Result[(Int64, Int64), DreamscapeError] {
  let out : FixedArray[Int64] = FixedArray::make(2, 0L)
  let rc = ffi_ds_sql_bound_file_dev_ino(self.handle, out)
  if rc != 0 || out[0] <= 0L || out[1] <= 0L {
    Err(
      StorageError(
        "sqlite handle does not carry a verified bound file (dev, ino): " +
        self.path,
      ),
    )
  } else {
    Ok((out[0], out[1]))
  }
}

///|
/// Returns the SQLite `sqlite3_db_filename(db, "main")` string for this handle
/// (empty `""` for `:memory:` and `sqlite3_deserialize` pinned handles).
pub fn SqlDb::db_filename(self : SqlDb) -> String {
  let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let n = ffi_ds_sql_db_filename(self.handle, buf, 4096)
  if n <= 0 {
    ""
  } else {
    fixed_bytes_to_string(buf, n)
  }
}

///|
pub fn SqlDb::in_transaction(self : SqlDb) -> Bool {
  ffi_ds_sql_in_transaction(self.handle) == 1
}

///|
pub fn SqlDb::errmsg(self : SqlDb) -> String {
  let buf : FixedArray[Byte] = FixedArray::make(1024, b'\x00')
  let n = ffi_ds_sql_errmsg(self.handle, buf, 1024)
  fixed_bytes_to_string(buf, n)
}

///|
pub fn SqlDb::exec(self : SqlDb, sql : String) -> Result[Unit, DreamscapeError] {
  let sb = str_to_utf8(sql)
  let rc = ffi_ds_sql_exec(self.handle, sb, sb.length())
  if rc == SQLITE_OK {
    Ok(())
  } else {
    Err(StorageError("sqlite exec failed (\{rc}): " + self.errmsg()))
  }
}

///|
pub fn SqlDb::prepare(self : SqlDb, sql : String) -> Result[SqlStmt, DreamscapeError] {
  let sb = str_to_utf8(sql)
  let h = ffi_ds_sql_prepare(self.handle, sb, sb.length())
  if h < 0L {
    Err(StorageError("sqlite prepare failed: " + self.errmsg()))
  } else {
    Ok({ handle: h, db_handle: self.handle })
  }
}

///|
pub fn SqlDb::changes(self : SqlDb) -> Int {
  ffi_ds_sql_changes(self.handle)
}

///|
pub fn SqlDb::backup_to_file(self : SqlDb, dst_path : String) -> Result[Unit, DreamscapeError] {
  let db = str_to_utf8(dst_path)
  let rc = ffi_ds_sql_backup_to_file(self.handle, db, db.length())
  if rc == SQLITE_OK {
    Ok(())
  } else {
    Err(StorageError("sqlite online backup failed (\{rc}): " + self.errmsg()))
  }
}

///|
pub fn SqlStmt::finalize(self : SqlStmt) -> Unit {
  ignore(ffi_ds_sql_finalize(self.handle))
}

///|
pub fn SqlStmt::reset(self : SqlStmt) -> Unit {
  ignore(ffi_ds_sql_reset(self.handle))
}

///|
pub fn SqlStmt::bind_text(self : SqlStmt, idx : Int, val : String) -> Result[Unit, DreamscapeError] {
  let b = str_to_utf8(val)
  let rc = ffi_ds_sql_bind_text(self.handle, idx, b, b.length())
  if rc == SQLITE_OK { Ok(()) } else { Err(StorageError("sqlite bind_text failed (\{rc})")) }
}

///|
pub fn SqlStmt::bind_blob(self : SqlStmt, idx : Int, val : Bytes) -> Result[Unit, DreamscapeError] {
  let rc = ffi_ds_sql_bind_blob(self.handle, idx, val, val.length())
  if rc == SQLITE_OK { Ok(()) } else { Err(StorageError("sqlite bind_blob failed (\{rc})")) }
}

///|
pub fn SqlStmt::bind_int64(self : SqlStmt, idx : Int, val : Int64) -> Result[Unit, DreamscapeError] {
  let rc = ffi_ds_sql_bind_int64(self.handle, idx, val)
  if rc == SQLITE_OK { Ok(()) } else { Err(StorageError("sqlite bind_int64 failed (\{rc})")) }
}

///|
pub fn SqlStmt::bind_double(self : SqlStmt, idx : Int, val : Double) -> Result[Unit, DreamscapeError] {
  let rc = ffi_ds_sql_bind_double(self.handle, idx, val)
  if rc == SQLITE_OK { Ok(()) } else { Err(StorageError("sqlite bind_double failed (\{rc})")) }
}

///|
pub fn SqlStmt::bind_null(self : SqlStmt, idx : Int) -> Result[Unit, DreamscapeError] {
  let rc = ffi_ds_sql_bind_null(self.handle, idx)
  if rc == SQLITE_OK { Ok(()) } else { Err(StorageError("sqlite bind_null failed (\{rc})")) }
}

///|
pub fn SqlStmt::step(self : SqlStmt) -> Int {
  ffi_ds_sql_step(self.handle)
}

///|
pub fn SqlStmt::col_is_null(self : SqlStmt, col : Int) -> Bool {
  ffi_ds_sql_col_type(self.handle, col) == SQLITE_NULL
}

///|
pub fn SqlStmt::col_int64(self : SqlStmt, col : Int) -> Int64 {
  ffi_ds_sql_col_int64(self.handle, col)
}

///|
pub fn SqlStmt::col_double(self : SqlStmt, col : Int) -> Double {
  ffi_ds_sql_col_double(self.handle, col)
}

///|
pub fn SqlStmt::col_text(self : SqlStmt, col : Int) -> String {
  let len = ffi_ds_sql_col_bytes_len(self.handle, col)
  if len <= 0 {
    return ""
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  let n = ffi_ds_sql_col_text(self.handle, col, buf, len)
  fixed_bytes_to_string(buf, n)
}

///|
pub fn SqlStmt::col_blob(self : SqlStmt, col : Int) -> Bytes {
  let len = ffi_ds_sql_col_bytes_len(self.handle, col)
  if len <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  let n = ffi_ds_sql_col_blob(self.handle, col, buf, len)
  Bytes::makei(n, fn(i) { buf[i] })
}

// ============================================================================
// Host Clocks, Mounts, FS Durability & Subprocess Wrappers
// ============================================================================

///|
pub fn clock_boottime_ms() -> Int64 {
  ffi_ds_clock_boottime_ms()
}

///|
pub fn clock_monotonic_ns() -> Int64 {
  ffi_ds_clock_monotonic_ns()
}

///|
pub fn clock_monotonic_ms() -> Int64 {
  ffi_ds_clock_monotonic_ns() / 1_000_000L
}

///|
pub fn clock_realtime_ms() -> Int64 {
  ffi_ds_clock_realtime_ms()
}

///|
fn ffi_has_nul(s : String) -> Bool {
  let bytes = str_to_utf8(s)
  for i = 0; i < bytes.length(); i = i + 1 {
    if bytes[i] == b'\x00' {
      return true
    }
  }
  false
}

///|
fn ffi_str_starts_with(s : String, prefix : String) -> Bool {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if sc.length() < pc.length() {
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
pub fn canonicalize_path(path : String) -> Result[String, DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without embedded NUL"))
  }
  let pb = str_to_utf8(path)
  for cap = 4096 {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    let n = ffi_ds_realpath(pb, pb.length(), buf, cap)
    if n == -2 {
      if cap >= 65536 {
        break Err(StorageError("canonicalized path exceeds limit: " + path))
      }
      continue cap * 2
    }
    if n <= 0 {
      break Err(StorageError("failed to canonicalize path: " + path))
    }
    let bytes = Bytes::makei(n, fn(i) { buf[i] })
    let raw = @utf8.decode_lossy(bytes[:])
    if str_to_utf8(raw) != bytes {
      break Err(StorageError("canonicalized path is not valid UTF-8: " + path))
    }
    break Ok(raw)
  }
}

///|
pub fn canonicalize_existing_or_parent_path(
  path : String,
) -> Result[String, DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without embedded NUL"))
  }
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = 0; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  let trimmed = sb.to_string()
  match canonicalize_path(trimmed) {
    Ok(canon) => return Ok(canon)
    Err(_) => ()
  }
  if is_symlink(trimmed) {
    return Err(
      WorkspaceScopeError("dangling symlink cannot be canonicalized: " + path),
    )
  }
  let tchars = trimmed.to_array()
  let mut last_slash = -1
  for i = tchars.length() - 1; i >= 0; i = i - 1 {
    if tchars[i] == '/' {
      last_slash = i
      break
    }
  }
  let (parent, leaf) = if last_slash < 0 {
    (".", trimmed)
  } else if last_slash == 0 {
    let lsb = StringBuilder()
    for i = 1; i < tchars.length(); i = i + 1 {
      lsb.write_char(tchars[i])
    }
    ("/", lsb.to_string())
  } else {
    let psb = StringBuilder()
    for i = 0; i < last_slash; i = i + 1 {
      psb.write_char(tchars[i])
    }
    let lsb = StringBuilder()
    for i = last_slash + 1; i < tchars.length(); i = i + 1 {
      lsb.write_char(tchars[i])
    }
    (psb.to_string(), lsb.to_string())
  }
  if leaf.length() == 0 || leaf == "." || leaf == ".." {
    return Err(InvalidInput("invalid leaf component in path: " + path))
  }
  for c in leaf.to_array() {
    if c == '/' || c == '\u0000' {
      return Err(InvalidInput("invalid character in leaf component: " + path))
    }
  }
  let canon_parent = match canonicalize_path(parent) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if !is_dir(canon_parent) {
    return Err(
      WorkspaceScopeError("parent path is not a directory: " + canon_parent),
    )
  }
  Ok(path_join(canon_parent, leaf))
}

///|
pub fn is_executable_file(path : String) -> Bool {
  if path.length() == 0 || ffi_has_nul(path) {
    return false
  }
  let pb = str_to_utf8(path)
  ffi_ds_is_executable(pb, pb.length()) == 1
}

///|
pub fn resolve_trusted_executable(
  candidates : Array[String],
) -> Result[String, DreamscapeError] {
  for candidate in candidates {
    if candidate.length() == 0 || ffi_has_nul(candidate) {
      continue
    }
    let chars = candidate.to_array()
    if chars[0] != '/' {
      continue
    }
    let mut has_dotdot = false
    for part in candidate.split("/") {
      let seg = part.to_owned()
      if seg == ".." {
        has_dotdot = true
        break
      }
    }
    if has_dotdot {
      continue
    }
    if is_executable_file(candidate) {
      return Ok(candidate)
    }
  }
  Err(
    HostCommandError(
      "no trusted absolute executable found in fixed candidate list",
    ),
  )
}

///|
pub fn resolve_trusted_git() -> Result[String, DreamscapeError] {
  resolve_trusted_executable(["/usr/bin/git", "/bin/git", "/usr/local/bin/git"])
}

///|
pub fn stat_path_owner_mode(
  path : String,
) -> Result[(Int, Int, Int64), DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without embedded NUL"))
  }
  let pb = str_to_utf8(path)
  let out : FixedArray[Int64] = FixedArray::make(3, 0L)
  if ffi_ds_stat_uid_mode(pb, pb.length(), out) != 0 {
    return Err(StorageError("failed to stat owner and mode: " + path))
  }
  Ok((out[0].to_int(), out[1].to_int(), out[2]))
}

///|
fn ffi_unescape_mountinfo_path(raw : String) -> String {
  let bytes = str_to_utf8(raw)
  let out : Array[Byte] = []
  let len = bytes.length()
  let mut i = 0
  while i < len {
    if bytes[i] == b'\\' && i + 3 < len {
      let d1 = bytes[i + 1].to_int()
      let d2 = bytes[i + 2].to_int()
      let d3 = bytes[i + 3].to_int()
      if d1 >= 48 && d1 <= 51 && d2 >= 48 && d2 <= 55 && d3 >= 48 && d3 <= 55 {
        let value = ((d1 - 48) << 6) | ((d2 - 48) << 3) | (d3 - 48)
        out.push(value.to_byte())
        i = i + 4
        continue
      }
    }
    out.push(bytes[i])
    i = i + 1
  }
  let decoded = Bytes::makei(out.length(), fn(idx) { out[idx] })
  @utf8.decode_lossy(decoded[:])
}

///|
fn parse_mountinfo_noswap(
  mountinfo_text : String,
  canonical_target : String,
) -> Result[Bool, DreamscapeError] {
  if canonical_target.length() == 0 || !ffi_str_starts_with(canonical_target, "/") {
    return Err(
      MountInvalid("mount path must be canonical absolute: " + canonical_target),
    )
  }
  let mut found = false
  let mut best_len = -1
  let mut best_super_opts = ""
  for raw_line in mountinfo_text.split("\n") {
    let line = raw_line.to_owned()
    if line.length() == 0 {
      continue
    }
    let fields : Array[String] = []
    for part in line.split(" ") {
      fields.push(part.to_owned())
    }
    if fields.length() < 10 {
      continue
    }
    let mut sep = -1
    for i = 6; i < fields.length(); i = i + 1 {
      if fields[i] == "-" {
        sep = i
        break
      }
    }
    if sep < 0 || sep + 3 >= fields.length() {
      continue
    }
    let mp_raw = ffi_unescape_mountinfo_path(fields[4])
    let mp_chars = mp_raw.to_array()
    let mut mp_end = mp_chars.length()
    while mp_end > 1 && mp_chars[mp_end - 1] == '/' {
      mp_end = mp_end - 1
    }
    let mp_sb = StringBuilder()
    for i = 0; i < mp_end; i = i + 1 {
      mp_sb.write_char(mp_chars[i])
    }
    let mp = mp_sb.to_string()
    let matches = mp == canonical_target ||
      mp == "/" ||
      ffi_str_starts_with(canonical_target, mp + "/")
    if matches && mp.length() >= best_len {
      found = true
      best_len = mp.length()
      best_super_opts = fields[sep + 3]
    }
  }
  if !found {
    return Err(
      MountInvalid(
        "no matching mount entry in /proc/self/mountinfo for: " +
        canonical_target,
      ),
    )
  }
  for opt in best_super_opts.split(",") {
    if opt.to_owned() == "noswap" {
      return Ok(true)
    }
  }
  Ok(false)
}

///|
pub fn verify_mount_noswap(
  mount_path : String,
) -> Result[Bool, DreamscapeError] {
  let canon = match canonicalize_path(mount_path) {
    Ok(p) => p
    Err(e) =>
      return Err(
        MountInvalid("cannot canonicalize mount path: " + e.message()),
      )
  }
  let mountinfo = match read_file_text("/proc/self/mountinfo") {
    Ok(text) => text
    Err(e) =>
      return Err(
        MountInvalid("cannot read /proc/self/mountinfo: " + e.message()),
      )
  }
  parse_mountinfo_noswap(mountinfo, canon)
}

///|
#derive(Eq, Debug)
pub(all) struct ConfinedStat {
  kind : Int
  mode : Int
  size_bytes : Int64
  mtime_ns : Int64
  dev_id : Int64
  base_dev_id : Int64
}

///|
pub fn stat_confined(
  base_dir : String,
  rel_path : String,
) -> Result[ConfinedStat, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  let out : FixedArray[Int64] = FixedArray::make(6, 0L)
  match ffi_ds_stat_confined(bb, bb.length(), rb, rb.length(), out) {
    0 =>
      Ok({
        kind: out[0].to_int(),
        mode: out[1].to_int(),
        size_bytes: out[2],
        mtime_ns: out[3],
        dev_id: out[4],
        base_dev_id: out[5],
      })
    -2 =>
      Err(
        StorageError(
          "entry missing during confined stat: " + rel_path,
        ),
      )
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined stat: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed confined stat: " + rel_path))
  }
}

///|
pub fn list_dir_confined(
  base_dir : String,
  rel_dir? : String = "",
) -> Result[Array[String], DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if rel_dir.length() > 0 && !is_safe_relative_path(rel_dir) {
    return Err(
      WorkspaceScopeError("unsafe confined relative directory: " + rel_dir),
    )
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_dir)
  for cap = 4096 {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    let n = ffi_ds_list_dir_confined(
      bb,
      bb.length(),
      rb,
      rb.length(),
      buf,
      cap,
    )
    if n == -2 {
      if cap == 16_777_216 {
        break Err(StorageError("confined directory listing overflow"))
      }
      continue cap * 2
    }
    if n == -3 {
      break Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined dir listing: " +
          rel_dir,
        ),
      )
    }
    if n < 0 {
      break Err(StorageError("failed confined directory listing: " + rel_dir))
    }
    let bytes = Bytes::makei(n, fn(i) { buf[i] })
    let raw = @utf8.decode_lossy(bytes[:])
    if str_to_utf8(raw) != bytes {
      break Err(
        StorageError("directory contains a non-UTF-8 name: " + base_dir),
      )
    }
    let items : Array[String] = []
    for part in raw.split("\u0000") {
      let entry = part.to_owned()
      if entry.length() > 0 {
        items.push(entry)
      }
    }
    items.sort()
    break Ok(items)
  }
}

///|
pub fn read_file_confined(
  base_dir : String,
  rel_path : String,
  max_bytes? : Int = 4_194_304,
) -> Result[Bytes, DreamscapeError] {
  if max_bytes < 0 {
    return Err(InvalidInput("negative file size limit"))
  }
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let st = match stat_confined(base_dir, rel_path) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if st.kind == 3 || st.dev_id != st.base_dev_id {
    return Err(
      WorkspaceScopeError(
        "symlink or cross-device file rejected during confined read: " +
        rel_path,
      ),
    )
  }
  if st.kind != 1 {
    return Err(
      WorkspaceScopeError(
        "non-regular file rejected during confined read: " + rel_path,
      ),
    )
  }
  if st.size_bytes > max_bytes.to_int64() {
    return Err(
      CapacityExceeded("file exceeds confined read limit: " + rel_path),
    )
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  let initial_cap = if st.size_bytes >= 0L &&
    st.size_bytes <= max_bytes.to_int64() {
    st.size_bytes.to_int()
  } else if max_bytes < 65536 {
    max_bytes
  } else {
    65536
  }
  for cap = initial_cap {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    match
      ffi_ds_read_file_confined(bb, bb.length(), rb, rb.length(), buf, cap) {
      -2 if cap < max_bytes => {
        let next_cap = if cap >= max_bytes / 2 {
          max_bytes
        } else if cap < 4096 {
          if 4096 > max_bytes { max_bytes } else { 4096 }
        } else {
          cap * 2
        }
        continue next_cap
      }
      -2 =>
        break Err(
          CapacityExceeded("file exceeds confined read limit: " + rel_path),
        )
      -3 =>
        break Err(
          WorkspaceScopeError(
            "symlink or mount escape rejected during confined read: " +
            rel_path,
          ),
        )
      n if n >= 0 => break Ok(Bytes::makei(n, fn(i) { buf[i] }))
      _ => break Err(StorageError("failed confined file read: " + rel_path))
    }
  }
}

///|
pub fn write_file_confined(
  base_dir : String,
  rel_path : String,
  data : Bytes,
  mode? : Int = 0o644,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  if mode < 0 || mode > 0o7777 {
    return Err(InvalidInput("invalid file mode"))
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  match
    ffi_ds_write_file_confined(
      bb,
      bb.length(),
      rb,
      rb.length(),
      data,
      data.length(),
      mode,
    ) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink, hardlink, or mount escape rejected during confined write: " +
          rel_path,
        ),
      )
    _ => Err(StorageError("failed confined file write: " + rel_path))
  }
}

///|
pub fn mkdir_confined(
  base_dir : String,
  rel_path : String,
  mode? : Int = 0o700,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  if mode < 0 || mode > 0o7777 {
    return Err(InvalidInput("invalid directory mode"))
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  match ffi_ds_mkdir_confined(bb, bb.length(), rb, rb.length(), mode) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined mkdir: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed confined mkdir: " + rel_path))
  }
}

///|
pub fn chmod_fsync_confined(
  base_dir : String,
  rel_path : String,
  mode : Int,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if rel_path.length() > 0 && !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  if mode < 0 || mode > 0o7777 {
    return Err(InvalidInput("invalid chmod mode"))
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  match ffi_ds_chmod_fsync_confined(bb, bb.length(), rb, rb.length(), mode) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined chmod: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed confined chmod and fsync: " + rel_path))
  }
}

///|
pub fn rename_confined(
  base_dir : String,
  src_rel : String,
  dst_rel : String,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(src_rel) {
    return Err(
      WorkspaceScopeError("unsafe confined relative source path: " + src_rel),
    )
  }
  if !is_safe_relative_path(dst_rel) {
    return Err(
      WorkspaceScopeError(
        "unsafe confined relative destination path: " + dst_rel,
      ),
    )
  }
  let bb = str_to_utf8(base_dir)
  let sb = str_to_utf8(src_rel)
  let db = str_to_utf8(dst_rel)
  match
    ffi_ds_rename_confined(
      bb,
      bb.length(),
      sb,
      sb.length(),
      db,
      db.length(),
    ) {
    0 => Ok(())
    -2 =>
      Err(
        StorageError(
          "entry missing during confined rename: " + src_rel + " -> " + dst_rel,
        ),
      )
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined rename: " +
          src_rel +
          " -> " +
          dst_rel,
        ),
      )
    _ =>
      Err(
        StorageError("failed confined rename: " + src_rel + " -> " + dst_rel),
      )
  }
}

///|
pub fn unlink_confined(
  base_dir : String,
  rel_path : String,
  ignore_missing? : Bool = true,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let bb = str_to_utf8(base_dir)
  let rb = str_to_utf8(rel_path)
  let ign = if ignore_missing { 1 } else { 0 }
  match ffi_ds_unlink_confined(bb, bb.length(), rb, rb.length(), ign) {
    0 => Ok(())
    -2 =>
      Err(StorageError("entry missing during confined unlink: " + rel_path))
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during confined unlink: " +
          rel_path,
        ),
      )
    _ => Err(StorageError("failed confined unlink: " + rel_path))
  }
}

///|
/// Returns the Linux kernel mount ID (`statx(..., STATX_MNT_ID)`) for `path`,
/// distinguishing even same-device bind mounts (`Sol H10` / Confined Hydrate).
pub fn stat_mount_id(path : String) -> Result[Int64, DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without NUL"))
  }
  let pb = str_to_utf8(path)
  let mnt = ffi_ds_stat_mount_id(pb, pb.length())
  if mnt <= 0L {
    Err(MountInvalid("cannot read mount id via statx for: " + path))
  } else {
    Ok(mnt)
  }
}

///|
/// A pinned `O_DIRECTORY | O_NOFOLLOW` mount directory file descriptor verified
/// against device ID, Linux `statx` mount ID, and optional `TMPFS_MAGIC`.
pub struct PinnedMountDir {
  fd : Int
  mount_path : String
  dev_id : Int64
  mnt_id : Int64
  fs_magic : Int64
}

///|
pub fn open_mount_dirfd(
  mount_path : String,
  expected_dev_id? : Int64 = 0L,
  expected_mnt_id? : Int64 = 0L,
  require_tmpfs? : Bool = true,
) -> Result[PinnedMountDir, DreamscapeError] {
  if mount_path.length() == 0 || ffi_has_nul(mount_path) {
    return Err(InvalidInput("mount_path must be non-empty without NUL"))
  }
  let pb = str_to_utf8(mount_path)
  let fd = ffi_ds_open_mount_dirfd(
    pb,
    pb.length(),
    expected_dev_id,
    expected_mnt_id,
    if require_tmpfs { 1 } else { 0 },
  )
  if fd < 0 {
    match fd {
      -3 =>
        Err(
          MountInvalid(
            "symlink, escape, or dev_id mismatch opening mount dirfd: " +
            mount_path,
          ),
        )
      -4 =>
        Err(
          MountInvalid(
            "target mount is not verified TMPFS_MAGIC: " + mount_path,
          ),
        )
      -5 =>
        Err(
          MountInvalid(
            "mount_id mismatch (bind mount or remount) opening mount dirfd: " +
            mount_path,
          ),
        )
      _ =>
        Err(
          MountInvalid("failed to open pinned mount dirfd: " + mount_path),
        )
    }
  } else {
    let out : FixedArray[Int64] = FixedArray::make(3, 0L)
    if ffi_ds_dirfd_identity(fd, out) != 0 {
      ignore(ffi_ds_close_fd(fd))
      return Err(MountInvalid("failed to inspect pinned mount dirfd identity"))
    }
    Ok({
      fd,
      mount_path,
      dev_id: out[0],
      mnt_id: out[1],
      fs_magic: out[2],
    })
  }
}

///|
pub fn PinnedMountDir::close(self : PinnedMountDir) -> Unit {
  ignore(ffi_ds_close_fd(self.fd))
}

///|
pub fn PinnedMountDir::mkdir(
  self : PinnedMountDir,
  rel_path : String,
  mode? : Int = 0o700,
) -> Result[Unit, DreamscapeError] {
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  match ffi_ds_mkdir_at_dirfd(self.fd, rb, rb.length(), mode) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned mkdir: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed pinned mkdir: " + rel_path))
  }
}

///|
pub fn PinnedMountDir::write_file(
  self : PinnedMountDir,
  rel_path : String,
  data : Bytes,
  mode? : Int = 0o600,
) -> Result[Unit, DreamscapeError] {
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  match
    ffi_ds_write_file_at_dirfd(self.fd, rb, rb.length(), data, data.length(), mode) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned write: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed pinned write: " + rel_path))
  }
}

///|
pub fn PinnedMountDir::chmod_fsync(
  self : PinnedMountDir,
  rel_path : String,
  mode : Int,
) -> Result[Unit, DreamscapeError] {
  if rel_path.length() > 0 && !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  match ffi_ds_chmod_fsync_at_dirfd(self.fd, rb, rb.length(), mode) {
    0 => Ok(())
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned chmod: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed pinned chmod: " + rel_path))
  }
}

///|
pub fn PinnedMountDir::rename(
  self : PinnedMountDir,
  src_rel : String,
  dst_rel : String,
) -> Result[Unit, DreamscapeError] {
  if !is_safe_relative_path(src_rel) || !is_safe_relative_path(dst_rel) {
    return Err(
      WorkspaceScopeError(
        "unsafe confined relative rename: " + src_rel + " -> " + dst_rel,
      ),
    )
  }
  let sb = str_to_utf8(src_rel)
  let db = str_to_utf8(dst_rel)
  match
    ffi_ds_rename_at_dirfd(self.fd, sb, sb.length(), db, db.length()) {
    0 => Ok(())
    -2 =>
      Err(
        StorageError(
          "entry missing during pinned rename: " + src_rel + " -> " + dst_rel,
        ),
      )
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned rename: " +
          src_rel +
          " -> " +
          dst_rel,
        ),
      )
    _ => Err(StorageError("failed pinned rename: " + src_rel + " -> " + dst_rel))
  }
}

///|
pub fn PinnedMountDir::unlink(
  self : PinnedMountDir,
  rel_path : String,
  ignore_missing? : Bool = true,
) -> Result[Unit, DreamscapeError] {
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  match
    ffi_ds_unlink_at_dirfd(
      self.fd,
      rb,
      rb.length(),
      if ignore_missing { 1 } else { 0 },
    ) {
    0 => Ok(())
    -2 => Err(StorageError("entry missing during pinned unlink: " + rel_path))
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned unlink: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed pinned unlink: " + rel_path))
  }
}

///|
pub fn PinnedMountDir::stat(
  self : PinnedMountDir,
  rel_path : String,
) -> Result[ConfinedStat, DreamscapeError] {
  if !is_safe_relative_path(rel_path) {
    return Err(
      WorkspaceScopeError("unsafe confined relative path: " + rel_path),
    )
  }
  let rb = str_to_utf8(rel_path)
  let out : FixedArray[Int64] = FixedArray::make(6, 0L)
  match ffi_ds_stat_at_dirfd(self.fd, rb, rb.length(), out) {
    0 =>
      Ok({
        kind: out[0].to_int(),
        mode: out[1].to_int(),
        size_bytes: out[2],
        mtime_ns: out[3],
        dev_id: out[4],
        base_dev_id: out[5],
      })
    -2 => Err(StorageError("entry missing during pinned stat: " + rel_path))
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during pinned stat: " + rel_path,
        ),
      )
    _ => Err(StorageError("failed pinned stat: " + rel_path))
  }
}

///|
/// Opens, validates (regular file, O_NOFOLLOW, non-tmpfs/non-ramfs persistent fs),
/// reads exact bytes, and fsyncs both the file fd and its parent directory (`Sol H1`).
pub fn read_and_fsync_checkpoint(
  path : String,
  max_bytes? : Int = 4_194_304,
) -> Result[Bytes, String] {
  if path.length() == 0 || ffi_has_nul(path) || max_bytes < 0 {
    return Err("checkpoint_receipt_read_failed")
  }
  let pb = str_to_utf8(path)
  let size_hint = file_size(path)
  if size_hint > max_bytes.to_int64() {
    return Err("checkpoint_receipt_file_too_large")
  }
  let initial_cap = if size_hint > 0L {
    size_hint.to_int()
  } else if max_bytes < 4096 {
    max_bytes
  } else {
    4096
  }
  for cap = initial_cap {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    match ffi_ds_read_and_fsync_checkpoint(pb, pb.length(), buf, cap) {
      -2 if cap < max_bytes => continue max_bytes
      -2 => break Err("checkpoint_receipt_file_too_large")
      -3 => break Err("checkpoint_receipt_file_missing")
      -4 => break Err("checkpoint_receipt_symlink_rejected")
      -5 => break Err("checkpoint_receipt_not_regular_file")
      -6 => break Err("checkpoint_receipt_volatile_fs_rejected")
      -7 => break Err("checkpoint_receipt_fsync_failed")
      n if n >= 0 => break Ok(Bytes::makei(n, fn(i) { buf[i] }))
      _ => break Err("checkpoint_receipt_read_failed")
    }
  }
}

///|
/// Destination lock & stat fingerprint recorded before backup publication (`Sol H8`).
pub(all) struct LockedFileFingerprint {
  exists : Bool
  fd : Int
  dev_id : Int64
  ino : Int64
  size : Int64
  mtime_ns : Int64
  ctime_ns : Int64
}

///|
pub fn lock_existing_file_stat(
  path : String,
) -> Result[LockedFileFingerprint, DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without NUL"))
  }
  let pb = str_to_utf8(path)
  let out : FixedArray[Int64] = FixedArray::make(7, 0L)
  match ffi_ds_lock_existing_file_stat(pb, pb.length(), out) {
    0 =>
      Ok({
        exists: false,
        fd: -1,
        dev_id: 0L,
        ino: 0L,
        size: 0L,
        mtime_ns: 0L,
        ctime_ns: 0L,
      })
    1 =>
      Ok({
        exists: true,
        fd: out[1].to_int(),
        dev_id: out[2],
        ino: out[3],
        size: out[4],
        mtime_ns: out[5],
        ctime_ns: out[6],
      })
    -2 =>
      Err(
        AuthorityConflict(
          "backup destination is currently locked by another writer: " + path,
        ),
      )
    -3 =>
      Err(
        InvalidInput(
          "refusing symlink or non-regular backup destination: " + path,
        ),
      )
    _ =>
      Err(
        StorageError("failed to lock/stat backup destination: " + path),
      )
  }
}

///|
const BACKUP_RENAME_ROLLBACK_FAILED_PREFIX : String = "concurrent backup race rollback failed; displaced backup preserved at staged path"

///|
pub fn rename_confined_checked(
  base_dir : String,
  src_rel : String,
  dst_rel : String,
  fp : LockedFileFingerprint,
) -> Result[Unit, DreamscapeError] {
  if base_dir.length() == 0 || ffi_has_nul(base_dir) {
    return Err(InvalidInput("base_dir must be non-empty without NUL"))
  }
  if !is_safe_relative_path(src_rel) || !is_safe_relative_path(dst_rel) {
    return Err(
      WorkspaceScopeError(
        "unsafe confined relative path in checked rename: " +
        src_rel +
        " -> " +
        dst_rel,
      ),
    )
  }
  let bb = str_to_utf8(base_dir)
  let sb = str_to_utf8(src_rel)
  let db = str_to_utf8(dst_rel)
  let noreplace = if fp.exists { 0 } else { 1 }
  match
    ffi_ds_rename_confined_checked(
      bb,
      bb.length(),
      sb,
      sb.length(),
      db,
      db.length(),
      noreplace,
      fp.fd,
      fp.dev_id,
      fp.ino,
      fp.size,
      fp.mtime_ns,
      fp.ctime_ns,
    ) {
    0 => Ok(())
    -2 =>
      Err(
        StorageError(
          "entry missing during checked backup rename: " +
          src_rel +
          " -> " +
          dst_rel,
        ),
      )
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during checked backup rename: " +
          src_rel +
          " -> " +
          dst_rel,
        ),
      )
    -4 =>
      Err(
        AuthorityConflict(
          "backup destination changed concurrently between verification and publish; aborting fail-closed without removing destination sidecars: " +
          dst_rel,
        ),
      )
    -5 =>
      Err(
        StorageError(
          BACKUP_RENAME_ROLLBACK_FAILED_PREFIX + ": " + dst_rel,
        ),
      )
    _ =>
      Err(
        StorageError(
          "failed checked backup rename: " + src_rel + " -> " + dst_rel,
        ),
      )
  }
}

///|
pub fn rename_path_checked(
  src_path : String,
  dst_parent : String,
  dst_leaf : String,
  fp : LockedFileFingerprint,
) -> Result[Unit, DreamscapeError] {
  if src_path.length() == 0 ||
    dst_parent.length() == 0 ||
    ffi_has_nul(src_path) ||
    ffi_has_nul(dst_parent) ||
    !is_safe_relative_path(dst_leaf) {
    return Err(InvalidInput("invalid path in checked rename"))
  }
  let sb = str_to_utf8(src_path)
  let pb = str_to_utf8(dst_parent)
  let lb = str_to_utf8(dst_leaf)
  let noreplace = if fp.exists { 0 } else { 1 }
  match
    ffi_ds_rename_path_checked(
      sb,
      sb.length(),
      pb,
      pb.length(),
      lb,
      lb.length(),
      noreplace,
      fp.fd,
      fp.dev_id,
      fp.ino,
      fp.size,
      fp.mtime_ns,
      fp.ctime_ns,
    ) {
    0 => Ok(())
    -2 => Err(StorageError("entry missing during checked rename: " + dst_leaf))
    -3 =>
      Err(
        WorkspaceScopeError(
          "symlink or mount escape rejected during checked rename: " + dst_leaf,
        ),
      )
    -4 =>
      Err(
        AuthorityConflict(
          "backup destination changed concurrently between verification and publish; aborting fail-closed without removing destination sidecars: " +
          dst_leaf,
        ),
      )
    -5 =>
      Err(
        StorageError(
          BACKUP_RENAME_ROLLBACK_FAILED_PREFIX + ": " + dst_leaf,
        ),
      )
    _ => Err(StorageError("failed checked rename: " + dst_leaf))
  }
}

///|
pub fn sha256_file_hex(path : String) -> Result[String, DreamscapeError] {
  if path.length() == 0 || ffi_has_nul(path) {
    return Err(InvalidInput("path must be non-empty without NUL"))
  }
  let pb = str_to_utf8(path)
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  if ffi_ds_sha256_file(pb, pb.length(), out) != 0 {
    return Err(StorageError("failed to compute sha256 of file: " + path))
  }
  let hex = "0123456789abcdef".to_array()
  let sb = StringBuilder()
  for b in out {
    let v = b.to_int()
    sb.write_char(hex[v >> 4])
    sb.write_char(hex[v & 15])
  }
  Ok(sb.to_string())
}

///|
pub fn self_binary_sha256_hex() -> Result[String, DreamscapeError] {
  sha256_file_hex("/proc/self/exe")
}

///|
fn ffi_u64_hex(v : Int64) -> String {
  let hex = "0123456789abcdef".to_array()
  let mut u = v.reinterpret_as_uint64()
  if u == 0UL {
    return "0"
  }
  let digits : Array[Char] = []
  while u > 0UL {
    digits.push(hex[(u & 15UL).to_int()])
    u = u >> 4
  }
  let sb = StringBuilder()
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(digits[i])
  }
  sb.to_string()
}

///|
pub fn fs_magic_name(fs_magic : Int64) -> String {
  match fs_magic {
    0x01021994L => "tmpfs"
    0x858458f6L => "ramfs"
    0x958458f6L => "hugetlbfs"
    0x9123683eL => "btrfs"
    0xef53L => "ext4"
    0x58465342L => "xfs"
    0x2fc12fc1L => "zfs"
    0xf2f52010L => "f2fs"
    0xca451a4eL => "bcachefs"
    0x42535041L => "apfs"
    0x3153464aL => "jfs"
    0x7366746eL => "ntfs3"
    0x5346544eL => "ntfs"
    0x794c7630L => "overlayfs"
    0x6969L => "nfs"
    0x9fa0L => "proc"
    0x62656572L => "sysfs"
    _ => "unknown(0x" + ffi_u64_hex(fs_magic) + ")"
  }
}

///|
pub fn is_verified_persistent_fs_magic(fs_magic : Int64) -> Bool {
  match fs_magic {
    0x9123683eL // btrfs
    | 0xef53L // ext2/ext3/ext4
    | 0x58465342L // xfs
    | 0x2fc12fc1L // zfs
    | 0xf2f52010L // f2fs
    | 0xca451a4eL // bcachefs
    | 0x42535041L // apfs
    | 0x3153464aL // jfs
    | 0x7366746eL // ntfs3
    | 0x5346544eL => true // ntfs
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MountStat {
  total_bytes : Int64
  free_bytes : Int64
  used_bytes : Int64
  total_inodes : Int64
  free_inodes : Int64
  used_inodes : Int64
  fs_magic : Int64
  dev_id : Int64
  is_tmpfs : Bool
}

///|
pub fn stat_mount(path : String) -> Result[MountStat, DreamscapeError] {
  let pb = str_to_utf8(path)
  let out : FixedArray[Int64] = FixedArray::make(8, 0L)
  let rc = ffi_ds_stat_mount(pb, pb.length(), out)
  if rc != 0 {
    return Err(MountInvalid("cannot stat mount path: " + path))
  }
  Ok({
    total_bytes: out[0],
    free_bytes: out[1],
    used_bytes: out[2],
    total_inodes: out[3],
    free_inodes: out[4],
    used_inodes: out[5],
    fs_magic: out[6],
    dev_id: out[7],
    is_tmpfs: out[6] == TMPFS_MAGIC,
  })
}

///|
pub fn fsync_path(path : String) -> Result[Unit, DreamscapeError] {
  let pb = str_to_utf8(path)
  if ffi_ds_fsync_path(pb, pb.length()) == 0 {
    Ok(())
  } else {
    Err(StorageError("fsync failed: " + path))
  }
}

///|
pub fn atomic_rename(src : String, dst : String) -> Result[Unit, DreamscapeError] {
  let sb = str_to_utf8(src)
  let db = str_to_utf8(dst)
  if ffi_ds_atomic_rename(sb, sb.length(), db, db.length()) == 0 {
    Ok(())
  } else {
    Err(StorageError("atomic rename failed: " + src + " -> " + dst))
  }
}

///|
pub fn mkdir_p(path : String, mode? : Int = 0o755) -> Result[Unit, DreamscapeError] {
  let pb = str_to_utf8(path)
  if ffi_ds_mkdir_p(pb, pb.length(), mode) == 0 {
    Ok(())
  } else {
    Err(StorageError("mkdir -p failed: " + path))
  }
}

///|
pub fn path_kind(path : String) -> Int {
  let pb = str_to_utf8(path)
  ffi_ds_path_kind(pb, pb.length())
}

///|
pub fn path_exists(path : String) -> Bool {
  path_kind(path) != 0
}

///|
pub fn is_file(path : String) -> Bool {
  path_kind(path) == 1
}

///|
pub fn is_dir(path : String) -> Bool {
  path_kind(path) == 2
}

///|
pub fn is_symlink(path : String) -> Bool {
  path_kind(path) == 3
}

///|
pub fn file_size(path : String) -> Int64 {
  let pb = str_to_utf8(path)
  ffi_ds_file_size(pb, pb.length())
}

///|
pub fn file_mtime_ns(path : String) -> Int64 {
  let pb = str_to_utf8(path)
  ffi_ds_file_mtime_ns(pb, pb.length())
}

///|
pub fn read_file_text(path : String, max_bytes? : Int = 4_194_304) -> Result[String, DreamscapeError] {
  if max_bytes < 0 {
    return Err(InvalidInput("negative file size limit"))
  }
  let pb = str_to_utf8(path)
  let size_hint = file_size(path)
  let initial_cap = if size_hint > 0L && size_hint < max_bytes.to_int64() {
    size_hint.to_int()
  } else if max_bytes < 65536 {
    max_bytes
  } else {
    65536
  }
  for cap = initial_cap {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    match ffi_ds_read_file_exact(pb, pb.length(), buf, cap) {
      -2 if cap < max_bytes => continue max_bytes
      -2 => break Err(StorageError("file exceeds size limit: " + path))
      n if n >= 0 => break Ok(fixed_bytes_to_string(buf, n))
      _ => break Err(StorageError("failed to read file: " + path))
    }
  }
}

///|
pub fn write_file_bytes_sync(
  path : String,
  data : Bytes,
  mode? : Int = 0o644,
) -> Result[Unit, DreamscapeError] {
  let parent = parent_dir(path)
  if parent != "." {
    match mkdir_p(parent, mode=0o755) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let pb = str_to_utf8(path)
  if ffi_ds_write_file_sync(pb, pb.length(), data, data.length(), mode) != 0 {
    return Err(StorageError("failed to write and sync file: " + path))
  }
  fsync_path(parent)
}

///|
pub fn write_file_atomic(
  path : String,
  content : String,
  mode? : Int = 0o600,
) -> Result[Unit, DreamscapeError] {
  write_file_bytes_atomic(path, str_to_utf8(content), mode)
}

///|
fn write_file_bytes_atomic(
  path : String,
  data : Bytes,
  mode : Int32,
) -> Result[Unit, DreamscapeError] {
  let parent = parent_dir(path)
  if parent != "." {
    match mkdir_p(parent, mode=0o700) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let suffix = match os_random_hex(16) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  let tmp = path + ".tmp." + suffix
  let tb = str_to_utf8(tmp)
  if ffi_ds_write_file_exclusive(tb, tb.length(), data, data.length(), mode) !=
    0 {
    return Err(StorageError("failed to write and sync temp file: " + tmp))
  }
  match atomic_rename(tmp, path) {
    Err(e) => {
      ignore(remove_file(tmp))
      Err(e)
    }
    Ok(_) => fsync_path(parent)
  }
}

///|
pub fn flock_acquire(path : String) -> Result[Int32, DreamscapeError] {
  let pb = str_to_utf8(path)
  match ffi_ds_flock_acquire(pb, pb.length()) {
    -2 =>
      Err(AuthorityConflict("writer exclusion lock is already held: " + path))
    fd if fd >= 0 => Ok(fd)
    _ => Err(StorageError("failed to acquire writer lock: " + path))
  }
}

///|
pub fn flock_release(fd : Int32) -> Result[Unit, DreamscapeError] {
  if ffi_ds_flock_release(fd) == 0 {
    Ok(())
  } else {
    Err(StorageError("failed to release writer lock"))
  }
}

///|
pub fn os_random_hex(nbytes : Int32) -> Result[String, DreamscapeError] {
  if nbytes < 0 || nbytes > 4096 {
    return Err(InvalidInput("random byte count must be between 0 and 4096"))
  }
  let random : FixedArray[Byte] = FixedArray::make(nbytes, b'\x00')
  if ffi_ds_getrandom_bytes(random, nbytes) != 0 {
    return Err(StorageError("failed to obtain OS randomness"))
  }
  let hex = "0123456789abcdef".to_array()
  let out = StringBuilder()
  for byte in random {
    let value = byte.to_int()
    out.write_char(hex[value >> 4])
    out.write_char(hex[value & 15])
  }
  Ok(out.to_string())
}

///|
pub fn file_mode(path : String) -> Result[Int32, DreamscapeError] {
  let pb = str_to_utf8(path)
  let mode = ffi_ds_file_mode(pb, pb.length())
  if mode >= 0 {
    Ok(mode)
  } else {
    Err(StorageError("failed to read file mode: " + path))
  }
}

///|
pub fn chmod(path : String, mode : Int32) -> Result[Unit, DreamscapeError] {
  let pb = str_to_utf8(path)
  if ffi_ds_chmod(pb, pb.length(), mode) == 0 {
    Ok(())
  } else {
    Err(StorageError("failed to set and sync file mode: " + path))
  }
}

///|
pub fn remove_file(path : String) -> Result[Unit, DreamscapeError] {
  let pb = str_to_utf8(path)
  if ffi_ds_remove_file(pb, pb.length()) == 0 {
    Ok(())
  } else {
    Err(StorageError("failed to remove path: " + path))
  }
}

///|
pub fn list_dir(path : String) -> Result[Array[String], DreamscapeError] {
  let pb = str_to_utf8(path)
  for cap = 4096 {
    let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
    let n = ffi_ds_list_dir(pb, pb.length(), buf, cap)
    if n == -2 {
      if cap == 16_777_216 {
        break Err(StorageError("directory listing overflow"))
      }
      continue cap * 2
    }
    if n < 0 {
      break Err(StorageError("failed to list directory: " + path))
    }
    let bytes = Bytes::makei(n, fn(i) { buf[i] })
    let raw = @utf8.decode_lossy(bytes[:])
    if str_to_utf8(raw) != bytes {
      break Err(StorageError("directory contains a non-UTF-8 name: " + path))
    }
    let items : Array[String] = []
    for part in raw.split("\u0000") {
      let entry = part.to_owned()
      if entry.length() > 0 {
        items.push(entry)
      }
    }
    items.sort()
    break Ok(items)
  }
}

///|
pub fn getuid() -> Int {
  ffi_ds_getuid()
}

///|
pub fn geteuid() -> Int {
  ffi_ds_geteuid()
}

///|
pub fn getpid() -> Int {
  ffi_ds_getpid()
}

///|
#derive(Eq, Debug)
pub(all) struct ProcResult {
  returncode : Int
  stdout : String
  stderr : String
}

///|
pub fn run_argv(
  argv : Array[String],
  cwd? : String = "",
  timeout_ms~ : Int32 = 120_000,
) -> Result[ProcResult, DreamscapeError] {
  if argv.length() == 0 {
    return Err(InvalidInput("empty argv"))
  }
  if argv.length() > 255 || timeout_ms <= 0 {
    return Err(InvalidInput("invalid argument count or timeout"))
  }
  let buf : Array[Byte] = []
  for arg in argv {
    let b = str_to_utf8(arg)
    for i = 0; i < b.length(); i = i + 1 {
      if b[i] == b'\x00' {
        return Err(InvalidInput("argv contains an embedded NUL"))
      }
      buf.push(b[i])
    }
    buf.push(b'\x00')
  }
  let argv_bytes = Bytes::makei(buf.length(), fn(i) { buf[i] })
  let cwd_bytes = str_to_utf8(cwd)
  let out_cap = 262144
  let err_cap = 262144
  let out_buf : FixedArray[Byte] = FixedArray::make(out_cap, b'\x00')
  let err_buf : FixedArray[Byte] = FixedArray::make(err_cap, b'\x00')
  let lens : FixedArray[Int] = FixedArray::make(2, 0)
  let rc = ffi_ds_run_argv(
    argv_bytes,
    argv_bytes.length(),
    cwd_bytes,
    cwd_bytes.length(),
    out_buf,
    out_cap,
    err_buf,
    err_cap,
    lens,
    timeout_ms,
  )
  match rc {
    -2 => return Err(InvalidInput("invalid argv or subprocess path"))
    -3 => return Err(HostCommandError("process timed out: " + argv[0]))
    -4 =>
      return Err(HostCommandError("process output exceeds limit: " + argv[0]))
    -5 => return Err(HostCommandError("failed to wait for process: " + argv[0]))
    n if n < 0 =>
      return Err(HostCommandError("failed to run process: " + argv[0]))
    _ => ()
  }
  Ok({
    returncode: rc,
    stdout: fixed_bytes_to_string(out_buf, lens[0]),
    stderr: fixed_bytes_to_string(err_buf, lens[1]),
  })
}

///|
pub fn run_argv_absolute(
  argv : Array[String],
  cwd? : String = "",
  timeout_ms~ : Int32 = 120_000,
) -> Result[ProcResult, DreamscapeError] {
  if argv.length() == 0 {
    return Err(InvalidInput("empty argv"))
  }
  let exe = argv[0]
  if exe.length() == 0 || ffi_has_nul(exe) || !ffi_str_starts_with(exe, "/") {
    return Err(
      InvalidInput(
        "protected executable must be an absolute path (no inherited PATH lookup): " +
        exe,
      ),
    )
  }
  for part in exe.split("/") {
    if part.to_owned() == ".." {
      return Err(
        InvalidInput("protected executable path must not contain '..': " + exe),
      )
    }
  }
  run_argv(argv, cwd~, timeout_ms~)
}
