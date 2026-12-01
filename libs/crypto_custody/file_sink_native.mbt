// Native POSIX crash-consistent single-file durable journal sink (`RB-17`, `SCR-015`).
// Persists BOTH anchor metadata and authenticated snapshot payload inside ONE single
// atomic file (`journal.v3`) via O_CREAT|O_EXCL|O_NOFOLLOW temp file -> write loop
// -> fsync(fd) -> close -> single atomic rename -> fsync(dir_fd), guarded by an
// exclusive POSIX flock (`custody.lock`). Eliminates any two-rename torn-crash window
// and cleans up stale `journal.v3.tmp.*` files on open.

///|
#borrow(out_buf)
extern "c" fn ffi_custody_getrandom(out_buf : FixedArray[Byte], len : Int) -> Int = "custody_fs_getrandom"

///|
#borrow(path)
extern "c" fn ffi_custody_mkdir_p(path : Bytes, path_len : Int, mode : Int) -> Int = "custody_fs_mkdir_p"

///|
#borrow(path, data)
extern "c" fn ffi_custody_atomic_write(
  path : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "custody_fs_atomic_write"

///|
#borrow(path)
extern "c" fn ffi_custody_file_size(path : Bytes, path_len : Int) -> Int = "custody_fs_file_size"

///|
#borrow(path, out_buf)
extern "c" fn ffi_custody_read_file(
  path : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "custody_fs_read_file"

///|
#borrow(path)
extern "c" fn ffi_custody_acquire_flock(path : Bytes, path_len : Int) -> Int = "custody_fs_acquire_flock"

///|
extern "c" fn ffi_custody_release_flock(fd : Int) -> Int = "custody_fs_release_flock"

///|
#borrow(path)
extern "c" fn ffi_custody_clean_stale_temps(path : Bytes, path_len : Int) -> Int = "custody_fs_clean_stale_temps"

///|
/// Cryptographic 32-byte random key material from OS CSPRNG (`getrandom(2)`).
/// Fails closed if OS CSPRNG fails or returns all-zero bytes; NEVER falls back to a public constant.
fn platform_csprng_32() -> Bytes raise CustodyError {
  let buf : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let n = ffi_custody_getrandom(buf, 32)
  if n != 32 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="os_csprng_unavailable",
    )
  }
  let mut nonzero = 0
  for i = 0; i < 32; i = i + 1 {
    nonzero = nonzero | buf[i].to_int()
  }
  if nonzero == 0 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="os_csprng_returned_zero",
    )
  }
  let out = Bytes::from_array(buf)
  zeroize_fixed(buf)
  out
}

///|
fn platform_entropy_32(counter : UInt64) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let n = ffi_custody_getrandom(buf, 32)
  if n == 32 {
    let out = Bytes::from_array(buf)
    zeroize_fixed(buf)
    return out
  }
  let fallback = concat_chunks([
    @utf8.encode("selune:custody:lineage-fallback:v1:"),
    encode_i64_be(counter.reinterpret_as_int64()),
  ])
  sha256_digest32(fallback).to_bytes()
}

///|
fn native_read_all_opt(path : String) -> Bytes? raise CustodyError {
  let pbytes = @utf8.encode(path)
  let sz = ffi_custody_file_size(pbytes, pbytes.length())
  if sz == -3 {
    return None
  }
  if sz < 0 {
    raise CustodyError::sink_failure("file_size_failed_or_symlink:" + path)
  }
  if sz == 0 {
    return Some(b"")
  }
  let buf : FixedArray[Byte] = FixedArray::make(sz, b'\x00')
  let n = ffi_custody_read_file(pbytes, pbytes.length(), buf, sz)
  if n != sz {
    raise CustodyError::sink_failure("file_read_short_or_failed:" + path)
  }
  Some(Bytes::from_array(buf))
}

///|
fn native_atomic_write(path : String, data : Bytes) -> Unit raise CustodyError {
  let pbytes = @utf8.encode(path)
  let rc = ffi_custody_atomic_write(pbytes, pbytes.length(), data, data.length())
  if rc != 0 {
    raise CustodyError::sink_failure("atomic_write_fsync_failed:" + path)
  }
}

///|
priv struct ParsedJournalFile {
  anchor : DurableAnchor
  snapshot_bytes : Bytes
}

///|
/// Formats a single crash-consistent `journal.v3` container binding anchor metadata
/// and exact snapshot payload bytes into one atomic file.
fn format_journal_file_v3(
  anchor : DurableAnchor,
  snapshot_bytes : Bytes,
) -> Bytes {
  let hdr = "SELUNE_CUSTODY_FILE_V3|" +
    anchor.lineage_id +
    "|" +
    anchor.high_water_seq.to_string() +
    "|" +
    snapshot_bytes.length().to_string() +
    "|" +
    anchor.last_snapshot_digest.to_hex() +
    "\n"
  concat_chunks([@utf8.encode(hdr), snapshot_bytes])
}

///|
/// Strictly parses and verifies a single-file `journal.v3` container.
/// Fails closed on any header corruption, truncated payload, trailing bytes, or digest mismatch.
fn parse_journal_file_v3(raw : Bytes) -> ParsedJournalFile raise CustodyError {
  // Locate the first '\n' byte separating ASCII header line from exact snapshot bytes
  let mut nl_pos = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'\n' {
      nl_pos = i
      break
    }
  }
  if nl_pos <= 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_file_missing_header_newline",
    )
  }
  let hdr_arr : FixedArray[Byte] = FixedArray::make(nl_pos, b'\x00')
  for i = 0; i < nl_pos; i = i + 1 {
    hdr_arr[i] = raw[i]
  }
  let hdr_str = try {
    @utf8.decode(Bytes::from_array(hdr_arr))
  } catch {
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="journal_file_header_invalid_utf8",
      )
  }
  let parts = split_by_char(hdr_str, '|')
  if parts.length() != 5 || parts[0] != "SELUNE_CUSTODY_FILE_V3" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_file_malformed_header",
    )
  }
  let lineage_id = parts[1]
  if digest32_from_hex(lineage_id) is None {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_file_invalid_lineage_id",
    )
  }
  let seq = match parse_uint64_strict(parts[2]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="journal_file_invalid_seq",
      )
  }
  let declared_len = match parse_count_strict(parts[3]) {
    Some(v) if v > 0 => v
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="journal_file_invalid_payload_len",
      )
  }
  let declared_digest = match digest32_from_hex(parts[4]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="journal_file_invalid_digest",
      )
  }
  let payload_start = nl_pos + 1
  let actual_len = raw.length() - payload_start
  if actual_len != declared_len {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_file_payload_length_mismatch",
    )
  }
  let payload_arr : FixedArray[Byte] = FixedArray::make(actual_len, b'\x00')
  for i = 0; i < actual_len; i = i + 1 {
    payload_arr[i] = raw[payload_start + i]
  }
  let payload_bytes = Bytes::from_array(payload_arr)
  let actual_digest = sha256_digest32(payload_bytes)
  if !ct_equal_bytes_internal(
      actual_digest.to_bytes(),
      declared_digest.to_bytes(),
    ) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="on_disk_journal_file_digest_mismatch",
    )
  }
  // Cross-check embedded V3 snapshot header matches container header
  let snap_anchor = match extract_anchor_from_snapshot_bytes(payload_bytes) {
    Some(a) => a
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="on_disk_snapshot_header_corrupt",
      )
  }
  if snap_anchor.lineage_id != lineage_id ||
    snap_anchor.high_water_seq != seq ||
    !ct_equal_bytes_internal(
      snap_anchor.last_snapshot_digest.to_bytes(),
      declared_digest.to_bytes(),
    ) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="on_disk_container_snapshot_metadata_mismatch",
    )
  }
  { anchor: snap_anchor, snapshot_bytes: payload_bytes }
}

///|
/// Real POSIX crash-consistent single-file durable journal sink storing both
/// rollback anchor metadata and authenticated snapshot bytes inside `journal.v3`
/// across process restarts (`RB-17`, `SCR-015`).
pub struct FileJournalSink {
  priv dir_path : String
  priv journal_file_path : String
  priv mut lock_fd : Int
  priv mut closed : Bool
}

///|
pub fn FileJournalSink::is_native_supported() -> Bool {
  true
}

///|
/// Opens (or creates) a POSIX durable journal directory under `dir_path`,
/// acquires an exclusive `flock` on `custody.lock`, cleans up any crash-interrupted
/// stale `journal.v3.tmp.*` files, and verifies `journal.v3` fail-closed if present.
pub fn FileJournalSink::open(
  dir_path : String,
) -> FileJournalSink raise CustodyError {
  if dir_path.length() == 0 || contains_wire_delimiter(dir_path) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_file_journal_dir_path",
    )
  }
  let dir_bytes = @utf8.encode(dir_path)
  if ffi_custody_mkdir_p(dir_bytes, dir_bytes.length(), 0o700) != 0 {
    raise CustodyError::sink_failure("mkdir_p_failed:" + dir_path)
  }
  let lock_path = dir_path + "/custody.lock"
  let lock_bytes = @utf8.encode(lock_path)
  let lfd = ffi_custody_acquire_flock(lock_bytes, lock_bytes.length())
  if lfd == -2 {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_dir_locked_by_another_instance",
    )
  }
  if lfd < 0 {
    raise CustodyError::sink_failure("acquire_flock_failed:" + lock_path)
  }

  // Clean up any stale crash-interrupted journal.v3.tmp.* files while holding exclusive flock
  if ffi_custody_clean_stale_temps(dir_bytes, dir_bytes.length()) < 0 {
    let _ = ffi_custody_release_flock(lfd)
    raise CustodyError::sink_failure("clean_stale_temp_files_failed:" + dir_path)
  }

  let journal_file_path = dir_path + "/journal.v3"
  let verify_res : Result[Unit, CustodyError] = try {
    match native_read_all_opt(journal_file_path) {
      None => Ok(())
      Some(raw) => {
        let _ = parse_journal_file_v3(raw)
        Ok(())
      }
    }
  } catch {
    err => Err(err)
  }
  match verify_res {
    Err(err) => {
      let _ = ffi_custody_release_flock(lfd)
      raise err
    }
    Ok(_) => ()
  }
  { dir_path, journal_file_path, lock_fd: lfd, closed: false }
}

///|
pub fn FileJournalSink::dir_path(self : FileJournalSink) -> String {
  self.dir_path
}

///|
pub fn FileJournalSink::close(self : FileJournalSink) -> Unit {
  if !self.closed && self.lock_fd >= 0 {
    let _ = ffi_custody_release_flock(self.lock_fd)
    self.lock_fd = -1
    self.closed = true
  }
}

///|
/// Reads and verifies the committed anchor directly from `journal.v3`.
/// Returns `Ok(None)` ONLY when `journal.v3` does not exist (ENOENT);
/// fails closed with `Err(...)` on closed sink, I/O error, symlink, or file corruption.
#warnings("-result_error_return")
pub fn FileJournalSink::read_anchor(
  self : FileJournalSink,
) -> Result[DurableAnchor?, CustodyError] {
  if self.closed {
    return Err(CustodyError::sink_failure("file_journal_sink_closed"))
  }
  try {
    match native_read_all_opt(self.journal_file_path) {
      None => Ok(None)
      Some(raw) => {
        let parsed = parse_journal_file_v3(raw)
        Ok(Some(parsed.anchor))
      }
    }
  } catch {
    err => Err(err)
  }
}

///|
pub fn FileJournalSink::high_water_sequence(self : FileJournalSink) -> UInt64 {
  match self.read_anchor() {
    Ok(Some(a)) => a.high_water_seq
    _ => 0UL
  }
}

///|
pub fn FileJournalSink::latest_snapshot(self : FileJournalSink) -> Bytes? {
  if self.closed {
    return None
  }
  try {
    match native_read_all_opt(self.journal_file_path) {
      None => None
      Some(raw) => Some(parse_journal_file_v3(raw).snapshot_bytes)
    }
  } catch {
    _ => None
  }
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  if self.closed {
    return Err(CustodyError::sink_failure("file_journal_sink_closed"))
  }
  if snapshot_bytes.length() == 0 {
    return Err(
      CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="empty_snapshot_bytes_rejected",
      ),
    )
  }
  let candidate_anchor = match extract_anchor_from_snapshot_bytes(snapshot_bytes) {
    Some(a) => a
    None =>
      return Err(
        CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="unframed_snapshot_rejected_by_file_sink",
        ),
      )
  }
  if candidate_anchor.high_water_seq != sequence {
    return Err(
      CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id="",
        request_id="",
        reason="snapshot_header_seq_mismatch",
      ),
    )
  }
  match self.read_anchor() {
    Err(err) => return Err(err)
    Ok(Some(cur)) => {
      if candidate_anchor.lineage_id != cur.lineage_id {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_lineage_mismatch",
          ),
        )
      }
      if sequence < cur.high_water_seq {
        return Err(
          CustodyError::rollback_rejected("file_sink_sequence_rollback_rejected"),
        )
      }
    }
    Ok(None) => ()
  }
  let container = format_journal_file_v3(candidate_anchor, snapshot_bytes)
  let write_res : Result[Unit, CustodyError] = try {
    native_atomic_write(self.journal_file_path, container)
    Ok(())
  } catch {
    err => Err(err)
  }
  write_res
}

///|
pub impl DurableJournalSink for FileJournalSink with high_water_sequence(self) {
  FileJournalSink::high_water_sequence(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with latest_snapshot(self) {
  FileJournalSink::latest_snapshot(self)
}

///|
pub fn FileJournalSink::is_persistent_storage(
  self : FileJournalSink,
) -> Bool {
  let _ = self.dir_path
  true
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with read_anchor(self) {
  FileJournalSink::read_anchor(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with is_persistent_storage(self) {
  FileJournalSink::is_persistent_storage(self)
}
