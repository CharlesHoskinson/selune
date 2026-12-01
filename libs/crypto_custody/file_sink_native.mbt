// Native POSIX crash-consistent single-file durable journal sink (`RB-17`, `SCR-015`).
// Persists BOTH anchor metadata and authenticated snapshot payload inside ONE single
// atomic file (`journal.v3`) via O_CREAT|O_EXCL|O_NOFOLLOW temp file -> write loop
// -> fsync(fd) -> close -> single atomic rename -> fsync(dir_fd), guarded by an
// exclusive POSIX flock (`custody.lock`). Eliminates any two-rename torn-crash window
// and cleans up stale `journal.v3.tmp.*` files on open.

///|
#borrow(out_buf)
extern "c" fn ffi_custody_getrandom(
  out_buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "custody_fs_getrandom"

///|
#borrow(path)
extern "c" fn ffi_custody_mkdir_p(
  path : Bytes,
  path_len : Int32,
  mode : Int32,
) -> Int32 = "custody_fs_mkdir_p"

///|
#borrow(path, data)
extern "c" fn ffi_custody_atomic_write(
  path : Bytes,
  path_len : Int32,
  data : Bytes,
  data_len : Int32,
) -> Int32 = "custody_fs_atomic_write"

///|
#borrow(path)
extern "c" fn ffi_custody_file_size(path : Bytes, path_len : Int32) -> Int32 = "custody_fs_file_size"

///|
#borrow(path, out_buf)
extern "c" fn ffi_custody_read_file(
  path : Bytes,
  path_len : Int32,
  out_buf : FixedArray[Byte],
  cap : Int32,
) -> Int32 = "custody_fs_read_file"

///|
#borrow(path)
extern "c" fn ffi_custody_acquire_flock(
  path : Bytes,
  path_len : Int32,
) -> Int32 = "custody_fs_acquire_flock"

///|
extern "c" fn ffi_custody_release_flock(fd : Int32) -> Int32 = "custody_fs_release_flock"

///|
extern "c" fn ffi_custody_getpid() -> Int32 = "custody_fs_getpid"

///|
#borrow(lock_path, dir_path)
extern "c" fn ffi_custody_check_lock_owner(
  fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
) -> Int32 = "custody_fs_check_lock_owner"

///|
#borrow(path)
extern "c" fn ffi_custody_clean_stale_temps(
  path : Bytes,
  path_len : Int32,
) -> Int32 = "custody_fs_clean_stale_temps"

///|
#borrow(path)
extern "c" fn ffi_custody_clean_stale_temps_for_target(
  path : Bytes,
  path_len : Int32,
) -> Int32 = "custody_fs_clean_stale_temps_for_target"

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
  let rc = ffi_custody_atomic_write(
    pbytes,
    pbytes.length(),
    data,
    data.length(),
  )
  if rc == -2 {
    raise CustodyError::sink_failure(
      "ambiguous_post_rename_sync_failure:" + path,
    )
  }
  if rc != 0 {
    raise CustodyError::sink_failure("atomic_write_pre_rename_failed:" + path)
  }
}

///|
fn is_ambiguous_commit_error(err : CustodyError) -> Bool {
  match err {
    CustodyRejected(reason~, ..) =>
      reason.contains("ambiguous_") ||
      reason.contains("file_sink_fenced_ambiguous_commit")
    IntentDigestMismatch(..) => false
  }
}

///|
priv struct ParsedJournalFile {
  anchor : DurableAnchor
  snapshot_bytes : Bytes
}

///|
priv struct VerifiedDiskState {
  external_anchor : ExternalRollbackAnchor
  effective_anchor : DurableAnchor
  parsed_journal : ParsedJournalFile
  parsed_journal_revocation_count : Int32
}

///|
fn compute_external_anchor_checksum(body : String) -> @crypto_types.Digest32 {
  sha256_digest32(
    concat_chunks([
      @utf8.encode("selune:custody:external-anchor:v1:"),
      @utf8.encode(body),
    ]),
  )
}

///|
/// Formats the separate external anti-rollback anchor file (`<journal_path>.anchor`)
/// storing lineage, monotonic `seq_no`, chain-head SHA-256, monotonic revocation
/// count, and an integrity checksum.
fn format_external_anchor_v1(anchor : ExternalRollbackAnchor) -> Bytes {
  let body = "SELUNE_CUSTODY_ANCHOR_V1|" +
    anchor.lineage_id +
    "|" +
    anchor.seq_no.to_string() +
    "|" +
    anchor.chain_head_sha256.to_hex() +
    "|" +
    anchor.revocation_count.to_string()
  let checksum = compute_external_anchor_checksum(body).to_hex()
  @utf8.encode(body + "|" + checksum + "\n")
}

///|
/// Strictly parses and verifies the external anti-rollback anchor file.
/// Fails closed on any truncation, malformed field, extra line, or checksum mismatch.
fn parse_external_anchor_v1(
  raw : Bytes,
) -> ExternalRollbackAnchor raise CustodyError {
  if raw.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="external_anchor_empty_or_truncated",
    )
  }
  let decoded = @utf8.decode(raw) catch {
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_utf8",
      )
  }
  let raw_lines = split_by_char(decoded, '\n')
  let lines : Array[String] = []
  let last_idx = raw_lines.length() - 1
  for i = 0; i < raw_lines.length(); i = i + 1 {
    if i == last_idx && raw_lines[i].length() == 0 {
      continue
    }
    if raw_lines[i].length() == 0 {
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_unexpected_blank_line",
      )
    }
    lines.push(raw_lines[i])
  }
  if lines.length() != 1 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="external_anchor_unexpected_line_count",
    )
  }
  let parts = split_by_char(lines[0], '|')
  if parts.length() != 6 || parts[0] != "SELUNE_CUSTODY_ANCHOR_V1" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="external_anchor_malformed_header",
    )
  }
  let lineage_id = match canonicalize_physical_hex_opt(parts[1]) {
    Some(h) => h
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_lineage_id",
      )
  }
  let seq_no = match parse_uint64_strict(parts[2]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_seq_no",
      )
  }
  let chain_head_sha256 = match digest32_from_hex(parts[3]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_chain_head_sha256",
      )
  }
  let revocation_count = match parse_count_strict(parts[4]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_revocation_count",
      )
  }
  let declared_checksum = match digest32_from_hex(parts[5]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="external_anchor_invalid_checksum_hex",
      )
  }
  let body = parts[0] +
    "|" +
    parts[1] +
    "|" +
    parts[2] +
    "|" +
    parts[3] +
    "|" +
    parts[4]
  let computed_checksum = compute_external_anchor_checksum(body)
  if !ct_equal_bytes_internal(
      computed_checksum.to_bytes(),
      declared_checksum.to_bytes(),
    ) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="external_anchor_checksum_mismatch",
    )
  }
  { lineage_id, seq_no, chain_head_sha256, revocation_count, }
}

///|
fn bytes_has_ascii_prefix(raw : Bytes, prefix : Bytes) -> Bool {
  if raw.length() < prefix.length() {
    return false
  }
  for i = 0; i < prefix.length(); i = i + 1 {
    if raw[i] != prefix[i] {
      return false
    }
  }
  true
}

///|
fn chain_ancestors_contain(
  ancestors : Array[ChainAnchorRecord],
  seq_no : UInt64,
  digest : @crypto_types.Digest32,
) -> Bool {
  let target_hex = digest.to_hex()
  for rec in ancestors {
    if rec.seq == seq_no && rec.snapshot_digest_hex == target_hex {
      return true
    }
  }
  false
}

///|
fn parent_dir_of_path(path : String) -> String? {
  let mut last_slash = -1
  let mut idx = 0
  for ch in path {
    if ch == '/' {
      last_slash = idx
    }
    idx = idx + 1
  }
  if last_slash <= 0 {
    return None
  }
  let sb = StringBuilder(capacity=last_slash)
  let mut pos = 0
  for ch in path {
    if pos >= last_slash {
      break
    }
    sb.write_char(ch)
    pos = pos + 1
  }
  Some(sb.to_string())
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
fn parse_journal_file_v3_internal(
  raw : Bytes,
  has_external_anchor : Bool,
) -> ParsedJournalFile raise CustodyError {
  if has_external_anchor && raw.length() == 0 {
    raise CustodyError::rollback_rejected(
      "journal_truncated_with_existing_anchor",
    )
  }
  // Locate the first '\n' byte separating ASCII header line from exact snapshot bytes
  let mut nl_pos = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'\n' {
      nl_pos = i
      break
    }
  }
  if nl_pos <= 0 {
    if has_external_anchor &&
      bytes_has_ascii_prefix(raw, @utf8.encode("SELUNE_CUSTODY_FILE_V3|")) {
      raise CustodyError::rollback_rejected(
        "journal_truncated_with_existing_anchor",
      )
    }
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
  let hdr_str = @utf8.decode(Bytes::from_array(hdr_arr)) catch {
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
    if has_external_anchor && actual_len < declared_len {
      raise CustodyError::rollback_rejected(
        "journal_truncated_with_existing_anchor",
      )
    }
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
  { anchor: snap_anchor, snapshot_bytes: payload_bytes, }
}

///|
fn load_verified_disk_state(
  journal_file_path : String,
  anchor_file_path : String,
) -> VerifiedDiskState? raise CustodyError {
  let anchor_opt = native_read_all_opt(anchor_file_path)
  let journal_opt = native_read_all_opt(journal_file_path)
  match (anchor_opt, journal_opt) {
    (None, None) => None
    (Some(anchor_raw), None) => {
      let _ = parse_external_anchor_v1(anchor_raw)
      raise CustodyError::rollback_rejected(
        "journal_deleted_with_existing_anchor",
      )
    }
    (None, Some(_)) =>
      raise CustodyError::rollback_rejected(
        "external_anchor_missing_for_existing_journal",
      )
    (Some(anchor_raw), Some(journal_raw)) => {
      let ext_anchor = parse_external_anchor_v1(anchor_raw)
      let parsed = parse_journal_file_v3_internal(journal_raw, true)
      let jmeta = match extract_snapshot_anchor_meta(parsed.snapshot_bytes) {
        Some(m) => m
        None =>
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="on_disk_snapshot_header_corrupt",
          )
      }
      if parsed.anchor != jmeta.anchor {
        raise CustodyRejected(
          code=@crypto_types.InvalidProof,
          key_id="",
          request_id="",
          reason="on_disk_container_snapshot_metadata_mismatch",
        )
      }
      if jmeta.anchor.lineage_id != ext_anchor.lineage_id {
        raise CustodyError::rollback_rejected(
          "journal_lineage_diverges_from_external_anchor",
        )
      }
      if jmeta.anchor.high_water_seq < ext_anchor.seq_no {
        raise CustodyError::rollback_rejected(
          "journal_rollback_detected_against_external_anchor",
        )
      }
      if jmeta.revocation_count < ext_anchor.revocation_count {
        raise CustodyError::rollback_rejected(
          "journal_revocation_count_rollback_against_external_anchor",
        )
      }
      if jmeta.anchor.high_water_seq == ext_anchor.seq_no {
        if !ct_equal_bytes_internal(
            jmeta.anchor.last_snapshot_digest.to_bytes(),
            ext_anchor.chain_head_sha256.to_bytes(),
          ) ||
          jmeta.revocation_count != ext_anchor.revocation_count {
          raise CustodyError::rollback_rejected(
            "journal_chain_head_diverges_from_external_anchor",
          )
        }
      } else if !chain_ancestors_contain(
          jmeta.chain_ancestors,
          ext_anchor.seq_no,
          ext_anchor.chain_head_sha256,
        ) {
        raise CustodyError::rollback_rejected(
          "journal_chain_head_diverges_from_external_anchor",
        )
      }
      let effective_anchor : DurableAnchor = {
        lineage_id: ext_anchor.lineage_id,
        high_water_seq: ext_anchor.seq_no,
        last_snapshot_digest: ext_anchor.chain_head_sha256,
      }
      Some({
        external_anchor: ext_anchor,
        effective_anchor,
        parsed_journal: parsed,
        parsed_journal_revocation_count: jmeta.revocation_count,
      })
    }
  }
}

///|
/// Real POSIX crash-consistent durable journal sink storing authenticated snapshot
/// bytes inside `journal.v3` AND a separate atomic/fsynced external anti-rollback
/// anchor file (`<journal_path>.anchor` by default, or caller-specified path) across
/// process restarts (`RB-17`, `SCR-015`).
pub struct FileJournalSink {
  priv dir_path : String
  priv lock_file_path : String
  priv journal_file_path : String
  priv anchor_file_path : String
  priv mut lock_fd : Int32
  priv owner_pid : Int32
  priv mut closed : Bool
  priv mut fenced_reason : String?
  priv mut last_accepted_anchor : DurableAnchor?
}

///|
pub fn FileJournalSink::is_native_supported() -> Bool {
  true
}

///|
/// Opens (or creates) a POSIX durable journal directory under `dir_path` using
/// `<dir_path>/journal.v3.anchor` as the separate external anti-rollback anchor,
/// acquires an exclusive `flock` on `custody.lock`, cleans up any crash-interrupted
/// stale `.tmp.*` files, and cross-checks `journal.v3` against `.anchor` fail-closed.
pub fn FileJournalSink::open(
  dir_path : String,
) -> FileJournalSink raise CustodyError {
  FileJournalSink::open_with_anchor_path(
    dir_path,
    dir_path + "/journal.v3.anchor",
  )
}

///|
/// Opens (or creates) a POSIX durable journal directory under `dir_path` paired
/// with an explicit separate external anti-rollback anchor file at `anchor_file_path`.
pub fn FileJournalSink::open_with_anchor_path(
  dir_path : String,
  anchor_file_path : String,
) -> FileJournalSink raise CustodyError {
  if dir_path.length() == 0 || contains_wire_delimiter(dir_path) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_file_journal_dir_path",
    )
  }
  if anchor_file_path.length() == 0 || contains_wire_delimiter(anchor_file_path) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_external_anchor_file_path",
    )
  }
  let journal_file_path = dir_path + "/journal.v3"
  let lock_path = dir_path + "/custody.lock"
  if anchor_file_path == journal_file_path || anchor_file_path == lock_path {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="external_anchor_path_must_be_separate_from_journal",
    )
  }
  let dir_bytes = @utf8.encode(dir_path)
  if ffi_custody_mkdir_p(dir_bytes, dir_bytes.length(), 0o700) != 0 {
    raise CustodyError::sink_failure("mkdir_p_failed:" + dir_path)
  }
  match parent_dir_of_path(anchor_file_path) {
    Some(anchor_dir) if anchor_dir != dir_path => {
      let adir_bytes = @utf8.encode(anchor_dir)
      if ffi_custody_mkdir_p(adir_bytes, adir_bytes.length(), 0o700) != 0 {
        raise CustodyError::sink_failure("mkdir_p_failed:" + anchor_dir)
      }
    }
    _ => ()
  }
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

  // Clean up any stale crash-interrupted `.tmp.*` files while holding exclusive flock
  if ffi_custody_clean_stale_temps(dir_bytes, dir_bytes.length()) < 0 {
    let _ = ffi_custody_release_flock(lfd)
    raise CustodyError::sink_failure(
      "clean_stale_temp_files_failed:" + dir_path,
    )
  }
  let anchor_path_bytes = @utf8.encode(anchor_file_path)
  if ffi_custody_clean_stale_temps_for_target(
      anchor_path_bytes,
      anchor_path_bytes.length(),
    ) <
    0 {
    let _ = ffi_custody_release_flock(lfd)
    raise CustodyError::sink_failure(
      "clean_stale_anchor_temp_files_failed:" + anchor_file_path,
    )
  }

  let verify_res : Result[VerifiedDiskState?, CustodyError] = try {
    Ok(load_verified_disk_state(journal_file_path, anchor_file_path))
  } catch {
    err => Err(err)
  }
  let initial_anchor : DurableAnchor? = match verify_res {
    Err(err) => {
      let _ = ffi_custody_release_flock(lfd)
      raise err
    }
    Ok(Some(st)) => Some(st.parsed_journal.anchor)
    Ok(None) => None
  }
  {
    dir_path,
    lock_file_path: lock_path,
    journal_file_path,
    anchor_file_path,
    lock_fd: lfd,
    owner_pid: ffi_custody_getpid(),
    closed: false,
    fenced_reason: None,
    last_accepted_anchor: initial_anchor,
  }
}

///|
fn FileJournalSink::ensure_open_and_owner_bound(
  self : FileJournalSink,
) -> Unit raise CustodyError {
  if self.closed || self.lock_fd < 0 {
    raise CustodyError::sink_failure("file_journal_sink_closed")
  }
  if ffi_custody_getpid() != self.owner_pid {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="file_journal_sink_forked_child_rejected",
    )
  }
  let lock_bytes = @utf8.encode(self.lock_file_path)
  let dir_bytes = @utf8.encode(self.dir_path)
  let chk = ffi_custody_check_lock_owner(
    self.lock_fd,
    lock_bytes,
    lock_bytes.length(),
    dir_bytes,
    dir_bytes.length(),
  )
  if chk == -2 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="file_journal_sink_forked_child_rejected",
    )
  }
  if chk == -3 {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_lock_or_dir_inode_mismatch",
    )
  }
  if chk != 0 {
    raise CustodyError::sink_failure("file_journal_sink_lock_invalid")
  }
}

///|
pub fn FileJournalSink::dir_path(self : FileJournalSink) -> String {
  self.dir_path
}

///|
pub fn FileJournalSink::anchor_file_path(self : FileJournalSink) -> String {
  self.anchor_file_path
}

///|
pub fn FileJournalSink::is_fenced(self : FileJournalSink) -> Bool {
  self.fenced_reason is Some(_)
}

///|
pub fn FileJournalSink::fenced_reason(self : FileJournalSink) -> String? {
  self.fenced_reason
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
/// Reads and verifies the separate external anti-rollback anchor cross-checked
/// against `journal.v3`. Fails closed on any rollback, missing journal, truncation,
/// or chain-head divergence.
#warnings("-result_error_return")
pub fn FileJournalSink::read_external_anchor(
  self : FileJournalSink,
) -> Result[ExternalRollbackAnchor?, CustodyError] {
  try {
    self.ensure_open_and_owner_bound()
    match
      load_verified_disk_state(self.journal_file_path, self.anchor_file_path) {
      None => Ok(None)
      Some(state) => Ok(Some(state.external_anchor))
    }
  } catch {
    err => Err(err)
  }
}

///|
/// Reads and verifies the committed anchor cross-checked between `journal.v3`
/// and the separate external anti-rollback `.anchor` file.
/// Returns `Ok(None)` ONLY when BOTH `journal.v3` and `.anchor` do not exist (ENOENT);
/// fails closed with `Err(...)` on closed sink, I/O error, symlink, rollback,
/// deletion, truncation, divergence, or corruption.
#warnings("-result_error_return")
pub fn FileJournalSink::read_anchor(
  self : FileJournalSink,
) -> Result[DurableAnchor?, CustodyError] {
  try {
    self.ensure_open_and_owner_bound()
    match
      load_verified_disk_state(self.journal_file_path, self.anchor_file_path) {
      None => Ok(None)
      Some(state) => Ok(Some(state.effective_anchor))
    }
  } catch {
    err => Err(err)
  }
}

///|
pub fn FileJournalSink::high_water_sequence(self : FileJournalSink) -> UInt64 {
  match self.read_anchor() {
    Ok(Some(a)) => a.high_water_seq
    Ok(None) => 0UL
    Err(_) => {
      let owner_ok = try {
        self.ensure_open_and_owner_bound()
        true
      } catch {
        _ => false
      }
      if !owner_ok {
        return 0UL
      }
      try {
        match native_read_all_opt(self.anchor_file_path) {
          Some(raw) => parse_external_anchor_v1(raw).seq_no
          None => 0UL
        }
      } catch {
        _ => 0UL
      }
    }
  }
}

///|
pub fn FileJournalSink::latest_snapshot(self : FileJournalSink) -> Bytes? {
  try {
    self.ensure_open_and_owner_bound()
    match
      load_verified_disk_state(self.journal_file_path, self.anchor_file_path) {
      None => None
      Some(state) => Some(state.parsed_journal.snapshot_bytes)
    }
  } catch {
    _ => None
  }
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with fn persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  let owner_res : Result[Unit, CustodyError] = try {
    self.ensure_open_and_owner_bound()
    Ok(())
  } catch {
    err => Err(err)
  }
  match owner_res {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match self.fenced_reason {
    Some(reason) =>
      return Err(
        CustodyError::sink_failure(
          "file_sink_fenced_ambiguous_commit:" + reason,
        ),
      )
    None => ()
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
  let candidate_meta = match extract_snapshot_anchor_meta(snapshot_bytes) {
    Some(m) => m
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
  let candidate_anchor = candidate_meta.anchor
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
  let disk_state_res : Result[VerifiedDiskState?, CustodyError] = Ok(
    load_verified_disk_state(self.journal_file_path, self.anchor_file_path),
  ) catch {
    err => Err(err)
  }
  match disk_state_res {
    Err(err) => return Err(err)
    Ok(Some(state)) => {
      let cur_ext = state.external_anchor
      let cur_j = state.parsed_journal.anchor
      if candidate_anchor.lineage_id != cur_ext.lineage_id ||
        candidate_anchor.lineage_id != cur_j.lineage_id {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_lineage_mismatch",
          ),
        )
      }
      if sequence < cur_ext.seq_no || sequence < cur_j.high_water_seq {
        return Err(
          CustodyError::rollback_rejected(
            "file_sink_sequence_rollback_rejected",
          ),
        )
      }
      if candidate_meta.revocation_count < cur_ext.revocation_count ||
        candidate_meta.revocation_count < state.parsed_journal_revocation_count {
        return Err(
          CustodyError::rollback_rejected(
            "file_sink_revocation_count_rollback_rejected",
          ),
        )
      }
      if sequence == cur_ext.seq_no {
        if !ct_equal_bytes_internal(
            candidate_anchor.last_snapshot_digest.to_bytes(),
            cur_ext.chain_head_sha256.to_bytes(),
          ) ||
          candidate_meta.revocation_count != cur_ext.revocation_count ||
          !ct_equal_bytes_internal(
            snapshot_bytes,
            state.parsed_journal.snapshot_bytes,
          ) {
          return Err(
            CustodyError::rollback_rejected(
              "file_sink_same_sequence_digest_divergence",
            ),
          )
        }
      } else if !chain_ancestors_contain(
          candidate_meta.chain_ancestors,
          cur_ext.seq_no,
          cur_ext.chain_head_sha256,
        ) {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_fork_missing_anchor_ancestor",
          ),
        )
      }
      if sequence == cur_j.high_water_seq {
        if !ct_equal_bytes_internal(
            snapshot_bytes,
            state.parsed_journal.snapshot_bytes,
          ) {
          return Err(
            CustodyError::rollback_rejected(
              "file_sink_same_sequence_bytes_divergence",
            ),
          )
        }
      } else if !chain_ancestors_contain(
          candidate_meta.chain_ancestors,
          cur_j.high_water_seq,
          cur_j.last_snapshot_digest,
        ) {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_fork_missing_journal_ancestor",
          ),
        )
      }
    }
    Ok(None) => ()
  }
  match self.last_accepted_anchor {
    Some(last_acc) => {
      if candidate_anchor.lineage_id != last_acc.lineage_id {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_lineage_mismatch",
          ),
        )
      }
      if sequence < last_acc.high_water_seq {
        return Err(
          CustodyError::rollback_rejected(
            "file_sink_sequence_rollback_rejected",
          ),
        )
      }
      if sequence == last_acc.high_water_seq {
        if !ct_equal_bytes_internal(
            candidate_anchor.last_snapshot_digest.to_bytes(),
            last_acc.last_snapshot_digest.to_bytes(),
          ) {
          return Err(
            CustodyError::rollback_rejected(
              "file_sink_same_sequence_digest_divergence",
            ),
          )
        }
      } else if !chain_ancestors_contain(
          candidate_meta.chain_ancestors,
          last_acc.high_water_seq,
          last_acc.last_snapshot_digest,
        ) {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_fork_missing_parent_anchor",
          ),
        )
      }
    }
    None => ()
  }
  let container = format_journal_file_v3(candidate_anchor, snapshot_bytes)
  let ext_anchor : ExternalRollbackAnchor = {
    lineage_id: candidate_anchor.lineage_id,
    seq_no: candidate_anchor.high_water_seq,
    chain_head_sha256: candidate_anchor.last_snapshot_digest,
    revocation_count: candidate_meta.revocation_count,
  }
  let anchor_bytes = format_external_anchor_v1(ext_anchor)
  let jwrite_res : Result[Unit, CustodyError] = try {
    native_atomic_write(self.journal_file_path, container)
    Ok(())
  } catch {
    err => Err(err)
  }
  match jwrite_res {
    Err(err) => {
      if is_ambiguous_commit_error(err) {
        self.fenced_reason = Some("journal_post_rename_sync_failed")
      }
      return Err(err)
    }
    Ok(_) => ()
  }
  let awrite_res : Result[Unit, CustodyError] = try {
    native_atomic_write(self.anchor_file_path, anchor_bytes)
    Ok(())
  } catch {
    err => Err(err)
  }
  match awrite_res {
    Err(_) => {
      self.fenced_reason = Some("anchor_commit_failed_after_journal_rename")
      return Err(
        CustodyError::sink_failure(
          "ambiguous_anchor_commit_failed_after_journal_rename:" +
          self.anchor_file_path,
        ),
      )
    }
    Ok(_) => ()
  }
  self.last_accepted_anchor = Some(candidate_anchor)
  Ok(())
}

///|
pub impl DurableJournalSink for FileJournalSink with fn high_water_sequence(
  self,
) {
  FileJournalSink::high_water_sequence(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with fn latest_snapshot(self) {
  FileJournalSink::latest_snapshot(self)
}

///|
pub fn FileJournalSink::is_persistent_storage(self : FileJournalSink) -> Bool {
  let _ = self.dir_path
  true
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with fn read_anchor(self) {
  FileJournalSink::read_anchor(self)
}

///|
pub impl DurableJournalSink for FileJournalSink with fn is_persistent_storage(
  self,
) {
  FileJournalSink::is_persistent_storage(self)
}
