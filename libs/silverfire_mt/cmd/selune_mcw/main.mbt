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

  // Serve chunk requests until MSG_SHUTDOWN or parent EOF.
  while true {
    let frame = match @mt.worker_read_frame(sock_fd) {
      Ok(None) => return
      Ok(Some(f)) => f
      Err(_) => {
        send_error_best_effort(sock_fd, 0UL, b"malformed_request_frame")
        return
      }
    }
    let hdr = frame.header
    if hdr.msg_type == @mt.MSG_SHUTDOWN {
      return
    }
    if hdr.msg_type != @mt.MSG_CHUNK_REQ {
      send_error_best_effort(sock_fd, hdr.epoch, b"unexpected_msg_type")
      return
    }
    let op = match @mt.MtOpKind::from_wire_tag(hdr.op_kind) {
      Some(o) => o
      None => {
        send_error_best_effort(sock_fd, hdr.epoch, b"unknown_op_kind")
        return
      }
    }
    let items = match @mt.decode_chunk_req_payload(frame.payload, hdr.item_count) {
      Ok(it) => it
      Err(_) => {
        send_error_best_effort(sock_fd, hdr.epoch, b"bad_chunk_payload")
        return
      }
    }
    let verdicts : Array[@mt.MtSlotVerdict] = Array(capacity=items.length())
    for idx = 0; idx < items.length(); idx = idx + 1 {
      let (code, payload) = @mt.eval_op_item(op, items[idx])
      verdicts.push({ slot: hdr.start_slot + idx, code, payload })
    }
    let resp_frame = match
      @mt.encode_chunk_resp_frame(hdr.epoch, hdr.op_kind, hdr.start_slot, verdicts) {
      Ok(f) => f
      Err(_) => {
        send_error_best_effort(sock_fd, hdr.epoch, b"encode_resp_failed")
        return
      }
    }
    match @mt.worker_write_all(sock_fd, resp_frame) {
      Ok(_) => ()
      Err(_) => return
    }
  }
}
