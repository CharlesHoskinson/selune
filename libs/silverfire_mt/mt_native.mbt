///|
/// Native isolated-heap `posix_spawn` multicore worker pool (`target = native`).
/// Uses nonblocking `AF_UNIX` `SOCK_STREAM` socketpairs, `poll()` with absolute
/// `CLOCK_MONOTONIC` deadlines, dynamic chunk leasing, poison-initialized slot
/// merging, and confirmed `waitpid` quiescence on teardown or fault.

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
#borrow(bin_path, out_fd, out_pid)
extern "c" fn ffi_sfmt_spawn_worker_fd(
  exec_fd : Int,
  bin_path : Bytes,
  bin_len : Int,
  worker_id : Int,
  pgid_hint : Int,
  out_fd : FixedArray[Int],
  out_pid : FixedArray[Int],
) -> Int = "sfmt_spawn_worker_fd"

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
  off : Int,
  len : Int,
) -> Int = "sfmt_nb_write"

///|
#borrow(buf)
extern "c" fn ffi_sfmt_nb_read(
  fd : Int,
  buf : FixedArray[Byte],
  off : Int,
  len : Int,
) -> Int = "sfmt_nb_read"

///|
extern "c" fn ffi_sfmt_close_fd(fd : Int) -> Int = "sfmt_close_fd"

///|
#borrow(pids)
extern "c" fn ffi_sfmt_kill_and_reap_group(
  pids : FixedArray[Int],
  count : Int,
  pgid : Int,
  grace_ms : Int,
) -> Int = "sfmt_kill_and_reap_group"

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
    let n = ffi_sfmt_nb_write(fd, data, off, total - off)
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
  while off < len {
    let n = ffi_sfmt_nb_read(fd, buf, off, len - off)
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
  let hdr = match decode_header(Bytes::from_array(hdr_buf)) {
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
pub struct MtPool {
  priv workers : Int
  priv chunk_size : Int
  priv deadline_ms : Int
  priv mut open : Bool
  priv mut cancelled : Bool
  priv mut epoch : UInt64
  priv mut pgid : Int
  priv mut last_reap_rc : Int
  priv mut verify_ok_policy : WorkerOkVerifyPolicy
  priv fds : FixedArray[Int]
  priv pids : FixedArray[Int]
}

///|
fn teardown_and_reap(pool : MtPool, grace_ms : Int) -> Unit {
  if !pool.open && pool.pgid == 0 {
    return
  }
  for i = 0; i < pool.fds.length(); i = i + 1 {
    if pool.fds[i] >= 0 {
      let _ = ffi_sfmt_close_fd(pool.fds[i])
      pool.fds[i] = -1
    }
  }
  if pool.pids.length() > 0 {
    pool.last_reap_rc = ffi_sfmt_kill_and_reap_group(
      pool.pids,
      pool.pids.length(),
      pool.pgid,
      grace_ms,
    )
    for i = 0; i < pool.pids.length(); i = i + 1 {
      pool.pids[i] = -1
    }
  }
  pool.pgid = 0
  pool.open = false
}

///|
fn close_and_reap_raw(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  count : Int,
  pgid : Int,
  grace_ms : Int,
) -> Int {
  for i = 0; i < count; i = i + 1 {
    if fds[i] >= 0 {
      let _ = ffi_sfmt_close_fd(fds[i])
      fds[i] = -1
    }
  }
  if count > 0 {
    ffi_sfmt_kill_and_reap_group(pids, count, pgid, grace_ms)
  } else {
    0
  }
}

///|
/// Package-internal parallel nonblocking READY handshake across spawned worker
/// FDs under an absolute `CLOCK_MONOTONIC` deadline. Watches already-ready
/// workers for premature `POLLHUP`/`POLLERR`/unsolicited data so a ready-then-dead
/// worker never busy-spins and never yields `Ok(pool)`.
fn run_ready_handshake_on_fds(
  fds : FixedArray[Int],
  pids : FixedArray[Int],
  workers : Int,
  pgid : Int,
  eff_chunk : Int,
  eff_deadline : Int,
  expected_build_digest : Bytes,
  expected_table_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  let start_ms = ffi_sfmt_monotonic_ms()
  if start_ms <= 0L {
    let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
    return Err(ProtocolError("CLOCK_MONOTONIC failed during READY handshake"))
  }
  let abs_deadline_ms = start_ms + eff_deadline.to_int64()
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
      let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
      return Err(ProtocolError("CLOCK_MONOTONIC failed during READY handshake"))
    }
    if now >= abs_deadline_ms {
      let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
      return Err(DeadlineExceeded((now - start_ms).to_int()))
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
      let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
      return Err(DeadlineExceeded(elapsed))
    }
    if prc < 0 {
      let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
      return Err(ProtocolError("poll error during READY handshake (rc=\{prc})"))
    }
    for w = 0; w < workers; w = w + 1 {
      let rev = revents[w]
      if ready_done[w] {
        // Ready worker died or sent unsolicited traffic before handshake finished.
        if (rev & (1 | 4)) != 0 {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(WorkerLost(w, 0, 0))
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
          hdr_offs[w],
          SFMT_HEADER_BYTES - hdr_offs[w],
        )
        if n > 0 {
          hdr_offs[w] = hdr_offs[w] + n
        } else if n == 0 {
          break
        } else {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(WorkerLost(w, 0, 0))
        }
      }
      if hdr_offs[w] < SFMT_HEADER_BYTES {
        if (rev & 4) != 0 && (rev & 1) == 0 {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(WorkerLost(w, 0, 0))
        }
        continue
      }
      let hdr = match parsed_hdrs[w] {
        Some(h) => h
        None =>
          match decode_header(Bytes::from_array(hdr_bufs[w])) {
            Err(e) => {
              let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
              return Err(e)
            }
            Ok(h) => {
              if h.msg_type != MSG_READY ||
                h.payload_len != SFMT_READY_PAYLOAD_BYTES {
                let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
                return Err(
                  HandshakeMismatch("worker \{w} sent non-READY handshake"),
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
          body_offs[w],
          hdr.payload_len - body_offs[w],
        )
        if n > 0 {
          body_offs[w] = body_offs[w] + n
        } else if n == 0 {
          break
        } else {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(WorkerLost(w, 0, 0))
        }
      }
      if body_offs[w] == hdr.payload_len {
        let ready = match decode_ready_payload(Bytes::from_array(body_bufs[w])) {
          Err(e) => {
            let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
            return Err(e)
          }
          Ok(r) => r
        }
        if ready.worker_id != w || ready.pid != pids[w] {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(
            HandshakeMismatch(
              "worker \{w} identity mismatch (got wid=\{ready.worker_id} pid=\{ready.pid})",
            ),
          )
        }
        if ready.build_digest != expected_build_digest {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(HandshakeMismatch("worker \{w} build_digest mismatch"))
        }
        if ready.table_digest != expected_table_digest {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(HandshakeMismatch("worker \{w} table_digest mismatch"))
        }
        // Catch worker that died immediately after queuing READY on the same tick.
        if (rev & 4) != 0 {
          let _ = close_and_reap_raw(fds, pids, workers, pgid, 20)
          return Err(WorkerLost(w, 0, 0))
        }
        ready_done[w] = true
        ready_count = ready_count + 1
      }
    }
  }

  Ok({
    workers,
    chunk_size: eff_chunk,
    deadline_ms: eff_deadline,
    open: true,
    cancelled: false,
    epoch: 0UL,
    pgid,
    last_reap_rc: 0,
    verify_ok_policy: TrustWorker,
    fds,
    pids,
  })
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
      chunk_size: eff_chunk,
      deadline_ms: eff_deadline,
      open: true,
      cancelled: false,
      epoch: 0UL,
      pgid: 0,
      last_reap_rc: 0,
      verify_ok_policy: TrustWorker,
      fds: [],
      pids: [],
    })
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
  let out_fd : FixedArray[Int] = [0]
  let out_pid : FixedArray[Int] = [0]
  let mut pgid = 0

  for w = 0; w < workers; w = w + 1 {
    let rc = ffi_sfmt_spawn_worker_fd(
      exec_fd,
      bin_bytes,
      bin_bytes.length(),
      w,
      pgid,
      out_fd,
      out_pid,
    )
    if rc != 0 {
      let _ = ffi_sfmt_close_fd(exec_fd)
      let _ = close_and_reap_raw(fds, pids, w, pgid, 20)
      return Err(
        SpawnFailed("posix_spawn failed for worker \{w} (rc=\{rc})"),
      )
    }
    fds[w] = out_fd[0]
    pids[w] = out_pid[0]
    if w == 0 {
      pgid = out_pid[0]
    }
  }
  let _ = ffi_sfmt_close_fd(exec_fd)

  run_ready_handshake_on_fds(
    fds,
    pids,
    workers,
    pgid,
    eff_chunk,
    eff_deadline,
    expected_build_digest,
    expected_table_digest,
  )
}

///|
/// Open a persistent isolated-heap `posix_spawn` worker pool pinned to an explicit
/// 32-byte operator `expected_build_digest`. The parent opens `cfg.worker_bin` once,
/// hashes the opened FD directly, verifies it matches `expected_build_digest` BEFORE
/// spawning any child, and spawns all `W` workers directly from that verified FD.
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
/// Open a persistent isolated-heap `posix_spawn` worker pool.
/// When `cfg.workers == 1`, zero worker processes are spawned (direct serial).
/// When `cfg.workers > 1`, opens `cfg.worker_bin` once, hashes the FD directly,
/// spawns all `W` workers from that exact FD (zero path TOCTOU), and verifies
/// `READY.(build_digest, table_digest)` against the parent-computed digests.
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
/// Return a copy of live worker PIDs (empty for `workers == 1` or closed pool).
pub fn MtPool::worker_pids(self : MtPool) -> Array[Int] {
  let out : Array[Int] = []
  if !self.open {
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
/// Gracefully shut down and reap every worker process (idempotent).
pub fn MtPool::close(self : MtPool) -> Unit {
  if !self.open {
    return
  }
  if self.workers > 1 {
    match encode_frame(MSG_SHUTDOWN, self.epoch + 1UL, 0U, 0, 0, b"") {
      Ok(frame) =>
        for w = 0; w < self.fds.length(); w = w + 1 {
          if self.fds[w] >= 0 {
            let _ = ffi_sfmt_nb_write(self.fds[w], frame, 0, frame.length())
          }
        }
      Err(_) => ()
    }
    teardown_and_reap(self, 50)
  } else {
    self.open = false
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
/// Run a deterministic verification batch across the persistent isolated worker pool.
pub fn MtPool::run_batch(
  self : MtPool,
  op : MtOpKind,
  items : Array[Bytes],
  deadline_ms? : Int,
  verify_ok_policy? : WorkerOkVerifyPolicy,
) -> Result[MtBatchReceipt, MtBatchError] {
  if self.cancelled {
    teardown_and_reap(self, 20)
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

  self.epoch = self.epoch + 1UL
  let batch_epoch = self.epoch
  let n = items.length()

  let start_ms = ffi_sfmt_monotonic_ms()
  if start_ms <= 0L {
    teardown_and_reap(self, 20)
    return Err(ProtocolError("CLOCK_MONOTONIC failed during batch start"))
  }
  let abs_deadline_ms = start_ms + eff_deadline.to_int64()

  // W=1 runs directly in-process with zero IPC tax while enforcing the exact
  // same CLOCK_MONOTONIC deadline and cancellation controls as parallel pools.
  if self.workers == 1 || n == 0 {
    let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
    for i = 0; i < n; i = i + 1 {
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
      let (code, payload) = eval_op_item(op, items[i])
      verdicts.push({ slot: i, code, payload })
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
      finalize_batch_receipt(op, 1, self.chunk_size, batch_epoch, verdicts),
    )
  }

  let wcount = self.workers
  let op_tag = op.wire_tag()

  // Poison-initialized slot table: code = -1 must be overwritten exactly once.
  let slot_filled : FixedArray[Bool] = FixedArray::make(n, false)
  let slot_verdicts : Array[MtSlotVerdict] = Array::makei(n, fn(i) {
    { slot: i, code: -1, payload: b"" }
  })

  let in_flight : FixedArray[Bool] = FixedArray::make(wcount, false)
  let inflight_start : FixedArray[Int] = FixedArray::make(wcount, 0)
  let inflight_count : FixedArray[Int] = FixedArray::make(wcount, 0)
  let tx_bufs : Array[Bytes] = Array::make(wcount, b"")
  let tx_offs : FixedArray[Int] = FixedArray::make(wcount, 0)
  let rx_hdrs : Array[FixedArray[Byte]] = Array::makei(wcount, fn(_i) {
    FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  })
  let rx_hdr_offs : FixedArray[Int] = FixedArray::make(wcount, 0)
  let rx_parsed : Array[SfmtHeader?] = Array::make(wcount, None)
  let rx_bodies : Array[FixedArray[Byte]] = Array::makei(wcount, fn(_i) {
    FixedArray::make(4096, b'\x00')
  })
  let rx_body_offs : FixedArray[Int] = FixedArray::make(wcount, 0)
  let want_mask : FixedArray[Int] = FixedArray::make(wcount, 0)
  let revents : FixedArray[Int] = FixedArray::make(wcount, 0)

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
      let cnt = match next_bounded_chunk_len(items, next_slot, self.chunk_size) {
        Ok(c) => c
        Err(e) => {
          teardown_and_reap(self, 20)
          return Err(e)
        }
      }
      let frame = match
        encode_chunk_req_frame(batch_epoch, op_tag, items, next_slot, cnt) {
        Ok(f) => f
        Err(e) => {
          teardown_and_reap(self, 20)
          return Err(e)
        }
      }
      in_flight[w] = true
      inflight_start[w] = next_slot
      inflight_count[w] = cnt
      tx_bufs[w] = frame
      tx_offs[w] = 0
      next_slot = next_slot + cnt

      // Immediately push nonblocking bytes so the worker starts without an extra poll tick.
      while tx_offs[w] < tx_bufs[w].length() {
        let nw = ffi_sfmt_nb_write(
          self.fds[w],
          tx_bufs[w],
          tx_offs[w],
          tx_bufs[w].length() - tx_offs[w],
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
      if tx_offs[w] < tx_bufs[w].length() {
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
      if (rev & 2) != 0 && tx_offs[w] < tx_bufs[w].length() {
        while tx_offs[w] < tx_bufs[w].length() {
          let nw = ffi_sfmt_nb_write(
            self.fds[w],
            tx_bufs[w],
            tx_offs[w],
            tx_bufs[w].length() - tx_offs[w],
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
              match decode_header(Bytes::from_array(rx_hdrs[w])) {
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

          // Complete frame received.
          let payload = fixed_slice_to_bytes(rx_bodies[w], hdr.payload_len)
          rx_hdr_offs[w] = 0
          rx_body_offs[w] = 0
          rx_parsed[w] = None

          // Exhaustively decode on the direction-indexed Worker -> Host channel (E2).
          // Wrong-direction opcodes (CHUNK_REQ, SHUTDOWN) and unknown verdict codes fail closed.
          let worker_msg = match decode_worker_to_host_parts(hdr, payload) {
            Ok(m) => m
            Err(e) => {
              teardown_and_reap(self, 20)
              return Err(e)
            }
          }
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
    finalize_batch_receipt(op, wcount, self.chunk_size, batch_epoch, slot_verdicts),
  )
}
