///|
/// Dedicated verify-only native worker executable (`selune-mcw`).
/// Strictly isolated: ZERO signing/secret/custody imports or symbols (`nm` gated).
/// Bootstraps via `getppid` orphan check + `RLIMIT_CORE=0` + `SIGPIPE=IGN`
/// (relying on `SOCK_CLOEXEC` socketpair EOF for parent-process exit lifetime),
/// warms public tables once, emits `READY`, and serves `MSG_CHUNK_REQ` frames over FD 3.

///|
fn parse_nonneg_int(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    if acc > 214748364 {
      return None
    }
    acc = acc * 10 + (ch - 48)
  }
  Some(acc)
}

///|
fn send_error_best_effort(fd : Int, epoch : UInt64, msg : Bytes) -> Unit {
  match @mt.encode_frame(@mt.MSG_ERROR, epoch, 0U, 0, 0, msg) {
    Ok(frame) => {
      let _ = @mt.worker_write_all(fd, frame)
    }
    Err(_) => ()
  }
}

///|
fn main {
  let args = @env.args()
  let mut sock_fd = 3
  let mut worker_id = 0
  let mut expected_ppid = 0
  let mut i = 1
  while i + 1 < args.length() {
    let flag = args[i]
    let val = args[i + 1]
    if flag == "--sfmt-fd" {
      match parse_nonneg_int(val) {
        Some(v) => sock_fd = v
        None => return
      }
      i = i + 2
    } else if flag == "--worker-id" {
      match parse_nonneg_int(val) {
        Some(v) => worker_id = v
        None => return
      }
      i = i + 2
    } else if flag == "--ppid" {
      match parse_nonneg_int(val) {
        Some(v) => expected_ppid = v
        None => return
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }

  if sock_fd != 3 || expected_ppid <= 0 {
    return
  }
  let pid = @mt.worker_bootstrap(expected_ppid)

  // Compute live SHA-256 of this running executable (/proc/self/exe) and assert
  // all positive + negative public-table KATs fail-closed BEFORE emitting READY.
  let build_digest = match @mt.sfmt_self_exe_sha256() {
    Ok(d) => d
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"self_exe_sha256_failed")
      return
    }
  }
  let table_digest = match @mt.verify_public_tables_and_digest() {
    Ok(d) => d
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"public_table_kat_failed")
      return
    }
  }
  let ready_payload = match
    @mt.encode_ready_payload(worker_id, pid, build_digest, table_digest) {
    Ok(p) => p
    Err(_) => return
  }
  let ready_frame = match
    @mt.encode_frame(@mt.MSG_READY, 0UL, 0U, 0, 0, ready_payload) {
    Ok(f) => f
    Err(_) => return
  }
  match @mt.worker_write_all(sock_fd, ready_frame) {
    Ok(_) => ()
    Err(_) => return
  }

  // Serve typed Host -> Worker channel messages with pre-allocated reusable buffers
  // and chunk-level batch verification until Shutdown or parent EOF (E2 / R9).
  let session = @mt.WorkerIoSession::new()
  while true {
    match session.serve_once(sock_fd) {
      Ok(true) => ()
      Ok(false) => return
      Err((epoch, _err)) => {
        send_error_best_effort(sock_fd, epoch, b"invalid_host_to_worker_msg")
        return
      }
    }
  }
}
