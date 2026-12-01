// Native POSIX fsynced durable journal sink (`RB-17`, `SCR-015`, `SCR-022`, `SCR-035`).
// Persists both the keyed hash-chained snapshot (`journal.snap`) and rollback anchor
// (`anchor.v1`) via O_CREAT|O_EXCL|O_NOFOLLOW temp file -> write -> fsync -> close
// -> rename -> parent-dir fsync, guarded by an exclusive POSIX flock (`custody.lock`).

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
fn platform_entropy_32(counter : UInt64) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let n = ffi_custody_getrandom(buf, 32)
  if n == 32 {
    return Bytes::from_array(buf)
  }
  // Fallback mixes monotonic counter if OS entropy call returns error
  let fallback = concat_chunks([
    @utf8.encode("selune:custody:entropy-fallback:v1:"),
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
fn format_anchor_file(anchor : DurableAnchor) -> Bytes {
  let s = "SELUNE_CUSTODY_ANCHOR_V1|" +
    anchor.lineage_id +
    "|" +
    anchor.high_water_seq.to_string() +
    "|" +
    anchor.last_snapshot_digest.to_hex() +
    "\n"
  @utf8.encode(s)
}

///|
fn parse_anchor_file(raw : Bytes) -> DurableAnchor raise CustodyError {
  let decoded = try {
    @utf8.decode(raw)
  } catch {
    _ => raise CustodyError::sink_failure("anchor_file_invalid_utf8")
  }
  let lines = split_by_char(decoded, '\n')
  if lines.is_empty() || lines[0].length() == 0 {
    raise CustodyError::sink_failure("anchor_file_empty")
  }
  let parts = split_by_char(lines[0], '|')
  if parts.length() != 4 || parts[0] != "SELUNE_CUSTODY_ANCHOR_V1" {
    raise CustodyError::sink_failure("anchor_file_malformed_header")
  }
  if digest32_from_hex(parts[1]) is None {
    raise CustodyError::sink_failure("anchor_file_invalid_lineage_id")
  }
  let seq = match parse_uint64_strict(parts[2]) {
    Some(v) => v
    None => raise CustodyError::sink_failure("anchor_file_invalid_seq")
  }
  let digest = match digest32_from_hex(parts[3]) {
    Some(d) => d
    None => raise CustodyError::sink_failure("anchor_file_invalid_digest")
  }
  { lineage_id: parts[1], high_water_seq: seq, last_snapshot_digest: digest }
}

///|
/// Real POSIX fsynced durable journal sink storing authenticated snapshots and
/// rollback anchors on disk across process restarts (`RB-17`, `SCR-015`).
pub struct FileJournalSink {
  priv dir_path : String
  priv snapshot_path : String
  priv anchor_path : String
  priv mut lock_fd : Int
  priv mut closed : Bool
}

///|
pub fn FileJournalSink::is_native_supported() -> Bool {
  true
}

///|
/// Opens (or creates) a POSIX durable journal directory under `dir_path`,
/// acquires an exclusive `flock` on `custody.lock`, and verifies on-disk
/// consistency between `anchor.v1` and `journal.snap`.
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
  let snapshot_path = dir_path + "/journal.snap"
  let anchor_path = dir_path + "/anchor.v1"

  // Verify on-disk anchor <-> snapshot consistency fail-closed on open
  let verify_res : Result[Unit, CustodyError] = try {
    let anc_raw = native_read_all_opt(anchor_path)
    let snap_raw = native_read_all_opt(snapshot_path)
    match (anc_raw, snap_raw) {
      (None, None) => Ok(())
      (Some(a_bytes), Some(s_bytes)) => {
        let anchor = parse_anchor_file(a_bytes)
        let actual_digest = sha256_digest32(s_bytes)
        if actual_digest != anchor.last_snapshot_digest {
          Err(
            CustodyRejected(
              code=@crypto_types.InvalidProof,
              key_id="",
              request_id="",
              reason="on_disk_snapshot_digest_mismatch_with_anchor",
            ),
          )
        } else {
          Ok(())
        }
      }
      (Some(_), None) =>
        Err(
          CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="on_disk_anchor_without_snapshot",
          ),
        )
      (None, Some(_)) =>
        Err(
          CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="on_disk_snapshot_without_anchor",
          ),
        )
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
  { dir_path, snapshot_path, anchor_path, lock_fd: lfd, closed: false }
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
pub fn FileJournalSink::read_anchor(self : FileJournalSink) -> DurableAnchor? {
  if self.closed {
    return None
  }
  try {
    match (native_read_all_opt(self.anchor_path), native_read_all_opt(self.snapshot_path)) {
      (Some(a_bytes), Some(s_bytes)) => {
        let anchor = parse_anchor_file(a_bytes)
        if sha256_digest32(s_bytes) == anchor.last_snapshot_digest {
          Some(anchor)
        } else {
          None
        }
      }
      _ => None
    }
  } catch {
    _ => None
  }
}

///|
pub fn FileJournalSink::high_water_sequence(self : FileJournalSink) -> UInt64 {
  match self.read_anchor() {
    Some(a) => a.high_water_seq
    None => 0UL
  }
}

///|
pub fn FileJournalSink::latest_snapshot(self : FileJournalSink) -> Bytes? {
  if self.closed {
    return None
  }
  try {
    native_read_all_opt(self.snapshot_path)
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
    Some(cur) => {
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
    None => ()
  }
  let write_res : Result[Unit, CustodyError] = try {
    native_atomic_write(self.snapshot_path, snapshot_bytes)
    native_atomic_write(self.anchor_path, format_anchor_file(candidate_anchor))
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
pub impl DurableJournalSink for FileJournalSink with read_anchor(self) {
  FileJournalSink::read_anchor(self)
}
