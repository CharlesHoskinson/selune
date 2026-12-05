// Native POSIX crash-consistent single-file durable journal sink (`RB-17`, `SCR-015`).
// Persists BOTH anchor metadata and authenticated snapshot payload inside ONE single
// atomic file (`journal.v3`) via O_CREAT|O_EXCL|O_NOFOLLOW temp file -> write loop
// -> fsync(fd) -> close -> single atomic rename -> fsync(dir_fd), guarded by an
// exclusive POSIX flock (`custody.lock`). Eliminates any two-rename torn-crash window
// and cleans up stale `journal.v3.tmp.*` files on open.

///|
const CUSTODY_FS_OK : Int32 = 0

///|
const CUSTODY_FS_ERR_IO : Int32 = -1

///|
const CUSTODY_FS_ERR_AMBIGUOUS : Int32 = -2

///|
const CUSTODY_FS_ERR_NOT_FOUND : Int32 = -3

///|
const CUSTODY_FS_ERR_IDENTITY : Int32 = -4

///|
const CUSTODY_FS_ERR_FORK : Int32 = -5

///|
const CUSTODY_FS_ERR_TOO_LARGE : Int32 = -6

///|
const CUSTODY_FS_ERR_LOCKED : Int32 = -7

///|
const CUSTODY_FS_ERR_WAL_SIZE : Int32 = -8

///|
const CUSTODY_FS_MAX_FILE_BYTES : Int32 = 16777216

///|
const CUSTODY_FS_INITIAL_READ_CAP : Int32 = 65536

///|
#warnings("-unused_value")
extern "c" fn ffi_custody_rc_code(idx : Int32) -> Int32 = "custody_fs_rc_code"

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
#borrow(lock_path, dir_path, journal_path, anchor_path, wal_path, out_stats)
extern "c" fn ffi_custody_stat_bundle(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  journal_path : Bytes,
  journal_path_len : Int32,
  anchor_path : Bytes,
  anchor_path_len : Int32,
  wal_path : Bytes,
  wal_path_len : Int32,
  wal_fd : Int32,
  out_stats : FixedArray[Int64],
) -> Int32 = "custody_fs_stat_bundle"

///|
#borrow(lock_path, dir_path, journal_path, anchor_path, wal_path, expected_stats)
extern "c" fn ffi_custody_verify_cache_stat(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  journal_path : Bytes,
  journal_path_len : Int32,
  anchor_path : Bytes,
  anchor_path_len : Int32,
  wal_path : Bytes,
  wal_path_len : Int32,
  wal_fd : Int32,
  expected_stats : FixedArray[Int64],
) -> Int32 = "custody_fs_verify_cache_stat"

///|
extern "c" fn ffi_custody_wal_close(wal_fd : Int32) -> Int32 = "custody_fs_wal_close"

///|
#borrow(anchor_dir)
extern "c" fn ffi_custody_pin_anchor_dir(
  lock_fd : Int32,
  anchor_dir : Bytes,
  anchor_dir_len : Int32,
  same_dir : Int32,
) -> Int32 = "custody_fs_pin_anchor_dir"

///|
#borrow(lock_path, dir_path, rel_name, full_path, anchor_dir, data)
extern "c" fn ffi_custody_atomic_write_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  rel_name : Bytes,
  rel_name_len : Int32,
  full_path : Bytes,
  full_path_len : Int32,
  is_anchor_target : Int32,
  anchor_dir : Bytes,
  anchor_dir_len : Int32,
  data : Bytes,
  data_len : Int32,
) -> Int32 = "custody_fs_atomic_write_at"

///|
#borrow(lock_path, dir_path, wal_full_path, out_wal_stat)
extern "c" fn ffi_custody_wal_open_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  wal_full_path : Bytes,
  wal_full_path_len : Int32,
  out_wal_stat : FixedArray[Int64],
) -> Int32 = "custody_fs_wal_open_at"

///|
#borrow(lock_path, dir_path, wal_full_path, data, out_wal_stat)
extern "c" fn ffi_custody_wal_append_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  wal_fd : Int32,
  wal_full_path : Bytes,
  wal_full_path_len : Int32,
  data : Bytes,
  data_len : Int32,
  expected_wal_size : Int64,
  out_wal_stat : FixedArray[Int64],
) -> Int32 = "custody_fs_wal_append_at"

///|
#borrow(lock_path, dir_path)
extern "c" fn ffi_custody_wal_unlink_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
) -> Int32 = "custody_fs_wal_unlink_at"

///|
#borrow(lock_path, dir_path, rel_name, anchor_dir, out_buf, out_actual_size)
extern "c" fn ffi_custody_read_file_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  rel_name : Bytes,
  rel_name_len : Int32,
  is_anchor_target : Int32,
  anchor_dir : Bytes,
  anchor_dir_len : Int32,
  out_buf : FixedArray[Byte],
  cap : Int32,
  out_actual_size : FixedArray[Int32],
) -> Int32 = "custody_fs_read_file_at"

///|
#borrow(lock_path, dir_path, anchor_dir, anchor_rel)
extern "c" fn ffi_custody_clean_stale_temps_at(
  lock_fd : Int32,
  lock_path : Bytes,
  lock_path_len : Int32,
  dir_path : Bytes,
  dir_path_len : Int32,
  is_anchor_target : Int32,
  anchor_dir : Bytes,
  anchor_dir_len : Int32,
  anchor_rel : Bytes,
  anchor_rel_len : Int32,
) -> Int32 = "custody_fs_clean_stale_temps_at"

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
fn native_read_all_opt_at(
  lock_fd : Int32,
  lock_path_bytes : Bytes,
  dir_path_bytes : Bytes,
  rel_name_bytes : Bytes,
  is_anchor_target : Bool,
  anchor_dir_bytes : Bytes,
  display_path : String,
) -> Bytes? raise CustodyError {
  let is_anc = if is_anchor_target { 1 } else { 0 }
  let actual_sz_out : FixedArray[Int32] = FixedArray::make(1, -1)
  let init_buf : FixedArray[Byte] = FixedArray::make(
    CUSTODY_FS_INITIAL_READ_CAP,
    b'\x00',
  )
  let n = ffi_custody_read_file_at(
    lock_fd,
    lock_path_bytes,
    lock_path_bytes.length(),
    dir_path_bytes,
    dir_path_bytes.length(),
    rel_name_bytes,
    rel_name_bytes.length(),
    is_anc,
    anchor_dir_bytes,
    anchor_dir_bytes.length(),
    init_buf,
    CUSTODY_FS_INITIAL_READ_CAP,
    actual_sz_out,
  )
  if n == CUSTODY_FS_ERR_NOT_FOUND {
    return None
  }
  if n == CUSTODY_FS_ERR_FORK {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="file_journal_sink_forked_child_rejected",
    )
  }
  if n == CUSTODY_FS_ERR_IDENTITY {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_dir_identity_changed",
    )
  }
  if n == CUSTODY_FS_ERR_LOCKED {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_locked:" + display_path,
    )
  }
  if n == CUSTODY_FS_ERR_AMBIGUOUS {
    raise CustodyError::sink_failure(
      "ambiguous_file_read_failed:" + display_path,
    )
  }
  if n == CUSTODY_FS_ERR_WAL_SIZE {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_wal_size_mismatch:" + display_path,
    )
  }
  if n == CUSTODY_FS_ERR_TOO_LARGE {
    let needed = actual_sz_out[0]
    if needed <= CUSTODY_FS_INITIAL_READ_CAP ||
      needed > CUSTODY_FS_MAX_FILE_BYTES {
      raise CustodyError::sink_failure(
        "file_exceeds_journal_max_bytes:" + display_path,
      )
    }
    let big_buf : FixedArray[Byte] = FixedArray::make(needed, b'\x00')
    let n2 = ffi_custody_read_file_at(
      lock_fd,
      lock_path_bytes,
      lock_path_bytes.length(),
      dir_path_bytes,
      dir_path_bytes.length(),
      rel_name_bytes,
      rel_name_bytes.length(),
      is_anc,
      anchor_dir_bytes,
      anchor_dir_bytes.length(),
      big_buf,
      needed,
      actual_sz_out,
    )
    if n2 == CUSTODY_FS_ERR_NOT_FOUND {
      return None
    }
    if n2 == CUSTODY_FS_ERR_FORK {
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      )
    }
    if n2 == CUSTODY_FS_ERR_IDENTITY {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_dir_identity_changed",
      )
    }
    if n2 == CUSTODY_FS_ERR_LOCKED {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_locked:" + display_path,
      )
    }
    if n2 == CUSTODY_FS_ERR_AMBIGUOUS {
      raise CustodyError::sink_failure(
        "ambiguous_file_read_failed:" + display_path,
      )
    }
    if n2 == CUSTODY_FS_ERR_TOO_LARGE {
      raise CustodyError::sink_failure(
        "file_exceeds_journal_max_bytes:" + display_path,
      )
    }
    if n2 == CUSTODY_FS_ERR_WAL_SIZE {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_wal_size_mismatch:" + display_path,
      )
    }
    if n2 < 0 || n2 > needed {
      raise CustodyError::sink_failure(
        "file_read_short_or_failed:" + display_path,
      )
    }
    if n2 == needed {
      return Some(Bytes::from_array(big_buf))
    }
    let exact : FixedArray[Byte] = FixedArray::make(n2, b'\x00')
    for i = 0; i < n2; i = i + 1 {
      exact[i] = big_buf[i]
    }
    return Some(Bytes::from_array(exact))
  }
  if n < 0 {
    raise CustodyError::sink_failure(
      "file_read_short_or_failed:" + display_path,
    )
  }
  if n == 0 {
    return Some(b"")
  }
  let exact : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = init_buf[i]
  }
  Some(Bytes::from_array(exact))
}

///|
fn native_atomic_write_at(
  lock_fd : Int32,
  lock_path_bytes : Bytes,
  dir_path_bytes : Bytes,
  rel_name_bytes : Bytes,
  full_path_bytes : Bytes,
  is_anchor_target : Bool,
  anchor_dir_bytes : Bytes,
  display_path : String,
  data : Bytes,
) -> Unit raise CustodyError {
  let is_anc = if is_anchor_target { 1 } else { 0 }
  let rc = ffi_custody_atomic_write_at(
    lock_fd,
    lock_path_bytes,
    lock_path_bytes.length(),
    dir_path_bytes,
    dir_path_bytes.length(),
    rel_name_bytes,
    rel_name_bytes.length(),
    full_path_bytes,
    full_path_bytes.length(),
    is_anc,
    anchor_dir_bytes,
    anchor_dir_bytes.length(),
    data,
    data.length(),
  )
  if rc == CUSTODY_FS_ERR_FORK {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="file_journal_sink_forked_child_rejected",
    )
  }
  if rc == CUSTODY_FS_ERR_IDENTITY {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_dir_identity_changed",
    )
  }
  if rc == CUSTODY_FS_ERR_AMBIGUOUS {
    raise CustodyError::sink_failure(
      "ambiguous_post_rename_sync_failure:" + display_path,
    )
  }
  if rc != CUSTODY_FS_OK {
    raise CustodyError::sink_failure(
      "atomic_write_pre_rename_failed:" + display_path,
    )
  }
}

///|
fn basename_of_path(path : String) -> String {
  let mut last_slash = -1
  let mut idx = 0
  for ch in path {
    if ch == '/' {
      last_slash = idx
    }
    idx = idx + 1
  }
  if last_slash < 0 {
    return path
  }
  let sb = StringBuilder(capacity=path.length() - last_slash)
  let mut pos = 0
  for ch in path {
    if pos > last_slash {
      sb.write_char(ch)
    }
    pos = pos + 1
  }
  sb.to_string()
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
  meta : SnapshotAnchorMeta
  base_sha : Sha256StreamState
  snapshot_bytes : Bytes
}

///|
priv struct VerifiedDiskState {
  external_anchor : ExternalRollbackAnchor
  effective_anchor : DurableAnchor
  tip_anchor : DurableAnchor
  tip_revocation_count : Int32
  base_snapshot_bytes : Bytes
  tip_sha_state : Sha256StreamState
  wal_record_count : Int32
  wal_byte_len : Int64
  has_superseded_wal : Bool
}

///|
priv struct SinkDiskCache {
  mut valid : Bool
  stats : FixedArray[Int64]
  mut state : VerifiedDiskState?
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
  // Compute single-pass SHA-256 and parse V3 snapshot header metadata once
  let (jmeta, base_sha) = match extract_v3_base_meta_with_sha(payload_bytes) {
    Some(pair) => pair
    None => {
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
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="on_disk_snapshot_header_corrupt",
      )
    }
  }
  let actual_digest = jmeta.anchor.last_snapshot_digest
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
  if jmeta.anchor.lineage_id != lineage_id ||
    jmeta.anchor.high_water_seq != seq {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="on_disk_container_snapshot_metadata_mismatch",
    )
  }
  {
    meta: jmeta,
    base_sha,
    snapshot_bytes: payload_bytes,
  }
}

///|
fn find_ancestor_by_digest(
  ancestors : Array[ChainAnchorRecord],
  digest : @crypto_types.Digest32,
) -> ChainAnchorRecord? {
  let target_hex = digest.to_hex()
  for rec in ancestors {
    if rec.snapshot_digest_hex == target_hex {
      return Some(rec)
    }
  }
  None
}

///|
/// Validates a superseded `wal.v3` left on disk after compaction/checkpoint against the
/// replacement `journal.v3`'s authenticated `WALSUPER` binding (`V032-H-027`).
/// Accepts valid histories of any length (including 31, 32, >31, and multi-compaction
/// windows) ONLY when the full superseded WAL matches the replacement's HMAC-authenticated
/// `WALSUPER` digest, record count, byte length, lineage, start/end chain anchors, and
/// per-record integrity checks; rejects any forged, tampered, or unlinked superseded WAL.
fn verify_superseded_wal_strict(
  wal_raw : Bytes,
  lineage_id : String,
  journal_seq : UInt64,
  journal_rev_count : Int32,
  journal_ancestors : Array[ChainAnchorRecord],
  superseded_wal_opt : SupersededWalBinding?,
) -> Bool raise CustodyError {
  if wal_raw.length() == 0 {
    return false
  }
  let binding = match superseded_wal_opt {
    Some(b) => b
    None => return false
  }
  if wal_raw.length() != binding.byte_len ||
    binding.record_count <= 0 ||
    binding.start_seq >= binding.end_seq ||
    binding.end_seq >= journal_seq {
    return false
  }
  // Confirm both start and end anchors of the superseded WAL exist in `journal.v3`'s CHAIN history.
  let start_digest = match digest32_from_hex(binding.start_digest_hex) {
    Some(d) => d
    None => return false
  }
  let end_digest = match digest32_from_hex(binding.end_digest_hex) {
    Some(d) => d
    None => return false
  }
  let start_anc = match find_ancestor_by_digest(journal_ancestors, start_digest) {
    Some(a) if a.seq == binding.start_seq => a
    _ => return false
  }
  if !chain_ancestors_contain(journal_ancestors, binding.end_seq, end_digest) {
    return false
  }
  // Constant-time full-WAL digest check against the replacement journal's HMAC-covered `WALSUPER`.
  let actual_wal_sha = compute_superseded_wal_sha256(wal_raw)
  let expected_wal_sha = match digest32_from_hex(binding.raw_sha256_hex) {
    Some(d) => d
    None => return false
  }
  if !ct_equal_bytes_internal(
      actual_wal_sha.to_bytes(),
      expected_wal_sha.to_bytes(),
    ) {
    return false
  }
  let first = parse_and_verify_wal_record_at(wal_raw, 0)
  if first.lineage_id != lineage_id ||
    first.seq_no <= start_anc.seq ||
    first.seq_no >= journal_seq ||
    !ct_equal_bytes_internal(
      first.prev_chain_hash.to_bytes(),
      start_digest.to_bytes(),
    ) {
    return false
  }
  let mut offset = 0
  let mut prev_seq = start_anc.seq
  let mut last_seq = start_anc.seq
  let mut rec_count = 0
  let wlen = wal_raw.length()
  while offset < wlen {
    let rec = parse_and_verify_wal_record_at(wal_raw, offset)
    if rec.lineage_id != lineage_id ||
      rec.seq_no <= prev_seq ||
      rec.seq_no > binding.end_seq ||
      rec.seq_no >= journal_seq ||
      rec.revocation_count > journal_rev_count {
      return false
    }
    if offset > 0 {
      // Cross-check every retained ancestor still present in `journal_ancestors`
      // (records older than the 31-entry tail window are cryptographically authenticated
      // end-to-end by `binding.raw_sha256_hex` inside the replacement journal's HMAC).
      let mut found_prev_seq = false
      let mut digest_matched = false
      for anc in journal_ancestors {
        if anc.seq == prev_seq {
          found_prev_seq = true
          if anc.snapshot_digest_hex == rec.prev_chain_hash.to_hex() {
            digest_matched = true
            break
          }
        }
      }
      if found_prev_seq && !digest_matched {
        return false
      }
    }
    prev_seq = rec.seq_no
    last_seq = rec.seq_no
    rec_count = rec_count + 1
    offset = offset + rec.total_len
  }
  rec_count == binding.record_count && last_seq == binding.end_seq
}

///|
fn load_verified_disk_state(
  lock_fd : Int32,
  lock_path_bytes : Bytes,
  dir_path_bytes : Bytes,
  anchor_dir_bytes : Bytes,
  anchor_rel_bytes : Bytes,
  journal_file_path : String,
  anchor_file_path : String,
  wal_file_path : String,
) -> VerifiedDiskState? raise CustodyError {
  let journal_rel_bytes = @utf8.encode("journal.v3")
  let wal_rel_bytes = @utf8.encode("wal.v3")
  let anchor_opt = native_read_all_opt_at(
    lock_fd,
    lock_path_bytes,
    dir_path_bytes,
    anchor_rel_bytes,
    true,
    anchor_dir_bytes,
    anchor_file_path,
  )
  let journal_opt = native_read_all_opt_at(
    lock_fd,
    lock_path_bytes,
    dir_path_bytes,
    journal_rel_bytes,
    false,
    anchor_dir_bytes,
    journal_file_path,
  )
  let wal_opt = native_read_all_opt_at(
    lock_fd,
    lock_path_bytes,
    dir_path_bytes,
    wal_rel_bytes,
    false,
    anchor_dir_bytes,
    wal_file_path,
  )
  match (anchor_opt, journal_opt) {
    (None, None) => {
      if wal_opt is Some(_) {
        raise CustodyError::rollback_rejected(
          "orphan_wal_without_journal_or_anchor",
        )
      }
      None
    }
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
      let jmeta = parsed.meta
      let all_ancestors = jmeta.chain_ancestors.copy()
      let mut tip_anchor = jmeta.anchor
      let mut tip_sha = parsed.base_sha
      let mut wal_count = 0
      let mut wal_byte_len = 0L
      let mut has_superseded_wal = false
      match wal_opt {
        None => ()
        Some(wal_raw) => {
          if wal_raw.length() == 0 {
            raise CustodyError::rollback_rejected("wal_truncated_to_empty")
          }
          let first_rec = parse_and_verify_wal_record_at(wal_raw, 0)
          if ct_equal_bytes_internal(
              first_rec.prev_chain_hash.to_bytes(),
              jmeta.anchor.last_snapshot_digest.to_bytes(),
            ) {
            let (wal_tip, wal_sha, wcnt) = verify_wal_tail_meta(
              jmeta.anchor.lineage_id,
              jmeta.anchor.high_water_seq,
              jmeta.revocation_count,
              parsed.base_sha,
              jmeta.anchor.last_snapshot_digest,
              wal_raw,
              all_ancestors,
            )
            tip_anchor = wal_tip
            tip_sha = wal_sha
            wal_count = wcnt
            wal_byte_len = wal_raw.length().to_int64()
          } else if verify_superseded_wal_strict(
              wal_raw,
              jmeta.anchor.lineage_id,
              jmeta.anchor.high_water_seq,
              jmeta.revocation_count,
              jmeta.chain_ancestors,
              jmeta.superseded_wal,
            ) {
            // R1-04: NEVER unlink superseded `wal.v3` here! Cleanup is deferred
            // until AFTER anchor continuity checks AND keyed HMAC authentication
            // succeed in `CustodyJournal::restore_from_sink`.
            has_superseded_wal = true
            wal_byte_len = 0L
          } else {
            raise CustodyRejected(
              code=@crypto_types.InvalidProof,
              key_id="",
              request_id="",
              reason="wal_chain_head_diverges_from_journal",
            )
          }
        }
      }
      if tip_anchor.lineage_id != ext_anchor.lineage_id {
        raise CustodyError::rollback_rejected(
          "journal_lineage_diverges_from_external_anchor",
        )
      }
      if tip_anchor.high_water_seq < ext_anchor.seq_no {
        raise CustodyError::rollback_rejected(
          "journal_rollback_detected_against_external_anchor",
        )
      }
      if jmeta.revocation_count < ext_anchor.revocation_count {
        raise CustodyError::rollback_rejected(
          "journal_revocation_count_rollback_against_external_anchor",
        )
      }
      if tip_anchor.high_water_seq == ext_anchor.seq_no {
        if !ct_equal_bytes_internal(
            tip_anchor.last_snapshot_digest.to_bytes(),
            ext_anchor.chain_head_sha256.to_bytes(),
          ) ||
          jmeta.revocation_count != ext_anchor.revocation_count {
          raise CustodyError::rollback_rejected(
            "journal_chain_head_diverges_from_external_anchor",
          )
        }
      } else if !chain_ancestors_contain(
          all_ancestors,
          ext_anchor.seq_no,
          ext_anchor.chain_head_sha256,
        ) {
        raise CustodyError::rollback_rejected(
          "journal_chain_head_diverges_from_external_anchor",
        )
      }
      let effective_anchor : DurableAnchor = if wal_count > 0 {
        tip_anchor
      } else {
        {
          lineage_id: ext_anchor.lineage_id,
          high_water_seq: ext_anchor.seq_no,
          last_snapshot_digest: ext_anchor.chain_head_sha256,
        }
      }
      Some({
        external_anchor: ext_anchor,
        effective_anchor,
        tip_anchor,
        tip_revocation_count: jmeta.revocation_count,
        base_snapshot_bytes: parsed.snapshot_bytes,
        tip_sha_state: tip_sha,
        wal_record_count: wal_count,
        wal_byte_len,
        has_superseded_wal,
      })
    }
  }
}

///|
/// Real POSIX crash-consistent durable journal sink storing authenticated base snapshot
/// bytes inside `journal.v3`, O(1) append-only chained binary WAL records inside `wal.v3`
/// (`fdatasync`), AND a separate atomic/fsynced external anti-rollback anchor file
/// (`<journal_path>.anchor` by default, or caller-specified path) across process restarts
/// (`RB-17`, `SCR-015`).
pub struct FileJournalSink {
  priv dir_path : String
  priv journal_file_path : String
  priv anchor_file_path : String
  priv wal_file_path : String
  priv dir_path_bytes : Bytes
  priv lock_file_path_bytes : Bytes
  priv journal_file_path_bytes : Bytes
  priv anchor_file_path_bytes : Bytes
  priv wal_file_path_bytes : Bytes
  priv anchor_dir_bytes : Bytes
  priv anchor_rel_bytes : Bytes
  priv journal_rel_bytes : Bytes
  priv wal_rel_bytes : Bytes
  priv mut lock_fd : Int32
  priv mut wal_fd : Int32
  priv owner_pid : Int32
  priv mut closed : Bool
  priv mut fenced_reason : String?
  priv mut last_accepted_anchor : DurableAnchor?
  priv mut wal_session_dirty : Bool
  priv cache : SinkDiskCache
}

///|
pub fn FileJournalSink::is_native_supported() -> Bool {
  true
}

///|
/// Opens (or creates) a POSIX durable journal directory under `dir_path` using
/// `<dir_path>/journal.v3.anchor` as the separate external anti-rollback anchor,
/// acquires an exclusive `flock` on `custody.lock`, cleans up any crash-interrupted
/// stale `.tmp.*` files, and cross-checks `journal.v3` + `wal.v3` against `.anchor` fail-closed.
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
  let wal_file_path = dir_path + "/wal.v3"
  if anchor_file_path == journal_file_path ||
    anchor_file_path == lock_path ||
    anchor_file_path == wal_file_path {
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
  if lfd == CUSTODY_FS_ERR_LOCKED {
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

  // Pin the anchor directory identity onto the lock slot before any file I/O (`V032-H-029`).
  let anchor_parent_str = match parent_dir_of_path(anchor_file_path) {
    Some(p) => p
    None => "."
  }
  let anchor_same_dir = anchor_parent_str == dir_path
  let anchor_dir_bytes = @utf8.encode(anchor_parent_str)
  let anchor_rel_bytes = @utf8.encode(basename_of_path(anchor_file_path))
  let journal_rel_bytes = @utf8.encode("journal.v3")
  let wal_rel_bytes = @utf8.encode("wal.v3")
  let pin_rc = ffi_custody_pin_anchor_dir(
    lfd,
    anchor_dir_bytes,
    anchor_dir_bytes.length(),
    if anchor_same_dir { 1 } else { 0 },
  )
  if pin_rc != CUSTODY_FS_OK {
    let _ = ffi_custody_release_flock(lfd)
    if pin_rc == CUSTODY_FS_ERR_FORK {
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      )
    }
    if pin_rc == CUSTODY_FS_ERR_IDENTITY {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_dir_identity_changed",
      )
    }
    raise CustodyError::sink_failure("pin_anchor_dir_failed:" + anchor_parent_str)
  }

  // Clean up any stale crash-interrupted `.tmp.*` files strictly via pinned dirfd (`R1-27`)
  let clean_dir_rc = ffi_custody_clean_stale_temps_at(
    lfd,
    lock_bytes,
    lock_bytes.length(),
    dir_bytes,
    dir_bytes.length(),
    0,
    anchor_dir_bytes,
    anchor_dir_bytes.length(),
    anchor_rel_bytes,
    anchor_rel_bytes.length(),
  )
  if clean_dir_rc < 0 {
    let _ = ffi_custody_release_flock(lfd)
    if clean_dir_rc == CUSTODY_FS_ERR_FORK {
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      )
    }
    if clean_dir_rc == CUSTODY_FS_ERR_IDENTITY {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_dir_identity_changed",
      )
    }
    raise CustodyError::sink_failure(
      "clean_stale_temp_files_failed:" + dir_path,
    )
  }
  let anchor_path_bytes = @utf8.encode(anchor_file_path)
  if !anchor_same_dir {
    let clean_anc_rc = ffi_custody_clean_stale_temps_at(
      lfd,
      lock_bytes,
      lock_bytes.length(),
      dir_bytes,
      dir_bytes.length(),
      1,
      anchor_dir_bytes,
      anchor_dir_bytes.length(),
      anchor_rel_bytes,
      anchor_rel_bytes.length(),
    )
    if clean_anc_rc < 0 {
      let _ = ffi_custody_release_flock(lfd)
      if clean_anc_rc == CUSTODY_FS_ERR_FORK {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id="",
          request_id="",
          reason="file_journal_sink_forked_child_rejected",
        )
      }
      if clean_anc_rc == CUSTODY_FS_ERR_IDENTITY {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="file_journal_sink_dir_identity_changed",
        )
      }
      raise CustodyError::sink_failure(
        "clean_stale_anchor_temp_files_failed:" + anchor_file_path,
      )
    }
  }

  let verify_res : Result[VerifiedDiskState?, CustodyError] = try {
    Ok(
      load_verified_disk_state(
        lfd,
        lock_bytes,
        dir_bytes,
        anchor_dir_bytes,
        anchor_rel_bytes,
        journal_file_path,
        anchor_file_path,
        wal_file_path,
      ),
    )
  } catch {
    err => Err(err)
  }
  let initial_state : VerifiedDiskState? = match verify_res {
    Err(err) => {
      let _ = ffi_custody_release_flock(lfd)
      raise err
    }
    Ok(st_opt) => st_opt
  }
  let initial_anchor : DurableAnchor? = match initial_state {
    Some(st) => Some(st.tip_anchor)
    None => None
  }
  let journal_path_bytes = @utf8.encode(journal_file_path)
  let wal_path_bytes = @utf8.encode(wal_file_path)
  let stats_buf : FixedArray[Int64] = FixedArray::make(24, 0L)
  let stat_rc = ffi_custody_stat_bundle(
    lfd,
    lock_bytes,
    lock_bytes.length(),
    dir_bytes,
    dir_bytes.length(),
    journal_path_bytes,
    journal_path_bytes.length(),
    anchor_path_bytes,
    anchor_path_bytes.length(),
    wal_path_bytes,
    wal_path_bytes.length(),
    -1,
    stats_buf,
  )
  {
    dir_path,
    journal_file_path,
    anchor_file_path,
    wal_file_path,
    dir_path_bytes: dir_bytes,
    lock_file_path_bytes: lock_bytes,
    journal_file_path_bytes: journal_path_bytes,
    anchor_file_path_bytes: anchor_path_bytes,
    wal_file_path_bytes: wal_path_bytes,
    anchor_dir_bytes,
    anchor_rel_bytes,
    journal_rel_bytes,
    wal_rel_bytes,
    lock_fd: lfd,
    wal_fd: -1,
    owner_pid: ffi_custody_getpid(),
    closed: false,
    fenced_reason: None,
    last_accepted_anchor: initial_anchor,
    wal_session_dirty: false,
    cache: {
      valid: stat_rc == 0,
      stats: stats_buf,
      state: if stat_rc == 0 { initial_state } else { None },
    },
  }
}

///|
fn FileJournalSink::invalidate_cache_and_close_wal(
  self : FileJournalSink,
) -> Unit {
  if self.wal_fd >= 0 {
    let _ = ffi_custody_wal_close(self.wal_fd)
    self.wal_fd = -1
  }
  self.cache.valid = false
  self.cache.state = None
}

///|
fn FileJournalSink::refresh_cache_stats(
  self : FileJournalSink,
  state_opt : VerifiedDiskState?,
) -> Unit {
  let rc = ffi_custody_stat_bundle(
    self.lock_fd,
    self.lock_file_path_bytes,
    self.lock_file_path_bytes.length(),
    self.dir_path_bytes,
    self.dir_path_bytes.length(),
    self.journal_file_path_bytes,
    self.journal_file_path_bytes.length(),
    self.anchor_file_path_bytes,
    self.anchor_file_path_bytes.length(),
    self.wal_file_path_bytes,
    self.wal_file_path_bytes.length(),
    self.wal_fd,
    self.cache.stats,
  )
  if rc == 0 {
    self.cache.state = state_opt
    self.cache.valid = true
  } else {
    self.cache.state = None
    self.cache.valid = false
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
  let chk = ffi_custody_check_lock_owner(
    self.lock_fd,
    self.lock_file_path_bytes,
    self.lock_file_path_bytes.length(),
    self.dir_path_bytes,
    self.dir_path_bytes.length(),
  )
  if chk == CUSTODY_FS_ERR_FORK {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="file_journal_sink_forked_child_rejected",
    )
  }
  if chk == CUSTODY_FS_ERR_IDENTITY {
    raise CustodyRejected(
      code=@crypto_types.ConflictDetected,
      key_id="",
      request_id="",
      reason="file_journal_sink_lock_or_dir_inode_mismatch",
    )
  }
  if chk != CUSTODY_FS_OK {
    raise CustodyError::sink_failure("file_journal_sink_lock_invalid")
  }
}

///|
fn superseded_wal_bindings_equal(
  a : SupersededWalBinding?,
  b : SupersededWalBinding?,
) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(x), Some(y)) =>
      x.start_seq == y.start_seq &&
      x.start_digest_hex == y.start_digest_hex &&
      x.end_seq == y.end_seq &&
      x.end_digest_hex == y.end_digest_hex &&
      x.record_count == y.record_count &&
      x.byte_len == y.byte_len &&
      ct_equal_bytes_internal(
        @utf8.encode(x.raw_sha256_hex),
        @utf8.encode(y.raw_sha256_hex),
      )
    _ => false
  }
}

///|
/// Validates that a package-private sealed `AuthenticatedCompactionProof` matches the
/// exact replacement snapshot, anchor, revocation count, and superseded-WAL binding (`R1-04`).
#warnings("-result_error_return")
fn verify_compaction_proof_for_wal_cleanup(
  proof_opt : AuthenticatedCompactionProof?,
  candidate_anchor : DurableAnchor,
  candidate_meta : SnapshotAnchorMeta,
  snapshot_bytes : Bytes,
  require_superseded_binding : Bool,
) -> Result[AuthenticatedCompactionProof, CustodyError] {
  match proof_opt {
    None =>
      Err(
        CustodyRejected(
          code=@crypto_types.UnauthorizedOperation,
          key_id="",
          request_id="",
          reason="wal_cleanup_requires_authenticated_compaction_proof",
        ),
      )
    Some(proof) => {
      let binding_ok = if require_superseded_binding {
        proof.superseded_wal is Some(_) &&
        superseded_wal_bindings_equal(
          proof.superseded_wal,
          candidate_meta.superseded_wal,
        )
      } else {
        superseded_wal_bindings_equal(
          proof.superseded_wal,
          candidate_meta.superseded_wal,
        )
      }
      if proof.lineage_id != candidate_anchor.lineage_id ||
        proof.sequence != candidate_anchor.high_water_seq ||
        proof.revocation_count != candidate_meta.revocation_count ||
        proof.authenticated_bytes_len != snapshot_bytes.length() ||
        !ct_equal_bytes_internal(
          proof.snapshot_digest.to_bytes(),
          candidate_anchor.last_snapshot_digest.to_bytes(),
        ) ||
        !binding_ok {
        return Err(
          CustodyRejected(
            code=@crypto_types.UnauthorizedOperation,
            key_id="",
            request_id="",
            reason="wal_cleanup_compaction_proof_mismatch",
          ),
        )
      }
      Ok(proof)
    }
  }
}

///|
/// Unlinks a brand-new uncommitted empty `wal.v3` created in the current failed
/// `persist_wal_record` attempt (`created_wal_now == true`, pre-commit `CUSTODY_FS_ERR_IO`).
/// Never callable for cleaning up committed or superseded WAL files.
#warnings("-result_error_return")
fn FileJournalSink::unlink_uncommitted_new_wal_or_fence(
  self : FileJournalSink,
  prior_state : VerifiedDiskState,
  fence_reason : String,
) -> Result[Unit, CustodyError] {
  if prior_state.wal_byte_len != 0L ||
    prior_state.wal_record_count != 0 ||
    prior_state.has_superseded_wal {
    self.fenced_reason = Some("refused_unauthenticated_existing_wal_unlink")
    self.invalidate_cache_and_close_wal()
    return Err(
      CustodyRejected(
        code=@crypto_types.UnauthorizedOperation,
        key_id="",
        request_id="",
        reason="wal_cleanup_requires_authenticated_compaction_proof",
      ),
    )
  }
  self.unlink_wal_fd_raw_or_fence(fence_reason)
}

///|
/// Unlinks a committed/superseded `wal.v3` ONLY when presented with a verified
/// package-private sealed `AuthenticatedCompactionProof` (`R1-04`, `R1-05`).
/// Fences the sink on ANY unlink failure so no subsequent mutation can append onto an
/// uncleaned or mismatched WAL file.
#warnings("-result_error_return")
fn FileJournalSink::unlink_superseded_wal_with_proof(
  self : FileJournalSink,
  proof : AuthenticatedCompactionProof,
  candidate_anchor : DurableAnchor,
  candidate_meta : SnapshotAnchorMeta,
  snapshot_bytes : Bytes,
  require_superseded_binding : Bool,
  fence_reason : String,
) -> Result[Unit, CustodyError] {
  match
    verify_compaction_proof_for_wal_cleanup(
      Some(proof),
      candidate_anchor,
      candidate_meta,
      snapshot_bytes,
      require_superseded_binding,
    ) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  self.unlink_wal_fd_raw_or_fence(fence_reason)
}

///|
#warnings("-result_error_return")
fn FileJournalSink::unlink_wal_fd_raw_or_fence(
  self : FileJournalSink,
  fence_reason : String,
) -> Result[Unit, CustodyError] {
  if self.wal_fd >= 0 {
    let _ = ffi_custody_wal_close(self.wal_fd)
    self.wal_fd = -1
  }
  let rc = ffi_custody_wal_unlink_at(
    self.lock_fd,
    self.lock_file_path_bytes,
    self.lock_file_path_bytes.length(),
    self.dir_path_bytes,
    self.dir_path_bytes.length(),
  )
  if rc == CUSTODY_FS_OK {
    return Ok(())
  }
  if rc == CUSTODY_FS_ERR_FORK {
    return Err(
      CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      ),
    )
  }
  self.fenced_reason = Some(fence_reason)
  self.invalidate_cache_and_close_wal()
  if rc == CUSTODY_FS_ERR_IDENTITY {
    return Err(
      CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_dir_identity_changed",
      ),
    )
  }
  Err(
    CustodyError::sink_failure(
      "ambiguous_wal_unlink_failed:" + self.wal_file_path,
    ),
  )
}

///|
/// Verifies exclusive `flock` ownership + PID + `(journal.v3, .anchor, wal.v3)` stat
/// fingerprints in O(1) via a single C call. On cache hit, returns the verified in-memory
/// disk state without reading/re-parsing files; on ANY external modification, invalidates
/// cache and performs full fail-closed disk + chain + anchor verification.
fn FileJournalSink::get_verified_state(
  self : FileJournalSink,
) -> VerifiedDiskState? raise CustodyError {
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
  if self.cache.valid {
    let vrc = ffi_custody_verify_cache_stat(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.lock_file_path_bytes.length(),
      self.dir_path_bytes,
      self.dir_path_bytes.length(),
      self.journal_file_path_bytes,
      self.journal_file_path_bytes.length(),
      self.anchor_file_path_bytes,
      self.anchor_file_path_bytes.length(),
      self.wal_file_path_bytes,
      self.wal_file_path_bytes.length(),
      self.wal_fd,
      self.cache.stats,
    )
    if vrc == CUSTODY_FS_OK {
      return self.cache.state
    }
    if vrc == CUSTODY_FS_ERR_FORK {
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      )
    }
    if vrc == CUSTODY_FS_ERR_IDENTITY {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_lock_or_dir_inode_mismatch",
      )
    }
    if vrc < 0 {
      raise CustodyError::sink_failure("file_journal_sink_lock_invalid")
    }
    self.invalidate_cache_and_close_wal()
  } else {
    self.ensure_open_and_owner_bound()
  }
  let reload_res : Result[VerifiedDiskState?, CustodyError] = try {
    Ok(
      load_verified_disk_state(
        self.lock_fd,
        self.lock_file_path_bytes,
        self.dir_path_bytes,
        self.anchor_dir_bytes,
        self.anchor_rel_bytes,
        self.journal_file_path,
        self.anchor_file_path,
        self.wal_file_path,
      ),
    )
  } catch {
    err => Err(err)
  }
  let reloaded = match reload_res {
    Ok(r) => r
    Err(err) => {
      match err {
        CustodyRejected(reason="wal_chain_head_diverges_from_journal", ..) => {
          self.fenced_reason = Some("superseded_wal_verification_failed")
          self.invalidate_cache_and_close_wal()
        }
        _ => ()
      }
      raise err
    }
  }
  match (self.last_accepted_anchor, reloaded) {
    (Some(_), None) =>
      raise CustodyError::rollback_rejected("journal_deleted_while_sink_open")
    (Some(last_acc), Some(st)) => {
      if st.tip_anchor.lineage_id != last_acc.lineage_id ||
        st.tip_anchor.high_water_seq < last_acc.high_water_seq {
        raise CustodyError::rollback_rejected(
          "live_sink_rollback_detected_on_reload",
        )
      }
      if st.tip_anchor.high_water_seq == last_acc.high_water_seq &&
        !ct_equal_bytes_internal(
          st.tip_anchor.last_snapshot_digest.to_bytes(),
          last_acc.last_snapshot_digest.to_bytes(),
        ) {
        raise CustodyError::rollback_rejected(
          "live_sink_digest_divergence_on_reload",
        )
      }
    }
    _ => ()
  }
  self.refresh_cache_stats(reloaded)
  reloaded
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
fn external_anchor_matches_tip(st : VerifiedDiskState) -> Bool {
  st.external_anchor.lineage_id == st.tip_anchor.lineage_id &&
  st.external_anchor.seq_no == st.tip_anchor.high_water_seq &&
  st.external_anchor.revocation_count == st.tip_revocation_count &&
  ct_equal_bytes_internal(
    st.external_anchor.chain_head_sha256.to_bytes(),
    st.tip_anchor.last_snapshot_digest.to_bytes(),
  )
}

///|
pub fn FileJournalSink::close(self : FileJournalSink) -> Unit {
  if !self.closed && self.lock_fd >= 0 {
    if self.fenced_reason is None && ffi_custody_getpid() == self.owner_pid {
      if self.wal_session_dirty {
        let verified_state_opt : VerifiedDiskState? = if self.cache.valid {
          let stat_ok = ffi_custody_verify_cache_stat(
            self.lock_fd,
            self.lock_file_path_bytes,
            self.lock_file_path_bytes.length(),
            self.dir_path_bytes,
            self.dir_path_bytes.length(),
            self.journal_file_path_bytes,
            self.journal_file_path_bytes.length(),
            self.anchor_file_path_bytes,
            self.anchor_file_path_bytes.length(),
            self.wal_file_path_bytes,
            self.wal_file_path_bytes.length(),
            self.wal_fd,
            self.cache.stats,
          )
          if stat_ok == 0 {
            self.cache.state
          } else {
            self.fenced_reason = Some("close_anchor_stat_mismatch")
            None
          }
        } else {
          let reload_res : Result[VerifiedDiskState?, CustodyError] = try {
            Ok(
              load_verified_disk_state(
                self.lock_fd,
                self.lock_file_path_bytes,
                self.dir_path_bytes,
                self.anchor_dir_bytes,
                self.anchor_rel_bytes,
                self.journal_file_path,
                self.anchor_file_path,
                self.wal_file_path,
              ),
            )
          } catch {
            err => Err(err)
          }
          match reload_res {
            Ok(st_opt) => st_opt
            Err(_) => {
              self.fenced_reason = Some("close_anchor_verification_failed")
              None
            }
          }
        }
        if self.fenced_reason is None {
          match verified_state_opt {
            Some(st) =>
              if !external_anchor_matches_tip(st) {
                if st.tip_anchor.lineage_id == st.external_anchor.lineage_id &&
                  st.tip_anchor.high_water_seq > st.external_anchor.seq_no &&
                  st.tip_revocation_count >= st.external_anchor.revocation_count {
                  let new_ext : ExternalRollbackAnchor = {
                    lineage_id: st.tip_anchor.lineage_id,
                    seq_no: st.tip_anchor.high_water_seq,
                    chain_head_sha256: st.tip_anchor.last_snapshot_digest,
                    revocation_count: st.tip_revocation_count,
                  }
                  let anchor_bytes = format_external_anchor_v1(new_ext)
                  let sync_res : Result[Unit, CustodyError] = try {
                    native_atomic_write_at(
                      self.lock_fd,
                      self.lock_file_path_bytes,
                      self.dir_path_bytes,
                      self.anchor_rel_bytes,
                      self.anchor_file_path_bytes,
                      true,
                      self.anchor_dir_bytes,
                      self.anchor_file_path,
                      anchor_bytes,
                    )
                    Ok(())
                  } catch {
                    err => Err(err)
                  }
                  match sync_res {
                    Ok(_) => ()
                    Err(_) =>
                      self.fenced_reason = Some("close_anchor_sync_failed")
                  }
                } else {
                  self.fenced_reason = Some("close_anchor_mismatch")
                }
              }
            None => self.fenced_reason = Some("close_anchor_state_missing")
          }
        }
      } else if self.cache.valid {
        match self.cache.state {
          Some(st) =>
            if st.tip_anchor.lineage_id != st.external_anchor.lineage_id ||
              st.tip_anchor.high_water_seq < st.external_anchor.seq_no ||
              st.tip_revocation_count < st.external_anchor.revocation_count ||
              (st.tip_anchor.high_water_seq == st.external_anchor.seq_no &&
                !external_anchor_matches_tip(st)) {
              self.fenced_reason = Some("close_anchor_mismatch")
            }
          None => ()
        }
      }
    }
    self.invalidate_cache_and_close_wal()
    self.wal_session_dirty = false
    let _ = ffi_custody_release_flock(self.lock_fd)
    self.lock_fd = -1
    self.closed = true
  }
}

///|
/// Reads and verifies the separate external anti-rollback anchor cross-checked
/// against `journal.v3` and `wal.v3`. Fails closed on any rollback, missing journal,
/// truncation, or chain-head divergence.
#warnings("-result_error_return")
pub fn FileJournalSink::read_external_anchor(
  self : FileJournalSink,
) -> Result[ExternalRollbackAnchor?, CustodyError] {
  try {
    match self.get_verified_state() {
      None => Ok(None)
      Some(state) => Ok(Some(state.external_anchor))
    }
  } catch {
    err => Err(err)
  }
}

///|
/// Reads and verifies the committed anchor cross-checked between `journal.v3`,
/// `wal.v3`, and the separate external anti-rollback `.anchor` file.
/// Returns `Ok(None)` ONLY when `journal.v3`, `wal.v3`, and `.anchor` all do not exist;
/// fails closed with `Err(...)` on closed sink, I/O error, symlink, rollback,
/// deletion, truncation, divergence, or corruption.
#warnings("-result_error_return")
pub fn FileJournalSink::read_anchor(
  self : FileJournalSink,
) -> Result[DurableAnchor?, CustodyError] {
  try {
    match self.get_verified_state() {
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
        match
          native_read_all_opt_at(
            self.lock_fd,
            self.lock_file_path_bytes,
            self.dir_path_bytes,
            self.anchor_rel_bytes,
            true,
            self.anchor_dir_bytes,
            self.anchor_file_path,
          ) {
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
fn FileJournalSink::materialize_combined_snapshot(
  self : FileJournalSink,
  state : VerifiedDiskState,
) -> Bytes raise CustodyError {
  if state.wal_record_count == 0 {
    return state.base_snapshot_bytes
  }
  let wal_raw = match
    native_read_all_opt_at(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.dir_path_bytes,
      self.wal_rel_bytes,
      false,
      self.anchor_dir_bytes,
      self.wal_file_path,
    ) {
    Some(b) if b.length() > 0 => b
    _ => raise CustodyError::rollback_rejected("wal_missing_during_snapshot_read")
  }
  let combined = concat_chunks([state.base_snapshot_bytes, wal_raw])
  let actual_dig = sha256_digest32(combined)
  if !ct_equal_bytes_internal(
      actual_dig.to_bytes(),
      state.tip_anchor.last_snapshot_digest.to_bytes(),
    ) {
    self.invalidate_cache_and_close_wal()
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="wal_snapshot_readback_digest_mismatch",
    )
  }
  combined
}

///|
pub fn FileJournalSink::latest_snapshot(self : FileJournalSink) -> Bytes? {
  try {
    match self.get_verified_state() {
      None => None
      Some(state) => Some(self.materialize_combined_snapshot(state))
    }
  } catch {
    _ => None
  }
}

///|
#warnings("-result_error_return")
fn FileJournalSink::persist_wal_record(
  self : FileJournalSink,
  wal_bytes : Bytes,
  sequence : UInt64,
) -> Result[Unit, CustodyError] {
  let disk_state_res : Result[VerifiedDiskState?, CustodyError] = Ok(
    self.get_verified_state(),
  ) catch {
    err => Err(err)
  }
  let state = match disk_state_res {
    Err(err) => return Err(err)
    Ok(None) =>
      return Err(
        CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="wal_append_requires_base_snapshot",
        ),
      )
    Ok(Some(st)) => st
  }
  let rec_res : Result[ParsedWalRecord, CustodyError] = Ok(
    parse_and_verify_wal_record_at(wal_bytes, 0),
  ) catch {
    err => Err(err)
  }
  let rec = match rec_res {
    Err(err) => return Err(err)
    Ok(r) => r
  }
  if rec.total_len != wal_bytes.length() {
    return Err(
      CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="wal_record_trailing_bytes",
      ),
    )
  }
  if rec.seq_no != sequence {
    return Err(
      CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id="",
        request_id="",
        reason="snapshot_header_seq_mismatch",
      ),
    )
  }
  let cur_tip = state.tip_anchor
  if rec.lineage_id != cur_tip.lineage_id ||
    rec.lineage_id != state.external_anchor.lineage_id {
    return Err(
      CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_sink_lineage_mismatch",
      ),
    )
  }
  if sequence < cur_tip.high_water_seq ||
    sequence < state.external_anchor.seq_no {
    return Err(
      CustodyError::rollback_rejected("file_sink_sequence_rollback_rejected"),
    )
  }
  if sequence == cur_tip.high_water_seq ||
    sequence == state.external_anchor.seq_no {
    return Err(
      CustodyError::rollback_rejected(
        "file_sink_same_sequence_digest_divergence",
      ),
    )
  }
  if rec.revocation_count < state.tip_revocation_count ||
    rec.revocation_count < state.external_anchor.revocation_count {
    return Err(
      CustodyError::rollback_rejected(
        "file_sink_revocation_count_rollback_rejected",
      ),
    )
  }
  if rec.revocation_count != state.tip_revocation_count {
    return Err(
      CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="wal_revocation_requires_checkpoint",
      ),
    )
  }
  if !ct_equal_bytes_internal(
      rec.prev_chain_hash.to_bytes(),
      cur_tip.last_snapshot_digest.to_bytes(),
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
  match self.last_accepted_anchor {
    Some(last_acc) => {
      if rec.lineage_id != last_acc.lineage_id {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="file_sink_lineage_mismatch",
          ),
        )
      }
      if sequence <= last_acc.high_water_seq {
        return Err(
          CustodyError::rollback_rejected(
            "file_sink_sequence_rollback_rejected",
          ),
        )
      }
      if !ct_equal_bytes_internal(
          rec.prev_chain_hash.to_bytes(),
          last_acc.last_snapshot_digest.to_bytes(),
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

  // R1-05: Refuse to append onto an uncleaned superseded WAL or mismatched prior WAL length!
  if state.has_superseded_wal {
    self.fenced_reason = Some("uncleaned_superseded_wal_blocks_append")
    self.invalidate_cache_and_close_wal()
    return Err(
      CustodyError::sink_failure(
        "ambiguous_uncleaned_superseded_wal:" + self.wal_file_path,
      ),
    )
  }

  let wal_stat : FixedArray[Int64] = FixedArray::make(8, 0L)
  let mut created_wal_now = false
  if self.wal_fd < 0 {
    let fd = ffi_custody_wal_open_at(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.lock_file_path_bytes.length(),
      self.dir_path_bytes,
      self.dir_path_bytes.length(),
      self.wal_file_path_bytes,
      self.wal_file_path_bytes.length(),
      wal_stat,
    )
    if fd == CUSTODY_FS_ERR_FORK {
      return Err(
        CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id="",
          request_id="",
          reason="file_journal_sink_forked_child_rejected",
        ),
      )
    }
    if fd == CUSTODY_FS_ERR_IDENTITY {
      self.invalidate_cache_and_close_wal()
      return Err(
        CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="file_journal_sink_dir_identity_changed",
        ),
      )
    }
    if fd < 0 {
      return Err(
        CustodyError::sink_failure(
          "atomic_write_pre_rename_failed:" + self.wal_file_path,
        ),
      )
    }
    if wal_stat[3] != state.wal_byte_len {
      let _ = ffi_custody_wal_close(fd)
      self.fenced_reason = Some("wal_length_mismatch_against_authenticated_state")
      self.invalidate_cache_and_close_wal()
      return Err(
        CustodyError::sink_failure(
          "ambiguous_wal_length_mismatch:" + self.wal_file_path,
        ),
      )
    }
    self.wal_fd = fd
    created_wal_now = wal_stat[3] == 0L
  }
  let app_rc = ffi_custody_wal_append_at(
    self.lock_fd,
    self.lock_file_path_bytes,
    self.lock_file_path_bytes.length(),
    self.dir_path_bytes,
    self.dir_path_bytes.length(),
    self.wal_fd,
    self.wal_file_path_bytes,
    self.wal_file_path_bytes.length(),
    wal_bytes,
    wal_bytes.length(),
    state.wal_byte_len,
    wal_stat,
  )
  if app_rc == CUSTODY_FS_ERR_FORK {
    return Err(
      CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="file_journal_sink_forked_child_rejected",
      ),
    )
  }
  if app_rc == CUSTODY_FS_ERR_IDENTITY {
    self.invalidate_cache_and_close_wal()
    return Err(
      CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_dir_identity_changed",
      ),
    )
  }
  if app_rc == CUSTODY_FS_ERR_WAL_SIZE {
    self.invalidate_cache_and_close_wal()
    return Err(
      CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="file_journal_sink_wal_size_mismatch",
      ),
    )
  }
  if app_rc == CUSTODY_FS_ERR_TOO_LARGE {
    return Err(
      CustodyError::sink_failure(
        "file_exceeds_journal_max_bytes:" + self.wal_file_path,
      ),
    )
  }
  if app_rc == CUSTODY_FS_ERR_IO {
    if created_wal_now {
      match
        self.unlink_uncommitted_new_wal_or_fence(
          state,
          "wal_rollback_unlink_failed",
        ) {
        Ok(_) => ()
        Err(err) => return Err(err)
      }
      self.refresh_cache_stats(Some(state))
    } else {
      self.refresh_cache_stats(Some(state))
    }
    return Err(
      CustodyError::sink_failure(
        "atomic_write_pre_rename_failed:" + self.wal_file_path,
      ),
    )
  }
  if app_rc != CUSTODY_FS_OK {
    self.fenced_reason = Some("wal_fdatasync_ambiguous_failure")
    self.invalidate_cache_and_close_wal()
    return Err(
      CustodyError::sink_failure(
        "ambiguous_wal_sync_failure:" + self.wal_file_path,
      ),
    )
  }

  let next_sha = state.tip_sha_state.clone()
  next_sha.update_bytes(wal_bytes)
  let next_digest = next_sha.finalize_digest()
  let next_tip : DurableAnchor = {
    lineage_id: cur_tip.lineage_id,
    high_water_seq: sequence,
    last_snapshot_digest: next_digest,
  }
  let next_ext : ExternalRollbackAnchor = {
    lineage_id: cur_tip.lineage_id,
    seq_no: sequence,
    chain_head_sha256: next_digest,
    revocation_count: state.tip_revocation_count,
  }
  let anchor_bytes = format_external_anchor_v1(next_ext)
  let awrite_res : Result[Unit, CustodyError] = try {
    native_atomic_write_at(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.dir_path_bytes,
      self.anchor_rel_bytes,
      self.anchor_file_path_bytes,
      true,
      self.anchor_dir_bytes,
      self.anchor_file_path,
      anchor_bytes,
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match awrite_res {
    Err(_) => {
      self.fenced_reason = Some("anchor_commit_failed_after_wal_append")
      self.invalidate_cache_and_close_wal()
      return Err(
        CustodyError::sink_failure(
          "ambiguous_anchor_commit_failed_after_wal_append:" +
          self.anchor_file_path,
        ),
      )
    }
    Ok(_) => ()
  }
  let next_state : VerifiedDiskState = {
    external_anchor: next_ext,
    effective_anchor: next_tip,
    tip_anchor: next_tip,
    tip_revocation_count: state.tip_revocation_count,
    base_snapshot_bytes: state.base_snapshot_bytes,
    tip_sha_state: next_sha,
    wal_record_count: state.wal_record_count + 1,
    wal_byte_len: state.wal_byte_len + wal_bytes.length().to_int64(),
    has_superseded_wal: false,
  }
  self.refresh_cache_stats(Some(next_state))
  self.last_accepted_anchor = Some(next_tip)
  self.wal_session_dirty = true
  Ok(())
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for FileJournalSink with fn persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  // R1-04: Consume any package-private single-use `AuthenticatedCompactionProof`
  // immediately so it can never leak across calls on early error returns.
  let compaction_proof_opt = take_authenticated_compaction_proof()
  let owner_res : Result[Unit, CustodyError] = try {
    if !self.cache.valid {
      self.ensure_open_and_owner_bound()
    } else if self.closed || self.lock_fd < 0 {
      raise CustodyError::sink_failure("file_journal_sink_closed")
    }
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
  if is_wal_record_prefix(snapshot_bytes, 0) {
    return self.persist_wal_record(snapshot_bytes, sequence)
  }

  let (base_part, wal_part) = split_v3_snapshot_and_wal(snapshot_bytes)
  let (candidate_meta, candidate_base_sha) = if wal_part.length() == 0 {
    match extract_v3_base_meta_with_sha(base_part) {
      Some((m, s)) => (m, Some(s))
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
  } else {
    match extract_snapshot_anchor_meta(snapshot_bytes) {
      Some(m) => (m, None)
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
    self.get_verified_state(),
  ) catch {
    err => Err(err)
  }
  let mut same_seq_idempotent = false
  let mut existing_wal_on_disk = false
  let mut prev_state_opt : VerifiedDiskState? = None
  match disk_state_res {
    Err(err) => return Err(err)
    Ok(Some(state)) => {
      prev_state_opt = Some(state)
      existing_wal_on_disk = state.wal_record_count > 0 ||
        state.wal_byte_len > 0L ||
        state.has_superseded_wal ||
        self.wal_fd >= 0
      let cur_ext = state.external_anchor
      let cur_j = state.tip_anchor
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
        candidate_meta.revocation_count < state.tip_revocation_count {
        return Err(
          CustodyError::rollback_rejected(
            "file_sink_revocation_count_rollback_rejected",
          ),
        )
      }
      if sequence == cur_ext.seq_no {
        let cur_combined_res : Result[Bytes, CustodyError] = Ok(
          self.materialize_combined_snapshot(state),
        ) catch {
          err => Err(err)
        }
        let cur_combined = match cur_combined_res {
          Ok(b) => b
          Err(err) => return Err(err)
        }
        if !ct_equal_bytes_internal(
            candidate_anchor.last_snapshot_digest.to_bytes(),
            cur_ext.chain_head_sha256.to_bytes(),
          ) ||
          candidate_meta.revocation_count != cur_ext.revocation_count ||
          !ct_equal_bytes_internal(snapshot_bytes, cur_combined) {
          return Err(
            CustodyError::rollback_rejected(
              "file_sink_same_sequence_digest_divergence",
            ),
          )
        }
        same_seq_idempotent = true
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
        let cur_combined_res : Result[Bytes, CustodyError] = Ok(
          self.materialize_combined_snapshot(state),
        ) catch {
          err => Err(err)
        }
        let cur_combined = match cur_combined_res {
          Ok(b) => b
          Err(err) => return Err(err)
        }
        if !ct_equal_bytes_internal(snapshot_bytes, cur_combined) {
          return Err(
            CustodyError::rollback_rejected(
              "file_sink_same_sequence_bytes_divergence",
            ),
          )
        }
        if same_seq_idempotent {
          if state.has_superseded_wal {
            // R1-04 & R1-05: Require a verified sealed `AuthenticatedCompactionProof`
            // matching this exact replacement BEFORE unlinking the superseded WAL.
            let proof = match
              verify_compaction_proof_for_wal_cleanup(
                compaction_proof_opt,
                candidate_anchor,
                candidate_meta,
                snapshot_bytes,
                true,
              ) {
              Ok(p) => p
              Err(err) => return Err(err)
            }
            match
              self.unlink_superseded_wal_with_proof(
                proof,
                candidate_anchor,
                candidate_meta,
                snapshot_bytes,
                true,
                "superseded_wal_unlink_failed",
              ) {
              Ok(_) => {
                let cleaned_state : VerifiedDiskState = {
                  ..state,
                  wal_byte_len: 0L,
                  has_superseded_wal: false,
                }
                self.refresh_cache_stats(Some(cleaned_state))
              }
              Err(err) => return Err(err)
            }
          }
          self.last_accepted_anchor = Some(candidate_anchor)
          return Ok(())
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

  let ext_anchor : ExternalRollbackAnchor = {
    lineage_id: candidate_anchor.lineage_id,
    seq_no: candidate_anchor.high_water_seq,
    chain_head_sha256: candidate_anchor.last_snapshot_digest,
    revocation_count: candidate_meta.revocation_count,
  }
  let anchor_bytes = format_external_anchor_v1(ext_anchor)

  // Fast anchor-heal path when exact journal+WAL state is already committed on disk
  // and only `.anchor` was behind (e.g., crash recovery before `.anchor` rename).
  match prev_state_opt {
    Some(prev_st) if sequence == prev_st.tip_anchor.high_water_seq &&
      ct_equal_bytes_internal(
        candidate_anchor.last_snapshot_digest.to_bytes(),
        prev_st.tip_anchor.last_snapshot_digest.to_bytes(),
      ) => {
      // R1-04: Validate sealed `AuthenticatedCompactionProof` BEFORE touching disk
      // whenever healing this replacement would unlink a superseded WAL.
      let verified_heal_proof : AuthenticatedCompactionProof? = if prev_st.has_superseded_wal {
        match
          verify_compaction_proof_for_wal_cleanup(
            compaction_proof_opt,
            candidate_anchor,
            candidate_meta,
            snapshot_bytes,
            true,
          ) {
          Ok(p) => Some(p)
          Err(err) => return Err(err)
        }
      } else {
        None
      }
      let awrite_res : Result[Unit, CustodyError] = try {
        native_atomic_write_at(
          self.lock_fd,
          self.lock_file_path_bytes,
          self.dir_path_bytes,
          self.anchor_rel_bytes,
          self.anchor_file_path_bytes,
          true,
          self.anchor_dir_bytes,
          self.anchor_file_path,
          anchor_bytes,
        )
        Ok(())
      } catch {
        err => Err(err)
      }
      match awrite_res {
        Err(_) => {
          self.fenced_reason = Some("anchor_commit_failed_after_journal_rename")
          self.invalidate_cache_and_close_wal()
          return Err(
            CustodyError::sink_failure(
              "ambiguous_anchor_commit_failed_after_journal_rename:" +
              self.anchor_file_path,
            ),
          )
        }
        Ok(_) => ()
      }
      match verified_heal_proof {
        Some(proof) =>
          match
            self.unlink_superseded_wal_with_proof(
              proof,
              candidate_anchor,
              candidate_meta,
              snapshot_bytes,
              true,
              "superseded_wal_unlink_failed",
            ) {
            Ok(_) => ()
            Err(err) => return Err(err)
          }
        None => ()
      }
      let healed_state : VerifiedDiskState = {
        ..prev_st,
        external_anchor: ext_anchor,
        effective_anchor: candidate_anchor,
        wal_byte_len: if prev_st.has_superseded_wal { 0L } else { prev_st.wal_byte_len },
        has_superseded_wal: false,
      }
      self.refresh_cache_stats(Some(healed_state))
      self.last_accepted_anchor = Some(candidate_anchor)
      return Ok(())
    }
    _ => ()
  }

  if wal_part.length() > 0 {
    // R1-04: When persisting a full base + WAL bundle would retire or overwrite an
    // existing or superseded `wal.v3`, require a verified package-private sealed
    // `AuthenticatedCompactionProof` BEFORE modifying `journal.v3`, `wal.v3`, or
    // `.anchor` so unverified public full-bundle replacements preserve the existing
    // `wal.v3` byte-for-byte.
    if existing_wal_on_disk {
      match
        verify_compaction_proof_for_wal_cleanup(
          compaction_proof_opt,
          candidate_anchor,
          candidate_meta,
          snapshot_bytes,
          false,
        ) {
        Ok(_) => ()
        Err(err) => return Err(err)
      }
    }
    // Full base + WAL bundle write
    let (base_meta, base_sha) = match extract_v3_base_meta_with_sha(base_part) {
      Some(p) => p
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
    let container = format_journal_file_v3(base_meta.anchor, base_part)
    let jwrite_res : Result[Unit, CustodyError] = try {
      native_atomic_write_at(
        self.lock_fd,
        self.lock_file_path_bytes,
        self.dir_path_bytes,
        self.journal_rel_bytes,
        self.journal_file_path_bytes,
        false,
        self.anchor_dir_bytes,
        self.journal_file_path,
        container,
      )
      Ok(())
    } catch {
      err => Err(err)
    }
    match jwrite_res {
      Err(err) => {
        if is_ambiguous_commit_error(err) {
          self.fenced_reason = Some("journal_post_rename_sync_failed")
        }
        self.invalidate_cache_and_close_wal()
        return Err(err)
      }
      Ok(_) => ()
    }
    if self.wal_fd >= 0 {
      let _ = ffi_custody_wal_close(self.wal_fd)
      self.wal_fd = -1
    }
    let wwrite_res : Result[Unit, CustodyError] = try {
      native_atomic_write_at(
        self.lock_fd,
        self.lock_file_path_bytes,
        self.dir_path_bytes,
        self.wal_rel_bytes,
        self.wal_file_path_bytes,
        false,
        self.anchor_dir_bytes,
        self.wal_file_path,
        wal_part,
      )
      Ok(())
    } catch {
      err => Err(err)
    }
    match wwrite_res {
      Err(_) => {
        self.fenced_reason = Some("wal_commit_failed_after_journal_rename")
        self.invalidate_cache_and_close_wal()
        return Err(
          CustodyError::sink_failure(
            "ambiguous_wal_commit_failed_after_journal_rename:" +
            self.wal_file_path,
          ),
        )
      }
      Ok(_) => ()
    }
    let awrite_res : Result[Unit, CustodyError] = try {
      native_atomic_write_at(
        self.lock_fd,
        self.lock_file_path_bytes,
        self.dir_path_bytes,
        self.anchor_rel_bytes,
        self.anchor_file_path_bytes,
        true,
        self.anchor_dir_bytes,
        self.anchor_file_path,
        anchor_bytes,
      )
      Ok(())
    } catch {
      err => Err(err)
    }
    match awrite_res {
      Err(_) => {
        self.fenced_reason = Some("anchor_commit_failed_after_journal_rename")
        self.invalidate_cache_and_close_wal()
        return Err(
          CustodyError::sink_failure(
            "ambiguous_anchor_commit_failed_after_journal_rename:" +
            self.anchor_file_path,
          ),
        )
      }
      Ok(_) => ()
    }
    let tip_sha = base_sha.clone()
    tip_sha.update_bytes(wal_part)
    let mut wcnt = 0
    let mut off = 0
    while off < wal_part.length() {
      let rec_opt : Result[ParsedWalRecord, CustodyError] = Ok(
        parse_and_verify_wal_record_at(wal_part, off),
      ) catch {
        err => Err(err)
      }
      match rec_opt {
        Ok(r) => {
          off = off + r.total_len
          wcnt = wcnt + 1
        }
        Err(_) => break
      }
    }
    let next_state : VerifiedDiskState = {
      external_anchor: ext_anchor,
      effective_anchor: candidate_anchor,
      tip_anchor: candidate_anchor,
      tip_revocation_count: candidate_meta.revocation_count,
      base_snapshot_bytes: base_part,
      tip_sha_state: tip_sha,
      wal_record_count: wcnt,
      wal_byte_len: wal_part.length().to_int64(),
      has_superseded_wal: false,
    }
    self.refresh_cache_stats(Some(next_state))
    self.last_accepted_anchor = Some(candidate_anchor)
    self.wal_session_dirty = false
    return Ok(())
  }

  // R1-04: When persisting a base snapshot would replace and unlink an existing or
  // superseded `wal.v3`, validate the sealed `AuthenticatedCompactionProof` BEFORE
  // modifying `journal.v3`, `.anchor`, or `wal.v3` so unverified replacements preserve
  // the existing WAL byte-for-byte.
  let verified_checkpoint_proof : AuthenticatedCompactionProof? = if existing_wal_on_disk {
    match
      verify_compaction_proof_for_wal_cleanup(
        compaction_proof_opt,
        candidate_anchor,
        candidate_meta,
        snapshot_bytes,
        false,
      ) {
      Ok(p) => Some(p)
      Err(err) => return Err(err)
    }
  } else {
    None
  }
  let container = format_journal_file_v3(candidate_anchor, snapshot_bytes)
  let jwrite_res : Result[Unit, CustodyError] = try {
    native_atomic_write_at(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.dir_path_bytes,
      self.journal_rel_bytes,
      self.journal_file_path_bytes,
      false,
      self.anchor_dir_bytes,
      self.journal_file_path,
      container,
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match jwrite_res {
    Err(err) => {
      if is_ambiguous_commit_error(err) {
        self.fenced_reason = Some("journal_post_rename_sync_failed")
        self.invalidate_cache_and_close_wal()
      }
      return Err(err)
    }
    Ok(_) => ()
  }
  let awrite_res : Result[Unit, CustodyError] = try {
    native_atomic_write_at(
      self.lock_fd,
      self.lock_file_path_bytes,
      self.dir_path_bytes,
      self.anchor_rel_bytes,
      self.anchor_file_path_bytes,
      true,
      self.anchor_dir_bytes,
      self.anchor_file_path,
      anchor_bytes,
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match awrite_res {
    Err(_) => {
      self.fenced_reason = Some("anchor_commit_failed_after_journal_rename")
      self.invalidate_cache_and_close_wal()
      return Err(
        CustodyError::sink_failure(
          "ambiguous_anchor_commit_failed_after_journal_rename:" +
          self.anchor_file_path,
        ),
      )
    }
    Ok(_) => ()
  }
  match verified_checkpoint_proof {
    Some(proof) =>
      match
        self.unlink_superseded_wal_with_proof(
          proof,
          candidate_anchor,
          candidate_meta,
          snapshot_bytes,
          false,
          "checkpoint_wal_unlink_failed",
        ) {
        Ok(_) => ()
        Err(err) => return Err(err)
      }
    None => ()
  }
  let base_sha = match candidate_base_sha {
    Some(s) => s
    None => Sha256StreamState::from_bytes(snapshot_bytes)
  }
  let next_state : VerifiedDiskState = {
    external_anchor: ext_anchor,
    effective_anchor: candidate_anchor,
    tip_anchor: candidate_anchor,
    tip_revocation_count: candidate_meta.revocation_count,
    base_snapshot_bytes: snapshot_bytes,
    tip_sha_state: base_sha,
    wal_record_count: 0,
    wal_byte_len: 0L,
    has_superseded_wal: false,
  }
  self.refresh_cache_stats(Some(next_state))
  self.last_accepted_anchor = Some(candidate_anchor)
  self.wal_session_dirty = false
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
