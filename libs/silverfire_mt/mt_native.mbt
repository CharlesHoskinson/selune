///|
/// Native isolated-heap `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)` +
/// `execveat` multicore worker pool (`target = native`).
/// Uses nonblocking `AF_UNIX` `SOCK_STREAM` socketpairs, `poll()` with absolute
/// `CLOCK_MONOTONIC` deadlines, dynamic chunk leasing, poison-initialized slot
/// merging, pidfd-only `pidfd_send_signal` termination, and confirmed
/// `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)` + `PIDFD_GET_INFO` exit
/// verification on teardown or fault (`SFC-015`, `SFC-016`, `SFC-031`, `SFC-038`).

///|
extern "c" fn ffi_sfmt_monotonic_ms() -> Int64 = "sfmt_monotonic_ms"

///|
extern "c" fn ffi_sfmt_monotonic_us() -> Int64 = "sfmt_monotonic_us"

///|
extern "c" fn ffi_sfmt_worker_bootstrap(expected_ppid : Int) -> Int = "sfmt_worker_bootstrap"

///|
#borrow(path_bytes)
extern "c" fn ffi_sfmt_open_exec_fd(
  path_bytes : Bytes,
  path_len : Int,
) -> Int = "sfmt_open_exec_fd"

///|
#borrow(out_buf)
extern "c" fn ffi_sfmt_read_fd_chunk(
  fd : Int,
  offset : Int64,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "sfmt_read_fd_chunk"

///|
#borrow(bin_path, out_fd, out_pid, out_pidfd)
extern "c" fn ffi_sfmt_spawn_worker_fd_with_deadline(
  exec_fd : Int,
  bin_path : Bytes,
  bin_len : Int,
  worker_id : Int,
  pgid_hint : Int,
  exec_timeout_ms : Int,
  out_fd : FixedArray[Int],
  out_pid : FixedArray[Int],
  out_pidfd : FixedArray[Int],
) -> Int = "sfmt_spawn_worker_fd_with_deadline"

///|
#borrow(bin_path, out_fd, out_pid, out_pidfd)
extern "c" fn ffi_sfmt_spawn_worker_fd_test_launch_stall(
  exec_fd : Int,
  bin_path : Bytes,
  bin_len : Int,
  worker_id : Int,
  pgid_hint : Int,
  exec_timeout_ms : Int,
  pre_exec_delay_ms : Int,
  launch_reap_flags : Int,
  out_fd : FixedArray[Int],
  out_pid : FixedArray[Int],
  out_pidfd : FixedArray[Int],
) -> Int = "sfmt_spawn_worker_fd_test_launch_stall"

///|
#borrow(out_reaped, out_still_running, out_ownership_lost)
extern "c" fn ffi_sfmt_reap_quarantined_spawn_pidfds_detailed(
  grace_ms : Int,
  flags : Int,
  out_reaped : FixedArray[Int],
  out_still_running : FixedArray[Int],
  out_ownership_lost : FixedArray[Int],
) -> Int = "sfmt_reap_quarantined_spawn_pidfds_detailed"

///|
extern "c" fn ffi_sfmt_quarantined_spawn_pidfd_count() -> Int = "sfmt_quarantined_spawn_pidfd_count"

///|
extern "c" fn ffi_sfmt_last_spawn_failure_class() -> Int = "sfmt_last_spawn_failure_class"

///|
#borrow(fds, want_mask, revents_out)
extern "c" fn ffi_sfmt_poll_fds(
  fds : FixedArray[Int],
  want_mask : FixedArray[Int],
  revents_out : FixedArray[Int],
  count : Int,
  abs_deadline_ms : Int64,
) -> Int = "sfmt_poll_fds"

///|
extern "c" fn ffi_sfmt_worker_wait_fd(fd : Int, want_mask : Int) -> Int = "sfmt_worker_wait_fd"

///|
#borrow(buf)
extern "c" fn ffi_sfmt_nb_write(
  fd : Int,
  buf : Bytes,
  cap : Int,
  off : Int,
  len : Int,
) -> Int = "sfmt_nb_write"

///|
#borrow(buf)
extern "c" fn ffi_sfmt_nb_write_fixed(
  fd : Int,
  buf : FixedArray[Byte],
  cap : Int,
  off : Int,
  len : Int,
) -> Int = "sfmt_nb_write"

///|
#borrow(hdr)
extern "c" fn ffi_sfmt_validate_ipc_header_raw(
  hdr : FixedArray[Byte],
  len : Int,
  max_frame_bytes : UInt,
) -> Int = "sfmt_validate_ipc_header_raw"

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_ecdsa_k1_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  profile : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_ecdsa_k1_chunk"

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_ecdsa_p256_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_ecdsa_p256_chunk"

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_bip340_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  flags : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_bip340_chunk"

///|
#borrow(buf)
extern "c" fn ffi_sfmt_nb_read(
  fd : Int,
  buf : FixedArray[Byte],
  cap : Int,
  off : Int,
  len : Int,
) -> Int = "sfmt_nb_read"

///|
extern "c" fn ffi_sfmt_close_fd(fd : Int) -> Int = "sfmt_close_fd"

///|
extern "c" fn ffi_sfmt_validate_owned_liveness_fd(fd : Int) -> Int = "sfmt_validate_owned_liveness_fd"

///|
const SFMT_REAP_CONFIRMED_EXITED : Int = 1

///|
const SFMT_REAP_RETRYABLE_STILL_RUNNING : Int = 2

///|
const SFMT_REAP_OWNERSHIP_LOST : Int = 3

///|
const SFMT_REAP_FLAG_ALLOW_SIGKILL : Int = 1

///|
const SFMT_SPAWN_FAIL_TIMEOUT : Int = 8

///|
const SFMT_MAX_POLL_FDS : Int = 64

///|
/// Package-private whitebox test hooks for deterministic pre-exec stall and
/// graceful-only launch-cleanup quarantine coverage through `MtPool::open`.
/// Always `0` and `SFMT_REAP_FLAG_ALLOW_SIGKILL` in production calls.
let wb_test_pre_exec_delay_ms : Ref[Int] = { val: 0 }

///|
let wb_test_launch_reap_flags : Ref[Int] = { val: SFMT_REAP_FLAG_ALLOW_SIGKILL }

///|
#borrow(pidfds, out_disposition)
extern "c" fn ffi_sfmt_kill_and_reap_pidfds_tracked(
  pidfds : FixedArray[Int],
  count : Int,
  grace_ms : Int,
  flags : Int,
  out_disposition : FixedArray[Int],
) -> Int = "sfmt_kill_and_reap_pidfds_tracked"

///|
/// Monotonic clock in milliseconds (native `CLOCK_MONOTONIC`).
pub fn monotonic_ms() -> Int64 {
  ffi_sfmt_monotonic_ms()
}

///|
/// Monotonic clock in microseconds (native `CLOCK_MONOTONIC`).
pub fn monotonic_us() -> Int64 {
  ffi_sfmt_monotonic_us()
}

///|
/// Worker process bootstrap (`getppid` parent-process orphan check,
/// `RLIMIT_CORE=0`, `SIGPIPE=IGN`; lifetime bound to socketpair EOF so exiting
/// a spawning thread in a multithreaded host does not kill live workers).
/// Returns worker PID.
pub fn worker_bootstrap(expected_ppid : Int) -> Int {
  ffi_sfmt_worker_bootstrap(expected_ppid)
}

///|
/// Stream-compute the live SHA-256 digest of an already-opened executable FD.
/// Eliminates intra-hash path TOCTOU and pairs with `sfmt_spawn_worker_fd`.
fn sfmt_fd_sha256(fd : Int, label : String) -> Result[Bytes, MtBatchError] {
  let hasher = @crypto_codec.Sha256Hasher::new()
  let buf : FixedArray[Byte] = FixedArray::make(65536, b'\x00')
  let mut offset : Int64 = 0L
  while true {
    let n = ffi_sfmt_read_fd_chunk(fd, offset, buf, 65536)
    if n < 0 {
      return Err(
        SpawnFailed("failed to hash executable \{label} (rc=\{n})"),
      )
    }
    if n == 0 {
      break
    }
    hasher.update(fixed_slice_to_bytes(buf, n))
    offset = offset + n.to_int64()
  }
  if offset <= 0L {
    return Err(SpawnFailed("executable \{label} is empty"))
  }
  Ok(hasher.finalize_bytes())
}

///|
/// Compute the live SHA-256 digest of an absolute executable path (e.g. `selune_mcw`
/// or `/proc/self/exe`) by opening its FD once (`O_RDONLY | O_CLOEXEC`) and
/// streaming its exact bytes. Fails closed if invalid, non-executable, unreadable, or empty.
pub fn sfmt_file_sha256(path : String) -> Result[Bytes, MtBatchError] {
  let path_bytes = @crypto_codec.utf8_encode_strict(path) catch {
    _ => return Err(InvalidConfig("executable path is not valid UTF-8"))
  }
  if path_bytes.length() <= 1 || path_bytes[0] != b'/' {
    return Err(InvalidConfig("executable path must be absolute"))
  }
  let fd = ffi_sfmt_open_exec_fd(path_bytes, path_bytes.length())
  if fd < 0 {
    return Err(
      SpawnFailed("failed to open executable \{path} for hashing (rc=\{fd})"),
    )
  }
  let res = sfmt_fd_sha256(fd, path)
  let _ = ffi_sfmt_close_fd(fd)
  res
}

///|
/// Compute the live SHA-256 digest of the currently executing worker binary
/// via `/proc/self/exe`.
pub fn sfmt_self_exe_sha256() -> Result[Bytes, MtBatchError] {
  sfmt_file_sha256("/proc/self/exe")
}

///|
/// Blocking-with-poll+EINTR write of an entire frame buffer on a nonblocking FD.
pub fn worker_write_all(fd : Int, data : Bytes) -> Result[Unit, MtBatchError] {
  let mut off = 0
  let total = data.length()
  while off < total {
    let n = ffi_sfmt_nb_write(fd, data, total, off, total - off)
    if n > 0 {
      off = off + n
    } else if n == 0 {
      let rev = ffi_sfmt_worker_wait_fd(fd, 2)
      if rev < 0 {
        return Err(ProtocolError("worker poll write failed (rc=\{rev})"))
      }
      if (rev & 4) != 0 && (rev & 2) == 0 {
        return Err(ProtocolError("worker peer closed during write"))
      }
    } else {
      return Err(ProtocolError("worker write error"))
    }
  }
  Ok(())
}

///|
fn worker_read_exact(
  fd : Int,
  buf : FixedArray[Byte],
  len : Int,
) -> Result[Bool, MtBatchError] {
  let mut off = 0
  let cap = buf.length()
  while off < len {
    let n = ffi_sfmt_nb_read(fd, buf, cap, off, len - off)
    if n > 0 {
      off = off + n
    } else if n == 0 {
      let rev = ffi_sfmt_worker_wait_fd(fd, 1)
      if rev < 0 {
        return Err(ProtocolError("worker poll read failed (rc=\{rev})"))
      }
      if (rev & 4) != 0 && (rev & 1) == 0 {
        if off == 0 {
          return Ok(false)
        }
        return Err(ProtocolError("truncated frame on peer hangup"))
      }
    } else if n == -2 {
      if off == 0 {
        return Ok(false)
      }
      return Err(ProtocolError("truncated frame before EOF"))
    } else {
      return Err(ProtocolError("worker read error"))
    }
  }
  Ok(true)
}

///|
/// Read one complete SFMT frame on the worker FD. Returns `Ok(None)` on clean EOF.
pub fn worker_read_frame(fd : Int) -> Result[SfmtFrame?, MtBatchError] {
  let hdr_buf : FixedArray[Byte] = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  match worker_read_exact(fd, hdr_buf, SFMT_HEADER_BYTES) {
    Err(e) => return Err(e)
    Ok(false) => return Ok(None)
    Ok(true) => ()
  }
  let hdr = match decode_header_from_fixed(hdr_buf, SFMT_HEADER_BYTES) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let body_buf : FixedArray[Byte] = FixedArray::make(hdr.payload_len, b'\x00')
  if hdr.payload_len > 0 {
    match worker_read_exact(fd, body_buf, hdr.payload_len) {
      Err(e) => return Err(e)
      Ok(false) => return Err(ProtocolError("EOF inside SFMT payload"))
      Ok(true) => ()
    }
  }
  Ok(Some({ header: hdr, payload: Bytes::from_array(body_buf) }))
}

///|
fn fixed_slice_to_bytes(buf : FixedArray[Byte], len : Int) -> Bytes {
  if len <= 0 {
    return b""
  }
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  buf.blit_to(out, len=len)
  out.unsafe_reinterpret_as_bytes()
}

///|
fn read_u16_le_fixed(b : FixedArray[Byte], off : Int) -> Int {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn read_u32_le_fixed(b : FixedArray[Byte], off : Int) -> UInt {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
fn read_u64_le_fixed(b : FixedArray[Byte], off : Int) -> UInt64 {
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = acc | (b[off + i].to_uint64() << (i * 8))
  }
  acc
}

///|
fn slice_fixed_to_bytes(b : FixedArray[Byte], start : Int, len : Int) -> Bytes {
  if start < 0 || len <= 0 || start > b.length() || len > b.length() - start {
    return b""
  }
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  b.blit_to(out, len=len, src_offset=start, dst_offset=0)
  out.unsafe_reinterpret_as_bytes()
}

///|
fn is_valid_ascii_at(b : FixedArray[Byte], pos : Int) -> Bool {
  b[pos] == b'v' &&
  b[pos + 1] == b'a' &&
  b[pos + 2] == b'l' &&
  b[pos + 3] == b'i' &&
  b[pos + 4] == b'd'
}

///|
fn map_batch_status_to_verdict(op : MtOpKind, status : Int) -> (Int, Bytes) {
  if status == VERDICT_OK {
    return (VERDICT_OK, k_interned_valid_bytes)
  }
  if status == VERDICT_INVALID_ITEM {
    return (VERDICT_INVALID_ITEM, b"malformed_verify_item")
  }
  match op {
    EcdsaSecp256k1Cip49 =>
      if status == VERDICT_MALFORMED_CRYPTO {
        (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
      } else {
        (VERDICT_INVALID_SIG, b"cip49_invalid")
      }
    EcdsaSecp256k1Der =>
      if status == VERDICT_MALFORMED_CRYPTO {
        (VERDICT_MALFORMED_CRYPTO, b"secp256k1_der_malformed")
      } else {
        (VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
      }
    EcdsaP256Der =>
      if status == VERDICT_MALFORMED_CRYPTO {
        (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
      } else {
        (VERDICT_INVALID_SIG, b"p256_der_invalid")
      }
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      if status == VERDICT_MALFORMED_CRYPTO {
        (VERDICT_MALFORMED_CRYPTO, b"bip340_malformed")
      } else {
        (VERDICT_INVALID_SIG, b"bip340_invalid")
      }
    _ => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
  }
}

///|
fn decode_header_from_fixed(
  raw : FixedArray[Byte],
  len : Int,
) -> Result[SfmtHeader, MtBatchError] {
  if len < SFMT_HEADER_BYTES || raw.length() < SFMT_HEADER_BYTES {
    return Err(ProtocolError("truncated SFMT header"))
  }
  // B-06 & R1-28: Invoke the CBMC-verified C11 wire-header bounds validator directly
  // on the live native frame-read path before parsing header fields.
  if ffi_sfmt_validate_ipc_header_raw(
      raw,
      len,
      MAX_FRAME_BYTES.reinterpret_as_uint(),
    ) !=
    0 {
    return Err(ProtocolError("SFMT C11 wire header bounds check failed"))
  }
  let magic = read_u32_le_fixed(raw, 0)
  if magic != SFMT_MAGIC {
    return Err(ProtocolError("bad SFMT magic"))
  }
  let version = read_u16_le_fixed(raw, 4)
  if version != SFMT_VERSION {
    return Err(ProtocolError("unsupported SFMT version"))
  }
  let msg_type = read_u16_le_fixed(raw, 6)
  if !is_valid_msg_type(msg_type) {
    return Err(ProtocolError("unknown SFMT msg_type"))
  }
  let epoch = read_u64_le_fixed(raw, 8)
  let op_kind = read_u32_le_fixed(raw, 16)
  if msg_type == MSG_CHUNK_REQ || msg_type == MSG_CHUNK_RESP {
    match MtOpKind::from_wire_tag(op_kind) {
      None => return Err(ProtocolError("unknown SFMT op_kind"))
      Some(_) => ()
    }
  } else if op_kind != 0U {
    return Err(ProtocolError("nonzero op_kind on SFMT control frame"))
  }
  let start_u = read_u32_le_fixed(raw, 20)
  let count_u = read_u32_le_fixed(raw, 24)
  let plen_u = read_u32_le_fixed(raw, 28)
  if start_u > 0x7FFF_FFFFU ||
    count_u > 0x7FFF_FFFFU ||
    start_u > 0x7FFF_FFFFU - count_u {
    return Err(
      ProtocolError("start_slot + item_count exceeds Int31 bound"),
    )
  }
  if plen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
    return Err(ProtocolError("SFMT payload_len exceeds MAX_FRAME_BYTES"))
  }
  Ok({
    version,
    msg_type,
    epoch,
    op_kind,
    start_slot: start_u.reinterpret_as_int(),
    item_count: count_u.reinterpret_as_int(),
    payload_len: plen_u.reinterpret_as_int(),
  })
}

///|
fn encode_chunk_req_into_fixed(
  buf : FixedArray[Byte],
  epoch : UInt64,
  op_kind : UInt,
  items : Array[Bytes],
  start_slot : Int,
  item_count : Int,
) -> Result[(FixedArray[Byte], Int), MtBatchError] {
  if start_slot < 0 || item_count < 0 || start_slot + item_count > items.length() {
    return Err(ProtocolError("chunk slice out of bounds"))
  }
  let mut plen = 0
  for i = 0; i < item_count; i = i + 1 {
    let ilen = items[start_slot + i].length()
    if ilen > MAX_FRAME_BYTES - plen - 4 {
      return Err(ProtocolError("chunk request exceeds MAX_FRAME_BYTES"))
    }
    plen = plen + 4 + ilen
  }
  let total = SFMT_HEADER_BYTES + plen
  let dst = if buf.length() >= total {
    buf
  } else {
    FixedArray::make(total, b'\x00')
  }
  write_header_into(
    dst,
    MSG_CHUNK_REQ,
    epoch,
    op_kind,
    start_slot,
    item_count,
    plen,
  )
  let mut pos = SFMT_HEADER_BYTES
  for i = 0; i < item_count; i = i + 1 {
    let item = items[start_slot + i]
    let ilen = item.length()
    write_u32_le(dst, pos, ilen.reinterpret_as_uint())
    pos = pos + 4
    if ilen > 0 {
      dst.blit_from_bytes(pos, item, 0, ilen)
      pos = pos + ilen
    }
  }
  Ok((dst, total))
}

///|
fn encode_chunk_resp_pairs_into_fixed(
  buf : FixedArray[Byte],
  epoch : UInt64,
  op_kind : UInt,
  start_slot : Int,
  verdicts : Array[(Int, Bytes)],
) -> Result[(FixedArray[Byte], Int), MtBatchError] {
  if start_slot < 0 {
    return Err(ProtocolError("negative start_slot"))
  }
  let mut plen = 0
  for i = 0; i < verdicts.length(); i = i + 1 {
    let (code, payload) = verdicts[i]
    if code < 0 || code > 255 {
      return Err(ProtocolError("verdict code must fit in u8 (0..=255)"))
    }
    let dlen = payload.length()
    if dlen > MAX_FRAME_BYTES - plen - 5 {
      return Err(ProtocolError("chunk response exceeds MAX_FRAME_BYTES"))
    }
    plen = plen + 5 + dlen
  }
  let total = SFMT_HEADER_BYTES + plen
  let dst = if buf.length() >= total {
    buf
  } else {
    FixedArray::make(total, b'\x00')
  }
  write_header_into(
    dst,
    MSG_CHUNK_RESP,
    epoch,
    op_kind,
    start_slot,
    verdicts.length(),
    plen,
  )
  let mut pos = SFMT_HEADER_BYTES
  for i = 0; i < verdicts.length(); i = i + 1 {
    let (code, payload) = verdicts[i]
    let dlen = payload.length()
    dst[pos] = code.to_byte()
    write_u32_le(dst, pos + 1, dlen.reinterpret_as_uint())
    pos = pos + 5
    if dlen > 0 {
      dst.blit_from_bytes(pos, payload, 0, dlen)
      pos = pos + dlen
    }
  }
  Ok((dst, total))
}

///|
fn decode_chunk_req_from_fixed(
  raw : FixedArray[Byte],
  payload_len : Int,
  expected_count : Int,
) -> Result[Array[Bytes], MtBatchError] {
  if expected_count < 0 ||
    expected_count > MAX_CHUNK_SIZE ||
    payload_len < 0 ||
    payload_len > raw.length() {
    return Err(ProtocolError("invalid chunk item_count"))
  }
  let items : Array[Bytes] = Array(capacity=expected_count)
  let mut pos = 0
  for _i = 0; _i < expected_count; _i = _i + 1 {
    if payload_len - pos < 4 {
      return Err(ProtocolError("truncated chunk item length"))
    }
    let len_u = read_u32_le_fixed(raw, pos)
    pos = pos + 4
    if len_u > (payload_len - pos).reinterpret_as_uint() {
      return Err(ProtocolError("truncated chunk item body"))
    }
    let ilen = len_u.reinterpret_as_int()
    items.push(slice_fixed_to_bytes(raw, pos, ilen))
    pos = pos + ilen
  }
  if pos != payload_len {
    return Err(ProtocolError("trailing bytes in chunk request payload"))
  }
  Ok(items)
}

///|
fn decode_chunk_resp_from_fixed(
  raw : FixedArray[Byte],
  payload_len : Int,
  start_slot : Int,
  expected_count : Int,
) -> Result[Array[MtSlotVerdict], MtBatchError] {
  if start_slot < 0 ||
    expected_count < 0 ||
    expected_count > MAX_CHUNK_SIZE ||
    payload_len < 0 ||
    payload_len > raw.length() {
    return Err(ProtocolError("invalid chunk response range"))
  }
  let out : Array[MtSlotVerdict] = Array(capacity=expected_count)
  let mut pos = 0
  for i = 0; i < expected_count; i = i + 1 {
    if payload_len - pos < 5 {
      return Err(ProtocolError("truncated chunk response entry header"))
    }
    let code = raw[pos].to_int()
    let len_u = read_u32_le_fixed(raw, pos + 1)
    pos = pos + 5
    if len_u > (payload_len - pos).reinterpret_as_uint() {
      return Err(ProtocolError("truncated chunk response detail bytes"))
    }
    let dlen = len_u.reinterpret_as_int()
    let detail = if code == VERDICT_OK &&
      dlen == 5 &&
      is_valid_ascii_at(raw, pos) {
      k_interned_valid_bytes
    } else {
      slice_fixed_to_bytes(raw, pos, dlen)
    }
    pos = pos + dlen
    out.push({ slot: start_slot + i, code, payload: detail })
  }
  if pos != payload_len {
    return Err(ProtocolError("trailing bytes in chunk response payload"))
  }
  Ok(out)
}

///|
fn decode_worker_to_host_from_fixed(
  hdr : SfmtHeader,
  raw : FixedArray[Byte],
  payload_len : Int,
) -> Result[WorkerToHostMsg, MtBatchError] {
  if payload_len != hdr.payload_len || payload_len < 0 || payload_len > raw.length() {
    return Err(ProtocolError("WorkerToHost payload length mismatch"))
  }
  let tag = match WorkerToHostTag::from_wire_code(hdr.msg_type) {
    Some(t) => t
    None =>
      return Err(
        ProtocolError(
          "unexpected or wrong-direction opcode on WorkerToHost channel: \{hdr.msg_type}",
        ),
      )
  }
  match tag {
    Ready => {
      if hdr.payload_len != SFMT_READY_PAYLOAD_BYTES ||
        hdr.item_count != 0 ||
        hdr.start_slot != 0 {
        return Err(ProtocolError("malformed WorkerToHost Ready frame"))
      }
      let payload = slice_fixed_to_bytes(raw, 0, payload_len)
      let ready = match decode_ready_payload(payload) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      Ok(WorkerToHostMsg::Ready(epoch=hdr.epoch, payload=ready))
    }
    ChunkResp => {
      let op = match MtOpKind::from_wire_tag(hdr.op_kind) {
        Some(o) => o
        None =>
          return Err(ProtocolError("unknown op_kind in WorkerToHost ChunkResp"))
      }
      let verdicts = match
        decode_chunk_resp_from_fixed(raw, payload_len, hdr.start_slot, hdr.item_count) {
        Ok(vs) => vs
        Err(e) => return Err(e)
      }
      for i = 0; i < verdicts.length(); i = i + 1 {
        if !is_valid_verdict_code(verdicts[i].code) {
          return Err(
            ProtocolError(
              "unknown verdict code \{verdicts[i].code} in WorkerToHost ChunkResp",
            ),
          )
        }
      }
      Ok(
        WorkerToHostMsg::ChunkResp(
          epoch=hdr.epoch,
          op~,
          start_slot=hdr.start_slot,
          verdicts~,
        ),
      )
    }
    Error => {
      let payload = slice_fixed_to_bytes(raw, 0, payload_len)
      let detail = @crypto_codec.utf8_decode_strict(payload) catch {
        _ => ""
      }
      Ok(WorkerToHostMsg::Error(epoch=hdr.epoch, detail~))
    }
  }
}

///|
/// Blocking-with-poll+EINTR write of a prefix `[0..len)` of a reusable `FixedArray[Byte]`.
fn worker_write_fixed_all(
  fd : Int,
  data : FixedArray[Byte],
  total : Int,
) -> Result[Unit, MtBatchError] {
  let mut off = 0
  let cap = data.length()
  while off < total {
    let n = ffi_sfmt_nb_write_fixed(fd, data, cap, off, total - off)
    if n > 0 {
      off = off + n
    } else if n == 0 {
      let rev = ffi_sfmt_worker_wait_fd(fd, 2)
      if rev < 0 {
        return Err(ProtocolError("worker poll write failed (rc=\{rev})"))
      }
      if (rev & 4) != 0 && (rev & 2) == 0 {
        return Err(ProtocolError("worker peer closed during write"))
      }
    } else {
      return Err(ProtocolError("worker write error"))
    }
  }
  Ok(())
}

///|
let native_chunk_pack_buf : Ref[FixedArray[Byte]] = {
  val: FixedArray::make(32768, b'\x00'),
}

///|
let native_chunk_status_buf : FixedArray[Byte] = FixedArray::make(
  MAX_CHUNK_SIZE,
  b'\x00',
)

///|
fn slice_raw_chunk_item_at(
  raw_buf : FixedArray[Byte],
  payload_len : Int,
  target_idx : Int,
) -> Bytes? {
  let mut pos = 0
  let mut cur = 0
  while cur <= target_idx {
    if payload_len - pos < 4 {
      return None
    }
    let len_u = read_u32_le_fixed(raw_buf, pos)
    pos = pos + 4
    if len_u > (payload_len - pos).reinterpret_as_uint() {
      return None
    }
    let ilen = len_u.reinterpret_as_int()
    if cur == target_idx {
      return Some(slice_fixed_to_bytes(raw_buf, pos, ilen))
    }
    pos = pos + ilen
    cur = cur + 1
  }
  None
}

///|
/// Native verify-only zero-copy chunk evaluator operating directly on raw
/// length-prefixed SFMT chunk request payload bytes (`u32_le(len) || item`).
/// Uses Montgomery batch inversion for ECDSA chunks, unconditionally exact
/// per-index verification (`SFJ_BATCH_FLAG_EXACT_ONLY`) for `Bip340SchnorrVerify`,
/// and opt-in 128-bit OS-CSPRNG randomized GLV Pippenger MSM with automatic exact
/// serial fallback for `Bip340SchnorrBatchProbabilistic`.
fn eval_chunk_crypto_raw(
  op : MtOpKind,
  raw_buf : FixedArray[Byte],
  payload_len : Int,
  item_count : Int,
  flags : Int,
  status_buf : FixedArray[Byte],
) -> Array[(Int, Bytes)]? {
  if item_count < 0 ||
    item_count > MAX_CHUNK_SIZE ||
    payload_len < 0 ||
    payload_len > raw_buf.length() ||
    status_buf.length() < item_count {
    return None
  }
  if item_count == 0 {
    return if payload_len == 0 { Some([]) } else { None }
  }
  let rc = match op {
    EcdsaSecp256k1Cip49 =>
      ffi_sfj_pub_verify_ecdsa_k1_chunk(
        raw_buf, payload_len, item_count, 1, status_buf,
      )
    EcdsaSecp256k1Der =>
      ffi_sfj_pub_verify_ecdsa_k1_chunk(
        raw_buf, payload_len, item_count, 2, status_buf,
      )
    EcdsaP256Der =>
      ffi_sfj_pub_verify_ecdsa_p256_chunk(
        raw_buf, payload_len, item_count, status_buf,
      )
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      ffi_sfj_pub_verify_bip340_chunk(
        raw_buf,
        payload_len,
        item_count,
        effective_bip340_flags(op, flags),
        status_buf,
      )
    _ => return None
  }
  if rc != 0 {
    return None
  }
  let out : Array[(Int, Bytes)] = Array(capacity=item_count)
  for i = 0; i < item_count; i = i + 1 {
    let st = status_buf[i].to_int()
    if st == 254 {
      match slice_raw_chunk_item_at(raw_buf, payload_len, i) {
        Some(item) => out.push(eval_op_item(op, item))
        None => return None
      }
    } else {
      out.push(map_batch_status_to_verdict(op, st))
    }
  }
  Some(out)
}

///|
/// Native target chunked crypto evaluator backing `eval_op_chunk` (`R9`).
/// Reuses `native_chunk_pack_buf` across calls (zero per-chunk alloc once warmed).
fn eval_chunk_crypto_accel(
  op : MtOpKind,
  items : Array[Bytes],
  flags : Int,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  if n > MAX_CHUNK_SIZE {
    let out : Array[(Int, Bytes)] = Array(capacity=n)
    let mut start = 0
    while start < n {
      let rem = n - start
      let cnt = if rem < MAX_CHUNK_SIZE { rem } else { MAX_CHUNK_SIZE }
      let sub : Array[Bytes] = Array(capacity=cnt)
      for j = 0; j < cnt; j = j + 1 {
        sub.push(items[start + j])
      }
      let part = eval_chunk_crypto_accel(op, sub, flags)
      for j = 0; j < part.length(); j = j + 1 {
        out.push(part[j])
      }
      start = start + cnt
    }
    return out
  }
  let mut plen = 0
  for i = 0; i < n; i = i + 1 {
    let ilen = items[i].length()
    if ilen > MAX_FRAME_BYTES - plen - 4 {
      let fallback : Array[(Int, Bytes)] = Array(capacity=n)
      for k = 0; k < n; k = k + 1 {
        fallback.push(eval_op_item(op, items[k]))
      }
      return fallback
    }
    plen = plen + 4 + ilen
  }
  let mut pack = native_chunk_pack_buf.val
  if pack.length() < plen {
    pack = FixedArray::make(plen, b'\x00')
    native_chunk_pack_buf.val = pack
  }
  let mut pos = 0
  for i = 0; i < n; i = i + 1 {
    let item = items[i]
    let ilen = item.length()
    write_u32_le(pack, pos, ilen.reinterpret_as_uint())
    pos = pos + 4
    if ilen > 0 {
      pack.blit_from_bytes(pos, item, 0, ilen)
      pos = pos + ilen
    }
  }
  match eval_chunk_crypto_raw(op, pack, plen, n, flags, native_chunk_status_buf) {
    Some(res) => res
    None => eval_chunk_crypto_portable(op, items)
  }
}

///|
/// Reusable zero-churn worker I/O session for `selune_mcw` (`R9`).
/// Pre-allocates RX header, RX payload, TX response, and status scratch buffers
/// once at worker startup and evaluates ECDSA / BIP-340 chunks directly in-place.
pub struct WorkerIoSession {
  priv rx_hdr : FixedArray[Byte]
  priv mut rx_body : FixedArray[Byte]
  priv mut tx_buf : FixedArray[Byte]
  priv status_buf : FixedArray[Byte]
}

///|
pub fn WorkerIoSession::new() -> WorkerIoSession {
  {
    rx_hdr: FixedArray::make(SFMT_HEADER_BYTES, b'\x00'),
    rx_body: FixedArray::make(32768, b'\x00'),
    tx_buf: FixedArray::make(8192, b'\x00'),
    status_buf: FixedArray::make(MAX_CHUNK_SIZE, b'\x00'),
  }
}

///|
/// Serve one SFMT host frame over `fd` using reusable scratch buffers.
/// Returns `Ok(true)` to continue, `Ok(false)` on clean EOF or `Shutdown`,
/// or `Err((epoch, error))` on protocol/framing failure.
pub fn WorkerIoSession::serve_once(
  self : WorkerIoSession,
  fd : Int,
) -> Result[Bool, (UInt64, MtBatchError)] {
  match worker_read_exact(fd, self.rx_hdr, SFMT_HEADER_BYTES) {
    Err(e) => return Err((0UL, e))
    Ok(false) => return Ok(false)
    Ok(true) => ()
  }
  let hdr = match decode_header_from_fixed(self.rx_hdr, SFMT_HEADER_BYTES) {
    Ok(h) => h
    Err(e) => return Err((0UL, e))
  }
  if hdr.payload_len > self.rx_body.length() {
    self.rx_body = FixedArray::make(hdr.payload_len, b'\x00')
  }
  if hdr.payload_len > 0 {
    match worker_read_exact(fd, self.rx_body, hdr.payload_len) {
      Err(e) => return Err((hdr.epoch, e))
      Ok(false) =>
        return Err((hdr.epoch, ProtocolError("EOF inside SFMT payload")))
      Ok(true) => ()
    }
  }
  let tag = match HostToWorkerTag::from_wire_code(hdr.msg_type) {
    Some(t) => t
    None =>
      return Err(
        (
          hdr.epoch,
          ProtocolError(
            "unexpected or wrong-direction opcode on HostToWorker channel: \{hdr.msg_type}",
          ),
        ),
      )
  }
  match tag {
    Shutdown => {
      if hdr.payload_len != 0 || hdr.item_count != 0 || hdr.start_slot != 0 {
        return Err(
          (hdr.epoch, ProtocolError("malformed HostToWorker Shutdown frame")),
        )
      }
      Ok(false)
    }
    ChunkReq => {
      let op = match MtOpKind::from_wire_tag(hdr.op_kind) {
        Some(o) => o
        None =>
          return Err(
            (hdr.epoch, ProtocolError("unknown op_kind in HostToWorker ChunkReq")),
          )
      }
      if hdr.item_count < 0 || hdr.item_count > MAX_CHUNK_SIZE {
        return Err((hdr.epoch, ProtocolError("invalid chunk item_count")))
      }
      let pairs : Array[(Int, Bytes)] = match op {
        EcdsaSecp256k1Cip49
        | EcdsaSecp256k1Der
        | EcdsaP256Der
        | Bip340SchnorrVerify
        | Bip340SchnorrBatchProbabilistic =>
          match
            eval_chunk_crypto_raw(
              op,
              self.rx_body,
              hdr.payload_len,
              hdr.item_count,
              effective_bip340_flags(op, 0),
              self.status_buf,
            ) {
            Some(res) => res
            None =>
              match
                decode_chunk_req_from_fixed(
                  self.rx_body,
                  hdr.payload_len,
                  hdr.item_count,
                ) {
                Ok(items) => eval_op_chunk(op, items)
                Err(e) => return Err((hdr.epoch, e))
              }
          }
        Sha256 | Ed25519Verify | ConwayUtxoPrecheck =>
          match
            decode_chunk_req_from_fixed(
              self.rx_body,
              hdr.payload_len,
              hdr.item_count,
            ) {
            Ok(items) => eval_op_chunk(op, items)
            Err(e) => return Err((hdr.epoch, e))
          }
      }
      let (tx_dst, tx_len) = match
        encode_chunk_resp_pairs_into_fixed(
          self.tx_buf,
          hdr.epoch,
          op.wire_tag(),
          hdr.start_slot,
          pairs,
        ) {
        Ok(v) => v
        Err(e) => return Err((hdr.epoch, e))
      }
      self.tx_buf = tx_dst
      match worker_write_fixed_all(fd, self.tx_buf, tx_len) {
        Ok(_) => Ok(true)
        Err(e) => Err((hdr.epoch, e))
      }
    }
  }
}

///|
pub struct MtPool {
  priv workers : Int
  priv route : MtExecutionRoute
  priv chunk_size : Int
  priv mut auto_chunk : Bool
  priv deadline_ms : Int
  priv mut open : Bool
  priv mut cancelled : Bool
  priv mut quarantined : Bool
  priv mut ownership_lost : Bool
  priv mut ownership_lost_count : Int
  priv mut epoch : UInt64
  priv mut pgid : Int
  priv mut last_reap_rc : Int
  priv mut verify_ok_policy : WorkerOkVerifyPolicy
  priv fds : FixedArray[Int]
  priv pids : FixedArray[Int]
  priv pidfds : FixedArray[Int]
  priv in_flight : FixedArray[Bool]
  priv inflight_start : FixedArray[Int]
  priv inflight_count : FixedArray[Int]
  priv tx_bufs : Array[FixedArray[Byte]]
  priv tx_lens : FixedArray[Int]
  priv tx_offs : FixedArray[Int]
  priv rx_hdrs : Array[FixedArray[Byte]]
  priv rx_hdr_offs : FixedArray[Int]
  priv rx_parsed : Array[SfmtHeader?]
  priv rx_bodies : Array[FixedArray[Byte]]
  priv rx_body_offs : FixedArray[Int]
  priv want_mask : FixedArray[Int]
  priv revents : FixedArray[Int]
}

///|
/// Module-level startup quarantine holding ONLY stable Linux `pidfd` handles
/// whose disposition was `RETRYABLE_STILL_RUNNING` (`R1-09`). `OWNERSHIP_LOST`
/// slots are NEVER retained here and numeric PIDs are NEVER re-signaled.
let startup_quarantined_pidfds : Array[Int] = []

///|
let startup_ownership_lost_count : Ref[Int] = { val: 0 }

///|
fn count_active_pidfds(pidfds : FixedArray[Int], count : Int) -> Int {
  let mut n = 0
  for i = 0; i < count; i = i + 1 {
    if pidfds[i] >= 0 {
      n = n + 1
    }
  }
  n
}

///|
/// Package-internal helper: inspect whether `pool` is quarantined pending
/// confirmed exit of retained retryable worker `pidfd`s (`R1-09`).
#warnings("-unused_value")
fn MtPool::is_quarantined(self : MtPool) -> Bool {
  self.quarantined
}

///|
/// Package-internal helper: inspect whether `pool` observed terminal
/// `OWNERSHIP_LOST` on one or more worker slots (`R1-09`).
#warnings("-unused_value")
fn MtPool::has_ownership_lost(self : MtPool) -> Bool {
  self.ownership_lost
}

///|
/// Package-internal helper: retry reaping any retained `RETRYABLE_STILL_RUNNING`
/// worker `pidfd`s with SIGKILL escalation and distinguish `CONFIRMED_EXITED`,
/// `RETRYABLE_STILL_RUNNING`, and `OWNERSHIP_LOST` cleanly (`R1-09`).
#warnings("-unused_value")
fn MtPool::retry_reap_and_retire(
  self : MtPool,
  grace_ms : Int,
) -> Result[Int, MtBatchError] {
  teardown_and_reap(self, grace_ms)
  if self.quarantined {
    return Err(
      ProtocolError(
        "unconfirmed worker reap on teardown (RETRYABLE_STILL_RUNNING, rc=\{self.last_reap_rc}); pool remains quarantined with retained pidfds",
      ),
    )
  }
  if self.ownership_lost {
    return Err(
      ProtocolError(
        "worker process OWNERSHIP_LOST on teardown (lost=\{self.ownership_lost_count}, rc=\{self.last_reap_rc}); numeric PIDs were NOT re-signaled",
      ),
    )
  }
  Ok(self.last_reap_rc)
}

///|
/// Package-internal helper: total retained `RETRYABLE_STILL_RUNNING` startup
/// worker `pidfd`s across both MoonBit and C launch-teardown quarantines.
#warnings("-unused_value")
fn startup_quarantine_total_count() -> Int {
  startup_quarantined_pidfds.length() + ffi_sfmt_quarantined_spawn_pidfd_count()
}

///|
/// Unified startup quarantine retry (`R1-09`, `SFC-015`, `SFC-038`):
/// Drains BOTH the C pre-reserved launch-teardown quarantine (`sfmt_reap_quarantined_spawn_pidfds_detailed`)
/// AND MoonBit's `startup_quarantined_pidfds` (chunked by `SFMT_MAX_POLL_FDS`).
/// Transitions `CONFIRMED_EXITED` and `OWNERSHIP_LOST` out of quarantine (never
/// permanently wedging future `MtPool::open` on `OWNERSHIP_LOST`), while
/// blocking pool open whenever ANY `RETRYABLE_STILL_RUNNING` worker `pidfd`
/// remains live in either store.
fn retry_reap_startup_quarantine_with_flags(
  grace_ms : Int,
  flags : Int,
) -> Result[Int, MtBatchError] {
  let c_reaped : FixedArray[Int] = [0]
  let c_still : FixedArray[Int] = [0]
  let c_lost : FixedArray[Int] = [0]
  let c_rc = ffi_sfmt_reap_quarantined_spawn_pidfds_detailed(
    grace_ms, flags, c_reaped, c_still, c_lost,
  )
  let mut reaped_total = c_reaped[0]
  let mut lost_now = c_lost[0]
  let mut last_mbt_rc = 0
  if !startup_quarantined_pidfds.is_empty() {
    let total = startup_quarantined_pidfds.length()
    let remaining : Array[Int] = []
    let mut off = 0
    while off < total {
      let chunk = if total - off > SFMT_MAX_POLL_FDS {
        SFMT_MAX_POLL_FDS
      } else {
        total - off
      }
      let arr : FixedArray[Int] = FixedArray::make(chunk, -1)
      for i = 0; i < chunk; i = i + 1 {
        arr[i] = startup_quarantined_pidfds[off + i]
      }
      let disp : FixedArray[Int] = FixedArray::make(chunk, 0)
      let rc = ffi_sfmt_kill_and_reap_pidfds_tracked(
        arr, chunk, grace_ms, flags, disp,
      )
      last_mbt_rc = rc
      for i = 0; i < chunk; i = i + 1 {
        if disp[i] == SFMT_REAP_RETRYABLE_STILL_RUNNING && arr[i] >= 0 {
          remaining.push(arr[i])
        } else if disp[i] == SFMT_REAP_CONFIRMED_EXITED {
          reaped_total = reaped_total + 1
        } else if disp[i] == SFMT_REAP_OWNERSHIP_LOST {
          lost_now = lost_now + 1
        }
      }
      off = off + chunk
    }
    startup_quarantined_pidfds.clear()
    for pfd in remaining {
      startup_quarantined_pidfds.push(pfd)
    }
  }
  if lost_now > 0 {
    startup_ownership_lost_count.val = startup_ownership_lost_count.val +
      lost_now
  }
  let c_rem = ffi_sfmt_quarantined_spawn_pidfd_count()
  if !startup_quarantined_pidfds.is_empty() || c_rem > 0 || c_still[0] > 0 {
    let total_rem = startup_quarantined_pidfds.length() + c_rem
    return Err(
      SpawnFailed(
        "startup quarantine retains \{total_rem} RETRYABLE_STILL_RUNNING worker pidfd(s) (mbt=\{startup_quarantined_pidfds.length()}, c=\{c_rem}, c_rc=\{c_rc}, mbt_rc=\{last_mbt_rc})",
      ),
    )
  }
  Ok(reaped_total)
}

///|
fn retry_reap_startup_quarantine() -> Result[Int, MtBatchError] {
  retry_reap_startup_quarantine_with_flags(0, SFMT_REAP_FLAG_ALLOW_SIGKILL)
}

///|
fn teardown_and_reap_with_flags(
  pool : MtPool,
  grace_ms : Int,
  flags : Int,
) -> Unit {
  if !pool.open && !pool.quarantined && pool.pgid == 0 {
    return
  }
  for i = 0; i < pool.fds.length(); i = i + 1 {
    if pool.fds[i] >= 0 {
      let _ = ffi_sfmt_close_fd(pool.fds[i])
      pool.fds[i] = -1
    }
  }
  if pool.pidfds.length() > 0 {
    let expected_live = count_active_pidfds(pool.pidfds, pool.pidfds.length())
    if expected_live > 0 {
      let disp : FixedArray[Int] = FixedArray::make(pool.pidfds.length(), 0)
      let reap_rc = ffi_sfmt_kill_and_reap_pidfds_tracked(
        pool.pidfds,
        pool.pidfds.length(),
        grace_ms,
        flags,
        disp,
      )
      // R1-09: Distinguish CONFIRMED_EXITED (1), RETRYABLE_STILL_RUNNING (2),
      // and OWNERSHIP_LOST (3). Retain ONLY live `pidfd`s for retryable slots;
      // NEVER retain or re-signal numeric PIDs after OWNERSHIP_LOST.
      let mut retryable_left = 0
      let mut lost_now = 0
      for i = 0; i < pool.pidfds.length(); i = i + 1 {
        if disp[i] == SFMT_REAP_CONFIRMED_EXITED {
          pool.pids[i] = -1
          pool.pidfds[i] = -1
        } else if disp[i] == SFMT_REAP_OWNERSHIP_LOST {
          pool.pids[i] = -1
          pool.pidfds[i] = -1
          lost_now = lost_now + 1
        } else if disp[i] == SFMT_REAP_RETRYABLE_STILL_RUNNING &&
          pool.pidfds[i] >= 0 {
          retryable_left = retryable_left + 1
        } else {
          pool.pids[i] = -1
          pool.pidfds[i] = -1
          lost_now = lost_now + 1
        }
      }
      if lost_now > 0 {
        pool.ownership_lost = true
        pool.ownership_lost_count = pool.ownership_lost_count + lost_now
      }
      if retryable_left > 0 {
        pool.last_reap_rc = if reap_rc < 0 { reap_rc } else { -11 }
        pool.cancelled = true
        pool.quarantined = true
        pool.open = false
        return
      }
      if lost_now > 0 {
        pool.last_reap_rc = if reap_rc < 0 { reap_rc } else { -10 }
        pool.cancelled = true
        pool.quarantined = false
        pool.pgid = 0
        pool.open = false
        return
      }
      if reap_rc < 0 || reap_rc != expected_live {
        pool.last_reap_rc = if reap_rc < 0 { reap_rc } else { -10 }
        pool.ownership_lost = true
        pool.cancelled = true
        pool.quarantined = false
        pool.pgid = 0
        pool.open = false
        return
      }
      pool.last_reap_rc = reap_rc
    }
  }
  pool.quarantined = false
  pool.pgid = 0
  pool.open = false
}

///|
fn teardown_and_reap(pool : MtPool, grace_ms : Int) -> Unit {
  teardown_and_reap_with_flags(pool, grace_ms, SFMT_REAP_FLAG_ALLOW_SIGKILL)
}

///|
fn close_and_reap_raw_tracked(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  pidfds : FixedArray[Int],
  count : Int,
  grace_ms : Int,
  flags : Int,
) -> (Int, Int, Int) {
  for i = 0; i < count; i = i + 1 {
    if fds[i] >= 0 {
      let _ = ffi_sfmt_close_fd(fds[i])
      fds[i] = -1
    }
  }
  let expected_live = count_active_pidfds(pidfds, count)
  if expected_live == 0 {
    return (0, 0, 0)
  }
  let disp : FixedArray[Int] = FixedArray::make(count, 0)
  let rc = ffi_sfmt_kill_and_reap_pidfds_tracked(
    pidfds,
    count,
    grace_ms,
    flags,
    disp,
  )
  let mut retryable = 0
  let mut ownership_lost = 0
  for i = 0; i < count; i = i + 1 {
    if disp[i] == SFMT_REAP_CONFIRMED_EXITED {
      pids[i] = -1
      pidfds[i] = -1
    } else if disp[i] == SFMT_REAP_OWNERSHIP_LOST {
      pids[i] = -1
      pidfds[i] = -1
      ownership_lost = ownership_lost + 1
    } else if disp[i] == SFMT_REAP_RETRYABLE_STILL_RUNNING && pidfds[i] >= 0 {
      retryable = retryable + 1
    } else {
      pids[i] = -1
      pidfds[i] = -1
      ownership_lost = ownership_lost + 1
    }
  }
  if retryable > 0 {
    return (if rc < 0 { rc } else { -11 }, retryable, ownership_lost)
  }
  if ownership_lost > 0 || rc < 0 || rc != expected_live {
    return (if rc < 0 { rc } else { -10 }, 0, if ownership_lost > 0 { ownership_lost } else { 1 })
  }
  (rc, 0, 0)
}

///|
/// Reap spawned workers on startup failure via stable `pidfd`s (`R1-09`):
///  - `CONFIRMED_EXITED`: returns `primary_err` cleanly with zero leaked FDs.
///  - `RETRYABLE_STILL_RUNNING`: retries once with SIGKILL; if still running, retains
///    ONLY open `pidfd`s in `startup_quarantined_pidfds` (never numeric PIDs) and
///    propagates `SpawnFailed`.
///  - `OWNERSHIP_LOST`: closes `pidfd`, increments `startup_ownership_lost_count`,
///    propagates explicit `SpawnFailed("...OWNERSHIP_LOST...")` for this attempt,
///    and does NOT permanently wedge `startup_quarantined_pidfds`!
fn reap_startup_or_propagate(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  pidfds : FixedArray[Int],
  count : Int,
  grace_ms : Int,
  primary_err : MtBatchError,
) -> MtBatchError {
  let (rc1, rem1, lost1) = close_and_reap_raw_tracked(
    fds,
    pids,
    pidfds,
    count,
    grace_ms,
    SFMT_REAP_FLAG_ALLOW_SIGKILL,
  )
  let c_q = ffi_sfmt_quarantined_spawn_pidfd_count()
  if rc1 >= 0 && rem1 == 0 && lost1 == 0 && c_q == 0 {
    return primary_err
  }
  let mut total_lost = lost1
  let mut final_rc = rc1
  let mut final_rem = rem1
  if rem1 > 0 {
    let (rc2, rem2, lost2) = close_and_reap_raw_tracked(
      fds,
      pids,
      pidfds,
      count,
      0,
      SFMT_REAP_FLAG_ALLOW_SIGKILL,
    )
    total_lost = total_lost + lost2
    final_rc = rc2
    final_rem = rem2
    if rc2 >= 0 && rem2 == 0 && total_lost == 0 && c_q == 0 {
      return primary_err
    }
  }
  if total_lost > 0 {
    startup_ownership_lost_count.val = startup_ownership_lost_count.val +
      total_lost
  }
  for i = 0; i < count; i = i + 1 {
    if pidfds[i] >= 0 {
      startup_quarantined_pidfds.push(pidfds[i])
      pidfds[i] = -1
    }
    pids[i] = -1
  }
  let c_q_final = ffi_sfmt_quarantined_spawn_pidfd_count()
  if final_rem > 0 || c_q_final > 0 {
    return SpawnFailed(
      "startup teardown RETRYABLE_STILL_RUNNING reap (rc=\{final_rc}, retryable=\{final_rem}, ownership_lost=\{total_lost}, quarantined_pidfds=\{startup_quarantined_pidfds.length()}, c_quarantined=\{c_q_final}); cause=\{primary_err}",
    )
  }
  SpawnFailed(
    "startup teardown worker OWNERSHIP_LOST (rc=\{final_rc}, ownership_lost=\{total_lost}); numeric PIDs NOT re-signaled; cause=\{primary_err}",
  )
}

///|
/// Package-internal parallel nonblocking READY handshake across spawned worker
/// FDs under a caller-supplied single absolute `CLOCK_MONOTONIC` startup deadline.
/// Watches already-ready workers for premature `POLLHUP`/`POLLERR`/unsolicited
/// data so a ready-then-dead worker never busy-spins and never yields `Ok(pool)`.
fn run_ready_handshake_on_fds_with_deadline(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  pidfds : FixedArray[Int],
  workers : Int,
  pgid : Int,
  eff_chunk : Int,
  eff_deadline : Int,
  start_ms : Int64,
  abs_deadline_ms : Int64,
  expected_build_digest : Bytes,
  expected_table_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  for w = 0; w < workers; w = w + 1 {
    let vrc = ffi_sfmt_validate_owned_liveness_fd(fds[w])
    if vrc != 0 {
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          workers,
          20,
          SpawnFailed(
            "owned liveness endpoint check failed for worker \{w} (rc=\{vrc})",
          ),
        ),
      )
    }
  }
  if start_ms <= 0L || abs_deadline_ms <= 0L {
    return Err(
      reap_startup_or_propagate(
        fds,
        pids,
        pidfds,
        workers,
        20,
        ProtocolError("invalid CLOCK_MONOTONIC deadline during READY handshake"),
      ),
    )
  }
  let ready_done : FixedArray[Bool] = FixedArray::make(workers, false)
  let hdr_bufs : Array[FixedArray[Byte]] = Array::makei(workers, fn(_i) {
    FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  })
  let hdr_offs : FixedArray[Int] = FixedArray::make(workers, 0)
  let body_bufs : Array[FixedArray[Byte]] = Array::makei(workers, fn(_i) {
    FixedArray::make(SFMT_READY_PAYLOAD_BYTES, b'\x00')
  })
  let body_offs : FixedArray[Int] = FixedArray::make(workers, 0)
  let parsed_hdrs : Array[SfmtHeader?] = Array::make(workers, None)
  let want_mask : FixedArray[Int] = FixedArray::make(workers, 1)
  let revents : FixedArray[Int] = FixedArray::make(workers, 0)
  let mut ready_count = 0

  while ready_count < workers {
    let now = ffi_sfmt_monotonic_ms()
    if now <= 0L {
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          workers,
          20,
          ProtocolError("CLOCK_MONOTONIC failed during READY handshake"),
        ),
      )
    }
    if now >= abs_deadline_ms {
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          workers,
          20,
          DeadlineExceeded((now - start_ms).to_int()),
        ),
      )
    }
    // Always watch POLLIN/POLLHUP/POLLERR on ALL workers (including already-ready
    // workers) so a ready-then-dead worker is detected immediately without busy-spin.
    for w = 0; w < workers; w = w + 1 {
      want_mask[w] = 1
    }
    let prc = ffi_sfmt_poll_fds(fds, want_mask, revents, workers, abs_deadline_ms)
    if prc == 0 {
      let end_ms = ffi_sfmt_monotonic_ms()
      let elapsed = if end_ms > start_ms {
        (end_ms - start_ms).to_int()
      } else {
        eff_deadline
      }
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          workers,
          20,
          DeadlineExceeded(elapsed),
        ),
      )
    }
    if prc < 0 {
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          workers,
          20,
          ProtocolError("poll error during READY handshake (rc=\{prc})"),
        ),
      )
    }
    for w = 0; w < workers; w = w + 1 {
      let rev = revents[w]
      if ready_done[w] {
        // Ready worker died or sent unsolicited traffic before handshake finished.
        if (rev & (1 | 4)) != 0 {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              WorkerLost(w, 0, 0),
            ),
          )
        }
        continue
      }
      if (rev & (1 | 4)) == 0 {
        continue
      }
      // Drain header bytes.
      while hdr_offs[w] < SFMT_HEADER_BYTES {
        let n = ffi_sfmt_nb_read(
          fds[w],
          hdr_bufs[w],
          hdr_bufs[w].length(),
          hdr_offs[w],
          SFMT_HEADER_BYTES - hdr_offs[w],
        )
        if n > 0 {
          hdr_offs[w] = hdr_offs[w] + n
        } else if n == 0 {
          break
        } else {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              WorkerLost(w, 0, 0),
            ),
          )
        }
      }
      if hdr_offs[w] < SFMT_HEADER_BYTES {
        if (rev & 4) != 0 && (rev & 1) == 0 {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              WorkerLost(w, 0, 0),
            ),
          )
        }
        continue
      }
      let hdr = match parsed_hdrs[w] {
        Some(h) => h
        None =>
          match decode_header_from_fixed(hdr_bufs[w], SFMT_HEADER_BYTES) {
            Err(e) =>
              return Err(
                reap_startup_or_propagate(fds, pids, pidfds, workers, 20, e),
              )
            Ok(h) => {
              if h.msg_type != MSG_READY ||
                h.payload_len != SFMT_READY_PAYLOAD_BYTES {
                return Err(
                  reap_startup_or_propagate(
                    fds,
                    pids,
                    pidfds,
                    workers,
                    20,
                    HandshakeMismatch("worker \{w} sent non-READY handshake"),
                  ),
                )
              }
              parsed_hdrs[w] = Some(h)
              h
            }
          }
      }
      while body_offs[w] < hdr.payload_len {
        let n = ffi_sfmt_nb_read(
          fds[w],
          body_bufs[w],
          body_bufs[w].length(),
          body_offs[w],
          hdr.payload_len - body_offs[w],
        )
        if n > 0 {
          body_offs[w] = body_offs[w] + n
        } else if n == 0 {
          break
        } else {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              WorkerLost(w, 0, 0),
            ),
          )
        }
      }
      if body_offs[w] == hdr.payload_len {
        let ready = match decode_ready_payload(Bytes::from_array(body_bufs[w])) {
          Err(e) =>
            return Err(
              reap_startup_or_propagate(fds, pids, pidfds, workers, 20, e),
            )
          Ok(r) => r
        }
        if ready.worker_id != w || ready.pid != pids[w] {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              HandshakeMismatch(
                "worker \{w} identity mismatch (got wid=\{ready.worker_id} pid=\{ready.pid})",
              ),
            ),
          )
        }
        if ready.build_digest != expected_build_digest {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              HandshakeMismatch("worker \{w} build_digest mismatch"),
            ),
          )
        }
        if ready.table_digest != expected_table_digest {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              HandshakeMismatch("worker \{w} table_digest mismatch"),
            ),
          )
        }
        // Catch worker that died immediately after queuing READY on the same tick.
        if (rev & 4) != 0 {
          return Err(
            reap_startup_or_propagate(
              fds,
              pids,
              pidfds,
              workers,
              20,
              WorkerLost(w, 0, 0),
            ),
          )
        }
        ready_done[w] = true
        ready_count = ready_count + 1
      }
    }
  }

  Ok({
    workers,
    route: IsolatedClone3,
    chunk_size: eff_chunk,
    auto_chunk: false,
    deadline_ms: eff_deadline,
    open: true,
    cancelled: false,
    quarantined: false,
    ownership_lost: false,
    ownership_lost_count: 0,
    epoch: 0UL,
    pgid,
    last_reap_rc: 0,
    verify_ok_policy: TrustWorker,
    fds,
    pids,
    pidfds,
    in_flight: FixedArray::make(workers, false),
    inflight_start: FixedArray::make(workers, 0),
    inflight_count: FixedArray::make(workers, 0),
    tx_bufs: Array::makei(workers, fn(_i) { FixedArray::make(16384, b'\x00') }),
    tx_lens: FixedArray::make(workers, 0),
    tx_offs: FixedArray::make(workers, 0),
    rx_hdrs: Array::makei(workers, fn(_i) {
      FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
    }),
    rx_hdr_offs: FixedArray::make(workers, 0),
    rx_parsed: Array::make(workers, None),
    rx_bodies: Array::makei(workers, fn(_i) { FixedArray::make(4096, b'\x00') }),
    rx_body_offs: FixedArray::make(workers, 0),
    want_mask: FixedArray::make(workers, 0),
    revents: FixedArray::make(workers, 0),
  })
}

///|
/// Package-internal convenience wrapper computing a fresh monotonic deadline
/// for direct whitebox READY handshake tests.
#warnings("-unused_value")
fn run_ready_handshake_on_fds(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  pidfds : FixedArray[Int],
  workers : Int,
  pgid : Int,
  eff_chunk : Int,
  eff_deadline : Int,
  expected_build_digest : Bytes,
  expected_table_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  let start_ms = ffi_sfmt_monotonic_ms()
  if start_ms <= 0L {
    return Err(
      reap_startup_or_propagate(
        fds,
        pids,
        pidfds,
        workers,
        20,
        ProtocolError("CLOCK_MONOTONIC failed during READY handshake"),
      ),
    )
  }
  run_ready_handshake_on_fds_with_deadline(
    fds,
    pids,
    pidfds,
    workers,
    pgid,
    eff_chunk,
    eff_deadline,
    start_ms,
    start_ms + eff_deadline.to_int64(),
    expected_build_digest,
    expected_table_digest,
  )
}

///|
/// Open an isolated-heap worker pool from an already-validated config and
/// expected `(build_digest, table_digest)` pins.
///
/// Finding #20 hardening: opens `cfg.worker_bin` ONCE (`O_RDONLY | O_CLOEXEC`),
/// hashes that opened FD directly in the parent, verifies the parent-computed
/// SHA-256 against `expected_build_digest` (when `require_pin` is true) BEFORE
/// spawning any child, and spawns all `W` workers directly from the pinned FD
/// (`/proc/self/fd/<stage_fd>` on Linux) — eliminating both hash/exec path TOCTOU
/// and worker self-attestation spoofing!
fn open_pool_with_expected_digests(
  cfg : MtBatchConfig,
  expected_build_digest : Bytes,
  expected_table_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  open_pool_internal(cfg, Some(expected_build_digest), expected_table_digest)
}

///|
fn open_pool_internal(
  cfg : MtBatchConfig,
  pinned_build_digest : Bytes?,
  expected_table_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  let (workers, eff_chunk, eff_deadline) = match
    validate_batch_config(cfg, true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if workers == 1 {
    return Ok({
      workers: 1,
      route: Serial,
      chunk_size: eff_chunk,
      auto_chunk: cfg.chunk_size == 0,
      deadline_ms: eff_deadline,
      open: true,
      cancelled: false,
      quarantined: false,
      ownership_lost: false,
      ownership_lost_count: 0,
      epoch: 0UL,
      pgid: 0,
      last_reap_rc: 0,
      verify_ok_policy: TrustWorker,
      fds: [],
      pids: [],
      pidfds: [],
      in_flight: [],
      inflight_start: [],
      inflight_count: [],
      tx_bufs: [],
      tx_lens: [],
      tx_offs: [],
      rx_hdrs: [],
      rx_hdr_offs: [],
      rx_parsed: [],
      rx_bodies: [],
      rx_body_offs: [],
      want_mask: [],
      revents: [],
    })
  }
  // Single absolute CLOCK_MONOTONIC startup deadline covering quarantine check,
  // binary open/hash, all worker spawns, liveness checks, and READY handshakes.
  let startup_start_ms = ffi_sfmt_monotonic_ms()
  if startup_start_ms <= 0L {
    return Err(ProtocolError("CLOCK_MONOTONIC failed at pool startup"))
  }
  let startup_abs_deadline_ms = startup_start_ms + eff_deadline.to_int64()

  // R1-09: Refuse pool creation while prior unconfirmed startup pidfds remain
  // quarantined in either MoonBit or C launch-teardown quarantine.
  match retry_reap_startup_quarantine() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let post_q_now = ffi_sfmt_monotonic_ms()
  if post_q_now <= 0L {
    return Err(ProtocolError("CLOCK_MONOTONIC failed after quarantine check"))
  }
  if post_q_now >= startup_abs_deadline_ms {
    let elapsed = if post_q_now > startup_start_ms {
      (post_q_now - startup_start_ms).to_int()
    } else {
      eff_deadline
    }
    return Err(DeadlineExceeded(elapsed))
  }

  let bin_bytes = @crypto_codec.utf8_encode_strict(cfg.worker_bin) catch {
    _ => return Err(InvalidConfig("worker_bin is not valid UTF-8"))
  }
  let exec_fd = ffi_sfmt_open_exec_fd(bin_bytes, bin_bytes.length())
  if exec_fd < 0 {
    return Err(
      SpawnFailed(
        "failed to open worker binary \{cfg.worker_bin} (rc=\{exec_fd})",
      ),
    )
  }
  let parent_build_digest = match sfmt_fd_sha256(exec_fd, cfg.worker_bin) {
    Ok(d) => d
    Err(e) => {
      let _ = ffi_sfmt_close_fd(exec_fd)
      return Err(e)
    }
  }
  let expected_build_digest = match pinned_build_digest {
    Some(pin) => {
      if pin.length() != 32 || parent_build_digest != pin {
        let _ = ffi_sfmt_close_fd(exec_fd)
        return Err(
          HandshakeMismatch(
            "parent SHA-256 of worker binary does not match pinned build_digest",
          ),
        )
      }
      pin
    }
    None => parent_build_digest
  }

  let fds : FixedArray[Int] = FixedArray::make(workers, -1)
  let pids : FixedArray[Int] = FixedArray::make(workers, -1)
  let pidfds : FixedArray[Int] = FixedArray::make(workers, -1)
  let out_fd : FixedArray[Int] = [0]
  let out_pid : FixedArray[Int] = [0]
  let out_pidfd : FixedArray[Int] = [-1]
  let mut pgid = 0

  for w = 0; w < workers; w = w + 1 {
    let now_ms = ffi_sfmt_monotonic_ms()
    if now_ms <= 0L {
      let _ = ffi_sfmt_close_fd(exec_fd)
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          w,
          20,
          ProtocolError("CLOCK_MONOTONIC failed during worker spawn"),
        ),
      )
    }
    let rem_ms_64 = startup_abs_deadline_ms - now_ms
    if rem_ms_64 <= 0L {
      let _ = ffi_sfmt_close_fd(exec_fd)
      let elapsed = if now_ms > startup_start_ms {
        (now_ms - startup_start_ms).to_int()
      } else {
        eff_deadline
      }
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          w,
          20,
          DeadlineExceeded(elapsed),
        ),
      )
    }
    let rem_ms = if rem_ms_64 > 2147483647L {
      2147483647
    } else {
      rem_ms_64.to_int()
    }
    let rc = if wb_test_pre_exec_delay_ms.val > 0 ||
      wb_test_launch_reap_flags.val != SFMT_REAP_FLAG_ALLOW_SIGKILL {
      ffi_sfmt_spawn_worker_fd_test_launch_stall(
        exec_fd,
        bin_bytes,
        bin_bytes.length(),
        w,
        pgid,
        rem_ms,
        wb_test_pre_exec_delay_ms.val,
        wb_test_launch_reap_flags.val,
        out_fd,
        out_pid,
        out_pidfd,
      )
    } else {
      ffi_sfmt_spawn_worker_fd_with_deadline(
        exec_fd,
        bin_bytes,
        bin_bytes.length(),
        w,
        pgid,
        rem_ms,
        out_fd,
        out_pid,
        out_pidfd,
      )
    }
    if rc != 0 {
      let fail_class = ffi_sfmt_last_spawn_failure_class()
      let _ = ffi_sfmt_close_fd(exec_fd)
      let primary_err = if fail_class == SFMT_SPAWN_FAIL_TIMEOUT {
        let end_ms = ffi_sfmt_monotonic_ms()
        let elapsed = if end_ms > startup_start_ms {
          (end_ms - startup_start_ms).to_int()
        } else {
          eff_deadline
        }
        DeadlineExceeded(elapsed)
      } else {
        classify_clone3_spawn_error(
          rc,
          fail_class,
          "clone3 worker launch failed for worker \{w} (rc=\{rc}, class=\{fail_class})",
        )
      }
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          w,
          20,
          primary_err,
        ),
      )
    }
    let vrc = ffi_sfmt_validate_owned_liveness_fd(out_fd[0])
    if vrc != 0 {
      let _ = ffi_sfmt_close_fd(exec_fd)
      fds[w] = out_fd[0]
      pids[w] = out_pid[0]
      pidfds[w] = out_pidfd[0]
      return Err(
        reap_startup_or_propagate(
          fds,
          pids,
          pidfds,
          w + 1,
          20,
          SpawnFailed(
            "liveness endpoint ownership rejected for worker \{w} (rc=\{vrc})",
          ),
        ),
      )
    }
    fds[w] = out_fd[0]
    pids[w] = out_pid[0]
    pidfds[w] = out_pidfd[0]
    if w == 0 {
      pgid = out_pid[0]
    }
  }
  let _ = ffi_sfmt_close_fd(exec_fd)

  match
    run_ready_handshake_on_fds_with_deadline(
      fds,
      pids,
      pidfds,
      workers,
      pgid,
      eff_chunk,
      eff_deadline,
      startup_start_ms,
      startup_abs_deadline_ms,
      expected_build_digest,
      expected_table_digest,
    ) {
    Ok(pool) => {
      pool.auto_chunk = cfg.chunk_size == 0
      Ok(pool)
    }
    Err(e) => Err(e)
  }
}

///|
/// Open a persistent isolated-heap `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)`
/// worker pool pinned to an explicit 32-byte operator `expected_build_digest`.
/// The parent opens `cfg.worker_bin` once, hashes the opened FD directly, verifies
/// it matches `expected_build_digest` BEFORE spawning any child, and spawns all `W`
/// workers directly from that verified FD via `execveat(AT_EMPTY_PATH)`.
pub fn MtPool::open_pinned(
  cfg : MtBatchConfig,
  expected_build_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  if expected_build_digest.length() != 32 {
    return Err(InvalidConfig("expected_build_digest must be 32 bytes"))
  }
  let table_digest = match verify_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  open_pool_with_expected_digests(cfg, expected_build_digest, table_digest)
}

///|
/// Open a persistent isolated-heap `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)`
/// worker pool.
/// When `cfg.workers == 1`, zero worker processes are spawned (explicit serial route,
/// emitting `route=serial`).
/// When `cfg.workers > 1`, opens `cfg.worker_bin` once, hashes the FD directly,
/// spawns all `W` workers atomically with `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)`
/// + `execveat(AT_EMPTY_PATH)`, and verifies `READY.(build_digest, table_digest)` against
/// parent-computed digests. Never falls back to unisolated spawn or automatic serial mode.
pub fn MtPool::open(cfg : MtBatchConfig) -> Result[MtPool, MtBatchError] {
  let (_, _, _) = match validate_batch_config(cfg, true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let table_digest = match verify_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  open_pool_internal(cfg, None, table_digest)
}

///|
/// Explicitly open a direct in-process serial verification pool (`SFC-016`).
/// Emits `route=serial` on every `MtBatchReceipt`.
pub fn MtPool::open_serial(
  chunk_size? : Int = 0,
  deadline_ms? : Int = DEFAULT_DEADLINE_MS,
) -> Result[MtPool, MtBatchError] {
  MtPool::open(
    MtBatchConfig::default(
      workers=1,
      chunk_size~,
      deadline_ms~,
      worker_bin="",
    ),
  )
}

///|
/// Return the explicit execution route configured for this pool (`Serial` or `IsolatedClone3`).
pub fn MtPool::route(self : MtPool) -> MtExecutionRoute {
  self.route
}

///|
/// Return the last `sfmt_kill_and_reap_group` return code recorded on teardown
/// (`>= 0` reaped PID count, `< 0` negated POSIX errno if reap reported an error).
pub fn MtPool::last_reap_rc(self : MtPool) -> Int {
  self.last_reap_rc
}

///|
/// Configure the pool's default parent re-verification policy for worker `OK` verdicts (`A8`).
pub fn MtPool::set_verify_ok_policy(
  self : MtPool,
  policy : WorkerOkVerifyPolicy,
) -> Unit {
  self.verify_ok_policy = policy
}

///|
/// Return the pool's active parent re-verification policy for worker `OK` verdicts (`A8`).
pub fn MtPool::verify_ok_policy(self : MtPool) -> WorkerOkVerifyPolicy {
  self.verify_ok_policy
}

///|
pub fn MtPool::is_open(self : MtPool) -> Bool {
  self.open
}

///|
/// Mark the pool cancelled so any active/subsequent batch tears down cleanly.
pub fn MtPool::cancel(self : MtPool) -> Unit {
  self.cancelled = true
  teardown_and_reap(self, 20)
}

///|
/// Return a copy of owned worker PIDs (including retained unconfirmed PIDs while
/// quarantined pending confirmed reap, `R1-09`).
pub fn MtPool::worker_pids(self : MtPool) -> Array[Int] {
  let out : Array[Int] = []
  if !self.open && !self.quarantined {
    return out
  }
  for i = 0; i < self.pids.length(); i = i + 1 {
    if self.pids[i] > 0 {
      out.push(self.pids[i])
    }
  }
  out
}

///|
/// Gracefully shut down and reap every worker process (idempotent; retries reaping
/// retained unconfirmed PIDs when quarantined until exit is confirmed, `R1-09`).
pub fn MtPool::close(self : MtPool) -> Unit {
  if !self.open && !self.quarantined {
    return
  }
  if self.workers > 1 {
    if self.open {
      match encode_frame(MSG_SHUTDOWN, self.epoch + 1UL, 0U, 0, 0, b"") {
        Ok(frame) =>
          for w = 0; w < self.fds.length(); w = w + 1 {
            if self.fds[w] >= 0 {
              let _ = ffi_sfmt_nb_write(
                self.fds[w],
                frame,
                frame.length(),
                0,
                frame.length(),
              )
            }
          }
        Err(_) => ()
      }
    }
    teardown_and_reap(self, 50)
  } else {
    self.open = false
    self.quarantined = false
  }
}

///|
/// Compute the maximal bounded chunk size starting at `start_slot` fitting in `MAX_FRAME_BYTES`.
fn next_bounded_chunk_len(
  items : Array[Bytes],
  start_slot : Int,
  max_chunk : Int,
) -> Result[Int, MtBatchError] {
  let n = items.length()
  let mut count = 0
  let mut payload_bytes = 0
  while start_slot + count < n && count < max_chunk {
    let need = 4 + items[start_slot + count].length()
    if need > MAX_FRAME_BYTES {
      return Err(ProtocolError("single batch item exceeds MAX_FRAME_BYTES"))
    }
    if count > 0 && payload_bytes + need > MAX_FRAME_BYTES {
      break
    }
    payload_bytes = payload_bytes + need
    count = count + 1
  }
  Ok(count)
}

///|
/// Adaptive auto-chunk sizing when `cfg.chunk_size == 0` (`V032-H-034`):
/// targets ~4 waves across active workers (`ceil(n / (wcount * 4))`) clamped to
/// `[16, op.default_chunk_size()]`, avoiding idle workers on medium batches
/// while preserving `op.default_chunk_size()` for `W == 1` or large batches.
fn adaptive_auto_chunk_size(op : MtOpKind, n : Int, wcount : Int) -> Int {
  let max_c = op.default_chunk_size()
  if wcount <= 1 || n <= 0 {
    return max_c
  }
  let denom = wcount * 4
  let target = (n + denom - 1) / denom
  if target < 16 {
    if max_c < 16 { max_c } else { 16 }
  } else if target > max_c {
    max_c
  } else {
    target
  }
}

///|
/// Run a deterministic verification batch across the persistent isolated worker pool.
pub fn MtPool::run_batch(
  self : MtPool,
  op : MtOpKind,
  items : Array[Bytes],
  deadline_ms? : Int,
  verify_ok_policy? : WorkerOkVerifyPolicy,
) -> Result[MtBatchReceipt, MtBatchError] {
  if self.quarantined {
    teardown_and_reap(self, 20)
    return Err(
      ProtocolError(
        "MtPool is quarantined after RETRYABLE_STILL_RUNNING worker reap (rc=\{self.last_reap_rc})",
      ),
    )
  }
  if self.ownership_lost {
    return Err(
      ProtocolError(
        "MtPool lost worker process ownership (OWNERSHIP_LOST, rc=\{self.last_reap_rc})",
      ),
    )
  }
  if self.cancelled {
    teardown_and_reap(self, 20)
    if self.quarantined {
      return Err(
        ProtocolError(
          "MtPool cancel teardown failed to confirm worker exit (rc=\{self.last_reap_rc})",
        ),
      )
    }
    return Err(Cancelled)
  }
  if !self.open {
    return Err(InvalidConfig("MtPool is closed"))
  }
  let eff_policy = match verify_ok_policy {
    Some(p) => p
    None => self.verify_ok_policy
  }
  match eff_policy {
    SpotCheckEvery(stride) =>
      if stride <= 0 {
        return Err(InvalidConfig("SpotCheckEvery stride must be >= 1"))
      }
    _ => ()
  }
  let eff_deadline = match deadline_ms {
    Some(ms) =>
      if ms < 0 {
        return Err(InvalidConfig("deadline_ms must be >= 0"))
      } else if ms == 0 {
        self.deadline_ms
      } else {
        ms
      }
    None => self.deadline_ms
  }

  if self.epoch == 0xFFFF_FFFF_FFFF_FFFFUL {
    teardown_and_reap(self, 20)
    return Err(ProtocolError("batch epoch counter saturated"))
  }
  self.epoch = self.epoch + 1UL
  let batch_epoch = self.epoch
  let n = items.length()
  let eff_chunk = if self.auto_chunk {
    adaptive_auto_chunk_size(op, n, self.workers)
  } else {
    self.chunk_size
  }

  let start_ms = ffi_sfmt_monotonic_ms()
  if start_ms <= 0L {
    teardown_and_reap(self, 20)
    return Err(ProtocolError("CLOCK_MONOTONIC failed during batch start"))
  }
  let abs_deadline_ms = start_ms + eff_deadline.to_int64()

  // W=1 runs directly in-process with zero IPC tax using chunk-level evaluation
  // while enforcing the exact same CLOCK_MONOTONIC deadline and cancellation controls.
  if self.workers == 1 || n == 0 {
    let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
    let mut start = 0
    while start < n {
      if self.cancelled {
        teardown_and_reap(self, 20)
        return Err(Cancelled)
      }
      let now = ffi_sfmt_monotonic_ms()
      if now <= 0L {
        teardown_and_reap(self, 20)
        return Err(ProtocolError("CLOCK_MONOTONIC failed during serial batch loop"))
      }
      if now >= abs_deadline_ms {
        teardown_and_reap(self, 20)
        return Err(DeadlineExceeded((now - start_ms).to_int()))
      }
      let rem = n - start
      let cnt = if rem < eff_chunk { rem } else { eff_chunk }
      let chunk : Array[Bytes] = Array(capacity=cnt)
      for j = 0; j < cnt; j = j + 1 {
        chunk.push(items[start + j])
      }
      let chunk_res = eval_op_chunk(op, chunk)
      for j = 0; j < cnt; j = j + 1 {
        let (code, payload) = chunk_res[j]
        verdicts.push({ slot: start + j, code, payload })
      }
      start = start + cnt
    }
    if n > 0 {
      if self.cancelled {
        teardown_and_reap(self, 20)
        return Err(Cancelled)
      }
      let now_end = ffi_sfmt_monotonic_ms()
      if now_end <= 0L {
        teardown_and_reap(self, 20)
        return Err(ProtocolError("CLOCK_MONOTONIC failed during serial batch finalize"))
      }
      if now_end >= abs_deadline_ms {
        teardown_and_reap(self, 20)
        return Err(DeadlineExceeded((now_end - start_ms).to_int()))
      }
    }
    return Ok(
      finalize_batch_receipt(
        op,
        1,
        eff_chunk,
        batch_epoch,
        verdicts,
        route=self.route,
      ),
    )
  }

  let wcount = self.workers
  let op_tag = op.wire_tag()

  // Poison-initialized slot table: code = -1 must be overwritten exactly once.
  let slot_filled : FixedArray[Bool] = FixedArray::make(n, false)
  let slot_verdicts : Array[MtSlotVerdict] = Array::makei(n, fn(i) {
    { slot: i, code: -1, payload: b"" }
  })

  // Reuse pre-allocated per-worker TX/RX buffers and state across batches (zero churn).
  let in_flight = self.in_flight
  let inflight_start = self.inflight_start
  let inflight_count = self.inflight_count
  let tx_bufs = self.tx_bufs
  let tx_lens = self.tx_lens
  let tx_offs = self.tx_offs
  let rx_hdrs = self.rx_hdrs
  let rx_hdr_offs = self.rx_hdr_offs
  let rx_parsed = self.rx_parsed
  let rx_bodies = self.rx_bodies
  let rx_body_offs = self.rx_body_offs
  let want_mask = self.want_mask
  let revents = self.revents

  for w = 0; w < wcount; w = w + 1 {
    in_flight[w] = false
    inflight_start[w] = 0
    inflight_count[w] = 0
    tx_lens[w] = 0
    tx_offs[w] = 0
    rx_hdr_offs[w] = 0
    rx_parsed[w] = None
    rx_body_offs[w] = 0
    want_mask[w] = 0
    revents[w] = 0
  }

  let mut next_slot = 0
  let mut completed_slots = 0

  while completed_slots < n {
    if self.cancelled {
      teardown_and_reap(self, 20)
      return Err(Cancelled)
    }
    let now = ffi_sfmt_monotonic_ms()
    if now <= 0L {
      teardown_and_reap(self, 20)
      return Err(ProtocolError("CLOCK_MONOTONIC failed during batch loop"))
    }
    if now >= abs_deadline_ms {
      teardown_and_reap(self, 20)
      return Err(DeadlineExceeded((now - start_ms).to_int()))
    }

    // Dynamic chunk leasing to every idle worker.
    for w = 0; w < wcount; w = w + 1 {
      if in_flight[w] || next_slot >= n {
        continue
      }
      let cnt = match next_bounded_chunk_len(items, next_slot, eff_chunk) {
        Ok(c) => c
        Err(e) => {
          teardown_and_reap(self, 20)
          return Err(e)
        }
      }
      let (tx_dst, tx_len) = match
        encode_chunk_req_into_fixed(
          tx_bufs[w],
          batch_epoch,
          op_tag,
          items,
          next_slot,
          cnt,
        ) {
        Ok(v) => v
        Err(e) => {
          teardown_and_reap(self, 20)
          return Err(e)
        }
      }
      in_flight[w] = true
      inflight_start[w] = next_slot
      inflight_count[w] = cnt
      tx_bufs[w] = tx_dst
      tx_lens[w] = tx_len
      tx_offs[w] = 0
      next_slot = next_slot + cnt

      // Immediately push nonblocking bytes so the worker starts without an extra poll tick.
      while tx_offs[w] < tx_lens[w] {
        let nw = ffi_sfmt_nb_write_fixed(
          self.fds[w],
          tx_bufs[w],
          tx_bufs[w].length(),
          tx_offs[w],
          tx_lens[w] - tx_offs[w],
        )
        if nw > 0 {
          tx_offs[w] = tx_offs[w] + nw
        } else if nw == 0 {
          break
        } else {
          let ss = inflight_start[w]
          let sc = inflight_count[w]
          teardown_and_reap(self, 20)
          return Err(WorkerLost(w, ss, sc))
        }
      }
    }

    for w = 0; w < wcount; w = w + 1 {
      let mut mask = 1 // Always watch POLLIN/POLLHUP to catch unexpected worker exit.
      if tx_offs[w] < tx_lens[w] {
        mask = mask | 2
      }
      want_mask[w] = mask
    }

    let prc = ffi_sfmt_poll_fds(
      self.fds,
      want_mask,
      revents,
      wcount,
      abs_deadline_ms,
    )
    if prc == 0 {
      let end_ms = ffi_sfmt_monotonic_ms()
      let elapsed = if end_ms > start_ms {
        (end_ms - start_ms).to_int()
      } else {
        eff_deadline
      }
      teardown_and_reap(self, 20)
      return Err(DeadlineExceeded(elapsed))
    }
    if prc < 0 {
      teardown_and_reap(self, 20)
      return Err(ProtocolError("poll failed during batch execution (rc=\{prc})"))
    }

    for w = 0; w < wcount; w = w + 1 {
      let rev = revents[w]
      if rev == 0 {
        continue
      }
      // Resume short nonblocking writes.
      if (rev & 2) != 0 && tx_offs[w] < tx_lens[w] {
        while tx_offs[w] < tx_lens[w] {
          let nw = ffi_sfmt_nb_write_fixed(
            self.fds[w],
            tx_bufs[w],
            tx_bufs[w].length(),
            tx_offs[w],
            tx_lens[w] - tx_offs[w],
          )
          if nw > 0 {
            tx_offs[w] = tx_offs[w] + nw
          } else if nw == 0 {
            break
          } else {
            let ss = inflight_start[w]
            let sc = inflight_count[w]
            teardown_and_reap(self, 20)
            return Err(WorkerLost(w, ss, sc))
          }
        }
      }

      // Resume short nonblocking reads (and detect EOF / POLLHUP / POLLERR).
      if (rev & (1 | 4)) != 0 {
        let mut keep_reading = true
        while keep_reading {
          if rx_hdr_offs[w] < SFMT_HEADER_BYTES {
            let nr = ffi_sfmt_nb_read(
              self.fds[w],
              rx_hdrs[w],
              rx_hdrs[w].length(),
              rx_hdr_offs[w],
              SFMT_HEADER_BYTES - rx_hdr_offs[w],
            )
            if nr > 0 {
              rx_hdr_offs[w] = rx_hdr_offs[w] + nr
            } else if nr == 0 {
              if (rev & 4) != 0 && (rev & 1) == 0 {
                let ss = inflight_start[w]
                let sc = inflight_count[w]
                teardown_and_reap(self, 20)
                return Err(WorkerLost(w, ss, sc))
              }
              keep_reading = false
              continue
            } else {
              let ss = inflight_start[w]
              let sc = inflight_count[w]
              teardown_and_reap(self, 20)
              return Err(WorkerLost(w, ss, sc))
            }
          }
          if rx_hdr_offs[w] < SFMT_HEADER_BYTES {
            keep_reading = false
            continue
          }
          let hdr = match rx_parsed[w] {
            Some(h) => h
            None =>
              match decode_header_from_fixed(rx_hdrs[w], SFMT_HEADER_BYTES) {
                Err(e) => {
                  teardown_and_reap(self, 20)
                  return Err(e)
                }
                Ok(h) => {
                  if h.payload_len > rx_bodies[w].length() {
                    rx_bodies[w] = FixedArray::make(h.payload_len, b'\x00')
                  }
                  rx_parsed[w] = Some(h)
                  h
                }
              }
          }
          while rx_body_offs[w] < hdr.payload_len {
            let nr = ffi_sfmt_nb_read(
              self.fds[w],
              rx_bodies[w],
              rx_bodies[w].length(),
              rx_body_offs[w],
              hdr.payload_len - rx_body_offs[w],
            )
            if nr > 0 {
              rx_body_offs[w] = rx_body_offs[w] + nr
            } else if nr == 0 {
              if (rev & 4) != 0 && (rev & 1) == 0 {
                let ss = inflight_start[w]
                let sc = inflight_count[w]
                teardown_and_reap(self, 20)
                return Err(WorkerLost(w, ss, sc))
              }
              break
            } else {
              let ss = inflight_start[w]
              let sc = inflight_count[w]
              teardown_and_reap(self, 20)
              return Err(WorkerLost(w, ss, sc))
            }
          }
          if rx_body_offs[w] < hdr.payload_len {
            keep_reading = false
            continue
          }

          // Complete frame received — decode directly from reusable RX buffer.
          let worker_msg = match
            decode_worker_to_host_from_fixed(hdr, rx_bodies[w], hdr.payload_len) {
            Ok(m) => m
            Err(e) => {
              teardown_and_reap(self, 20)
              return Err(e)
            }
          }
          rx_hdr_offs[w] = 0
          rx_body_offs[w] = 0
          rx_parsed[w] = None

          match worker_msg {
            Error(epoch=err_epoch, detail~) => {
              teardown_and_reap(self, 20)
              if detail.length() > 0 {
                return Err(
                  ProtocolError(
                    "worker \{w} reported ERROR frame (epoch=\{err_epoch}): \{detail}",
                  ),
                )
              }
              return Err(
                ProtocolError(
                  "worker \{w} reported ERROR frame (epoch=\{err_epoch})",
                ),
              )
            }
            Ready(..) => {
              teardown_and_reap(self, 20)
              return Err(ProtocolError("unexpected worker READY frame during batch"))
            }
            ChunkResp(
              epoch=resp_epoch,
              op=resp_op,
              start_slot=resp_start,
              verdicts=chunk_verdicts,
            ) => {
              // Discard stale-epoch replies strictly, re-checking deadline inside read loop.
              if resp_epoch != batch_epoch {
                let now_inner = ffi_sfmt_monotonic_ms()
                if now_inner <= 0L {
                  teardown_and_reap(self, 20)
                  return Err(
                    ProtocolError(
                      "CLOCK_MONOTONIC failed during stale-frame drain",
                    ),
                  )
                }
                if now_inner >= abs_deadline_ms {
                  teardown_and_reap(self, 20)
                  return Err(DeadlineExceeded((now_inner - start_ms).to_int()))
                }
                continue
              }
              if !in_flight[w] {
                teardown_and_reap(self, 20)
                return Err(ProtocolError("unexpected worker ChunkResp while idle"))
              }
              if resp_op.wire_tag() != op_tag ||
                resp_start != inflight_start[w] ||
                chunk_verdicts.length() != inflight_count[w] {
                teardown_and_reap(self, 20)
                return Err(
                  ProtocolError("worker \{w} chunk response metadata mismatch"),
                )
              }
              // Parent-side spot-check / full re-verification of worker OK verdicts (A8).
              match
                verify_worker_ok_policy(
                  eff_policy,
                  op,
                  batch_epoch,
                  items,
                  chunk_verdicts,
                ) {
                Ok(_) => ()
                Err(e) => {
                  teardown_and_reap(self, 20)
                  return Err(e)
                }
              }
              for j = 0; j < chunk_verdicts.length(); j = j + 1 {
                let idx = resp_start + j
                if idx < 0 || idx >= n || slot_filled[idx] {
                  teardown_and_reap(self, 20)
                  return Err(
                    ProtocolError("duplicate or out-of-range slot \{idx}"),
                  )
                }
                slot_verdicts[idx] = chunk_verdicts[j]
                slot_filled[idx] = true
                completed_slots = completed_slots + 1
              }
              in_flight[w] = false
              inflight_start[w] = 0
              inflight_count[w] = 0
              // Immediate chunk re-dispatch (`V032-H-034`): keep worker `w`
              // busy without waiting for the outer poll-loop sweep across `w+1..W-1`.
              if !self.cancelled && next_slot < n {
                let cnt = match
                  next_bounded_chunk_len(items, next_slot, eff_chunk) {
                  Ok(c) => c
                  Err(e) => {
                    teardown_and_reap(self, 20)
                    return Err(e)
                  }
                }
                let (tx_dst, tx_len) = match
                  encode_chunk_req_into_fixed(
                    tx_bufs[w],
                    batch_epoch,
                    op_tag,
                    items,
                    next_slot,
                    cnt,
                  ) {
                  Ok(v) => v
                  Err(e) => {
                    teardown_and_reap(self, 20)
                    return Err(e)
                  }
                }
                in_flight[w] = true
                inflight_start[w] = next_slot
                inflight_count[w] = cnt
                tx_bufs[w] = tx_dst
                tx_lens[w] = tx_len
                tx_offs[w] = 0
                next_slot = next_slot + cnt
                while tx_offs[w] < tx_lens[w] {
                  let nw = ffi_sfmt_nb_write_fixed(
                    self.fds[w],
                    tx_bufs[w],
                    tx_bufs[w].length(),
                    tx_offs[w],
                    tx_lens[w] - tx_offs[w],
                  )
                  if nw > 0 {
                    tx_offs[w] = tx_offs[w] + nw
                  } else if nw == 0 {
                    break
                  } else {
                    let ss = inflight_start[w]
                    let sc = inflight_count[w]
                    teardown_and_reap(self, 20)
                    return Err(WorkerLost(w, ss, sc))
                  }
                }
              }
              keep_reading = false
            }
          }
        }
      }
    }
  }

  // Final poison-slot completeness verification before sequential slot-order merge.
  for i = 0; i < n; i = i + 1 {
    if !slot_filled[i] || slot_verdicts[i].code < 0 {
      teardown_and_reap(self, 20)
      return Err(ProtocolError("unfilled poisoned slot \{i}"))
    }
  }

  Ok(
    finalize_batch_receipt(
      op,
      wcount,
      eff_chunk,
      batch_epoch,
      slot_verdicts,
      route=IsolatedClone3,
    ),
  )
}
