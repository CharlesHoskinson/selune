///|
/// End-to-End Whitebox Tests for Dreamscape v0.3.0 Native Authority CLI
/// (`SOL-V030-01`, `RB-01`, `RB-02`, `RB-09`, `DMT-001..031`).
///
/// Exercises `run_cli(...)` across EVERY native v0.3.0 command and Round-2/3 control:
///   1. `ca init --vault-locked` -> exit 1 fail-closed (`VAULT_LOCKED`)
///   2. `ca init` -> exit 0 + real X.509 v3 DER anchor persisted to `DIR/pki/`
///   3. `ca status` -> fresh reload across restart preserving pinned fingerprint
///   4. `tenant bootstrap` -> real X.509 chain + `@tenant_store.TenantStore` + idempotent retry
///      (2x identical -> exit 0) + changed-origin denial (`BOOTSTRAP_ORIGIN_MISMATCH` exit 2)
///   5. `enroll` (writer S1, writer S2, reader R1) -> real X.509 leaf + `@service.DreamscapeService`
///   6. `seat issue-batch --seats 6` -> real `pathLen=0` Coordinator CA, 0 Master sign calls
///   7. `renew` -> fresh-key PoP renewal, prior leaf deactivated, new leaf active
///   8. `transfer --from S1 --to S2` -> real certified holder transfer `epoch 0 -> 1`
///   9. `daemon serve` (`RB-01` live loop):
///      - Real two-process `run_cli(["daemon", "serve", ...])` with malformed client
///        `\x00\x00\x00\x02\xff\xff` followed by genuine PureEdDSA `context:recall` (`outcome_code == 0`)
///      - Unbounded (`max_requests = -1`) idle poll-timeout survival across >3x accept timeout
///  10. External vault CLI (`DREAMSCAPE_VAULT_CMD`) lock (exit 75 -> `VAULT_LOCKED`),
///      init (zero `custody.salt`), restart `ca status`, AND tampered `pki/cli_meta.txt`
///      `owner_principal` swap DENIED (`UNAUTHORIZED_CALLER` exit 3) (`SOL-V030-01`, `RB-09`)
///  11. Real concurrent two-process `ca init` race (`fork`) -> ONE identical fingerprint
///      and healthy `ca status` + `tenant bootstrap`, plus fail-closed missing `enrollment_registry.cbor`
///  12. Two-phase atomic `kg ingest --hydrate` (`DMT-027`, `SOL-V030-01`) with injected
///      hydration failure proving ZERO SSD generation advance
///  13. `migrate cutover` + complete post-cutover legacy guard (`RB-02`): valid legacy HMAC
///      `setup --register-mount` -> exit 3, bare `kg ingest` -> exit 3 (generation unchanged),
///      `context recall --issue-lease` -> exit 5, `flush`/`purge`/`context pin`/`context hydrate`/
///      `context fence`/`stage`/`checkpoint` -> exit 3 or 5 with zero state mutation.

///|
extern "c" fn ffi_v030_fork() -> Int = "fork"

///|
#borrow(status)
extern "c" fn ffi_v030_waitpid(
  pid : Int,
  status : FixedArray[Int],
  options : Int,
) -> Int = "waitpid"

///|
extern "c" fn ffi_v030_usleep(usec : Int) -> Int = "usleep"

///|
extern "c" fn ffi_v030_underscore_exit(code : Int) -> Unit = "_exit"

///|
extern "c" fn ffi_v030_kill(pid : Int, sig : Int) -> Int = "kill"

///|
#borrow(name, val)
extern "c" fn ffi_v030_setenv(
  name : Bytes,
  val : Bytes,
  overwrite : Int,
) -> Int = "ds_test_setenv"

///|
#borrow(name)
extern "c" fn ffi_v030_unsetenv(name : Bytes) -> Int = "ds_test_unsetenv"

///|
fn v030_cstr(s : String) -> Bytes {
  let raw = @utf8.encode(s[:])
  Bytes::makei(raw.length() + 1, fn(i) {
    if i < raw.length() { raw[i] } else { b'\x00' }
  })
}

///|
fn v030_set_env(name : String, val : String) -> Unit {
  ignore(ffi_v030_setenv(v030_cstr(name), v030_cstr(val), 1))
}

///|
fn v030_unset_env(name : String) -> Unit {
  ignore(ffi_v030_unsetenv(v030_cstr(name)))
}

///|
fn v030_wait_exit_code(pid : Int) -> Int {
  let st : FixedArray[Int] = FixedArray::make(1, 0)
  ignore(ffi_v030_waitpid(pid, st, 0))
  let w = st[0]
  if (w & 0x7F) == 0 {
    (w >> 8) & 0xFF
  } else {
    -(w & 0x7F)
  }
}

///|
fn v030_rm_tmp_tree(path : String) -> Unit {
  if str_starts_with(path, "/tmp/selune-v030-cli-wbtest-") ||
    str_starts_with(path, "/dev/shm/selune-v030-cli-wbtest-") ||
    str_starts_with(path, "/mnt/ai-scratch/selune-v030-cli-wbtest-") ||
    str_starts_with(path, "/tmp/selune-ux-") ||
    str_starts_with(path, "/dev/shm/selune-ux-") ||
    str_starts_with(path, "/mnt/ai-scratch/selune-ux-") {
    ignore(@ramdisk.run_argv(["rm", "-rf", path]))
  }
}

///|
fn v030_extract_json_str(json_text : String, key : String) -> String {
  let parsed = try @json.parse(json_text) catch {
    _ => return ""
  }
  match parsed {
    Object(m) =>
      match m.get(key) {
        Some(String(s)) => s
        _ => ""
      }
    _ => ""
  }
}

///|
fn v030_extract_json_bool(json_text : String, key : String) -> Bool? {
  let parsed = try @json.parse(json_text) catch {
    _ => return None
  }
  match parsed {
    Object(m) =>
      match m.get(key) {
        Some(True) => Some(true)
        Some(False) => Some(false)
        _ => None
      }
    _ => None
  }
}

///|
fn v030_extract_json_num(json_text : String, key : String) -> Int64? {
  let parsed = try @json.parse(json_text) catch {
    _ => return None
  }
  match parsed {
    Object(m) =>
      match m.get(key) {
        Some(Number(n, ..)) => Some(n.to_int64())
        _ => None
      }
    _ => None
  }
}

///|
/// Helper client executing one real AF_UNIX + wire v2 + PureEdDSA `context:recall`
/// round-trip against a live `daemon serve` socket. Returns `Ok(())` on `outcome_code == 0`.
fn v030_run_live_recall_client(
  sock_path : String,
  state_dir : String,
  inst_hex : String,
  tenant : String,
  workspace : String,
  session_label : String,
) -> Result[Unit, String] {
  let cli_fd = match @service.unix_connect(sock_path) {
    Ok(fd) => fd
    Err(e) => return Err("unix_connect failed: " + e)
  }
  defer @service.unix_close(cli_fd)
  let hello_payload = match
    @service.encode_wire_hello({
      client_versions: [@contracts.DREAMSCAPE_WIRE_V2],
      max_frame_bytes: 65536,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
    }) {
    Ok(b) => b
    Err(d) => return Err("encode_wire_hello: " + d.error_code)
  }
  match @service.socket_send_frame(cli_fd, hello_payload, 65536) {
    Ok(_) => ()
    Err(d) => return Err("send hello: " + d.error_code)
  }
  let hello_ok_bytes = match @service.socket_recv_frame(cli_fd, 65536, 4000) {
    Ok(b) => b
    Err(d) => return Err("recv hello_ok: " + d.error_code)
  }
  let hello_ok = match
    @service.decode_wire_message(hello_ok_bytes, None, 65536) {
    Ok(@service.WireMessage::HelloOk(ok)) => ok
    Ok(_) => return Err("expected HelloOk")
    Err(d) => return Err("decode hello_ok: " + d.error_code)
  }
  if hello_ok.selected_version != @contracts.DREAMSCAPE_WIRE_V2 ||
    hello_ok.challenge.length() != 32 {
    return Err("invalid HelloOk version or challenge length")
  }
  let r_kv = match
    v030_parse_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, session_label),
    ) {
    Ok(m) => m
    Err(e) => return Err("session meta: " + e)
  }
  let r_sid = match
    @pki.hex_to_bytes(r_kv.get("session_id_hex").unwrap_or("")) {
    Ok(b) => b
    Err(_) => return Err("bad session_id_hex")
  }
  let r_cert = match
    @pki.hex_to_bytes(r_kv.get("cert_sha256_hex").unwrap_or("")) {
    Ok(b) => b
    Err(_) => return Err("bad cert_sha256_hex")
  }
  let r_seed = match
    @service.fs_read_file(
      v030_session_seed_path(state_dir, tenant, workspace, session_label),
      128,
    ) {
    Ok(b) => b
    Err(e) => return Err("read seed: " + e)
  }
  let args_cbor = match
    @service.cbor_encode(
      @service.CborValue::CArray([
        @service.CborValue::CText("context:recall:" + workspace),
      ]),
    ) {
    Ok(b) => b
    Err(e) => return Err("args cbor: " + e)
  }
  let req_id = match @pki.pki_os_getrandom(16) {
    Ok(b) => b
    Err(_) => return Err("getrandom req_id")
  }
  let inst_bytes = match @pki.hex_to_bytes(inst_hex) {
    Ok(b) => b
    Err(_) => return Err("bad inst_hex")
  }
  let now_s = v030_now_utc_s()
  let req_body : @service.RequestBody = {
    instance_id: inst_bytes,
    cert_der_sha256: r_cert,
    session_id: r_sid,
    connection_challenge: hello_ok.challenge,
    request_id: req_id,
    operation: { capability_bit: 0, command_verb: "context:recall" },
    target: {
      tenant,
      workspace: Some(workspace),
      kind: @service.TARGET_KIND_WORKSPACE,
      resource_id: None,
    },
    args_sha256: @pki.sha256(args_cbor),
    expires_utc_s: now_s + 60L,
    lease_id: None,
    approval_sha256: None,
    share_sha256: None,
  }
  let req_body_bytes = match @service.encode_request_body(req_body) {
    Ok(b) => b
    Err(d) => return Err("encode req body: " + d.error_code)
  }
  let req_env = match
    @service.sign_canonical_envelope(
      @service.DOMAIN_REQUEST_V1,
      req_body_bytes,
      r_seed,
    ) {
    Ok(env) => env
    Err(d) => return Err("sign req env: " + d.error_code)
  }
  let req_env_cbor = match @service.encode_signed_envelope(req_env) {
    Ok(b) => b
    Err(d) => return Err("encode req env: " + d.error_code)
  }
  let req_payload = match
    @service.encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
      request_id: req_id,
      envelope_cbor: req_env_cbor,
      args_cbor,
      trace_id: Some("trace-live-daemon-loop"),
    }) {
    Ok(b) => b
    Err(d) => return Err("encode wire req: " + d.error_code)
  }
  match @service.socket_send_frame(cli_fd, req_payload, 65536) {
    Ok(_) => ()
    Err(d) => return Err("send req: " + d.error_code)
  }
  let reply_bytes = match @service.socket_recv_frame(cli_fd, 65536, 4000) {
    Ok(b) => b
    Err(d) => return Err("recv reply: " + d.error_code)
  }
  match
    @service.decode_wire_message(
      reply_bytes,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65536,
    ) {
    Ok(@service.WireMessage::ResultMsg(res)) =>
      if res.outcome_code != 0 {
        Err("unexpected outcome_code=" + res.outcome_code.to_string())
      } else if res.request_id != req_id {
        Err("request_id mismatch")
      } else if res.receipt_digest_hex is None {
        Err("missing receipt_digest_hex")
      } else {
        Ok(())
      }
    Ok(@service.WireMessage::ErrorMsg(err)) =>
      Err("daemon ErrorMsg: " + err.error_code + " " + err.redacted_message)
    Ok(_) => Err("unexpected wire message variant")
    Err(d) => Err("decode reply: " + d.error_code)
  }
}

///|
fn v030_wait_for_socket(sock_path : String, max_wait_ms : Int) -> Bool {
  let mut waited = 0
  while waited < max_wait_ms {
    if @service.fs_exists(sock_path) {
      return true
    }
    ignore(ffi_v030_usleep(20000))
    waited = waited + 20
  }
  @service.fs_exists(sock_path)
}

///|
test "v030_cli_ca_tenant_enroll_seats_renew_transfer_and_live_daemon_loop_e2e" {
  let tag = test_unique_tag()
  let dir = "/tmp/selune-v030-cli-wbtest-auth-" + tag
  let sock_path = "/tmp/selune-v030-cli-wbtest-sock-" + tag + ".sock"
  let idle_sock = "/tmp/selune-v030-cli-wbtest-idle-" + tag + ".sock"
  let alt_mount = "/tmp/selune-v030-cli-wbtest-altmnt-" + tag
  defer {
    @service.fs_unlink(sock_path)
    @service.fs_unlink(idle_sock)
    v030_rm_tmp_tree(dir)
    v030_rm_tmp_tree(alt_mount)
  }

  // 1. Locked vault `ca init --vault-locked` MUST fail closed with exit 1 (`VAULT_LOCKED`)
  //    and persist ZERO TrustStore or Master anchor files.
  let locked_dir = dir + "-locked"
  defer v030_rm_tmp_tree(locked_dir)
  let init_locked = run_cli([
    "ca", "init", "--state-dir", locked_dir, "--vault-locked", "--json",
  ])
  assert_eq(init_locked.exit_code, 1, msg=init_locked.stderr)
  assert_true(str_contains(init_locked.stderr, "VAULT_LOCKED"))
  assert_false(@service.fs_exists(v030_master_der_path(locked_dir)))
  assert_false(
    @service.fs_exists(
      @ramdisk.path_join(v030_pki_dir(locked_dir), "trust_store.cbor"),
    ),
  )

  // 2. Real `ca init` -> exit 0 + REAL X.509 v3 DER anchor persisted to `DIR/pki/`.
  let inst_hex = "0123456789abcdef0123456789abcdef"
  let init_ok = run_cli([
    "ca", "init", "--state-dir", dir, "--instance-id", inst_hex, "--json",
  ])
  assert_eq(init_ok.exit_code, 0, msg=init_ok.stderr)
  assert_eq(v030_extract_json_bool(init_ok.stdout, "ok"), Some(true))
  let anchor_fp = v030_extract_json_str(init_ok.stdout, "anchor_fingerprint")
  assert_true(@pki.is_exact_lower_hex(anchor_fp, 64))
  assert_eq(v030_extract_json_num(init_ok.stdout, "trust_epoch"), Some(1L))
  assert_eq(v030_extract_json_num(init_ok.stdout, "active_anchor_count"), Some(1L))
  assert_true(@service.fs_exists(v030_master_der_path(dir)))

  // Verify the persisted `master.der` is a REAL canonical X.509 v3 Ed25519 certificate!
  let master_der = @service.fs_read_file(v030_master_der_path(dir), 65536).unwrap()
  let parsed_master = @pki.parse_dreamscape_cert(master_der).unwrap()
  assert_eq(parsed_master.der_sha256_hex, anchor_fp)
  assert_eq(parsed_master.capabilities.role, @pki.PkiRole::Master)

  // 3. `ca status` -> fresh reload from disk across restart preserves exact pinned fingerprint!
  let status_ok = run_cli(["ca", "status", "--state-dir", dir, "--json"])
  assert_eq(status_ok.exit_code, 0, msg=status_ok.stderr)
  assert_eq(v030_extract_json_str(status_ok.stdout, "anchor_fingerprint"), anchor_fp)
  assert_eq(v030_extract_json_str(status_ok.stdout, "instance_id"), inst_hex)
  assert_eq(v030_extract_json_num(status_ok.stdout, "trust_epoch"), Some(1L))
  assert_eq(v030_extract_json_num(status_ok.stdout, "active_anchor_count"), Some(1L))

  // 4. `tenant bootstrap` idempotent retry (`SOL-V030-01` bullet 2):
  //    Calling twice with IDENTICAL args exits 0 both times; changing origin exits 2 `BOOTSTRAP_ORIGIN_MISMATCH`!
  let bs_ok1 = run_cli([
    "tenant", "bootstrap", "--state-dir", dir, "--tenant", "pfm",
    "--workspace", "pfm", "--ssd-only", "--json",
  ])
  assert_eq(bs_ok1.exit_code, 0, msg=bs_ok1.stderr)
  assert_eq(v030_extract_json_bool(bs_ok1.stdout, "chain_verified"), Some(true))
  assert_eq(v030_extract_json_bool(bs_ok1.stdout, "ssd_only"), Some(true))
  assert_eq(v030_extract_json_bool(bs_ok1.stdout, "idempotent_replay"), Some(false))
  let genesis_hash = v030_extract_json_str(bs_ok1.stdout, "genesis_anchor_hash")
  assert_true(@pki.is_exact_lower_hex(genesis_hash, 64))

  let bs_ok2 = run_cli([
    "tenant", "bootstrap", "--state-dir", dir, "--tenant", "pfm",
    "--workspace", "pfm", "--ssd-only", "--json",
  ])
  assert_eq(bs_ok2.exit_code, 0, msg=bs_ok2.stderr)
  assert_eq(v030_extract_json_bool(bs_ok2.stdout, "idempotent_replay"), Some(true))
  assert_eq(
    v030_extract_json_str(bs_ok2.stdout, "genesis_anchor_hash"),
    genesis_hash,
  )

  @ramdisk.mkdir_p(alt_mount, mode=0o755).unwrap()
  let bs_changed = run_cli([
    "tenant", "bootstrap", "--state-dir", dir, "--tenant", "pfm",
    "--workspace", "pfm", "--mount", alt_mount, "--json",
  ])
  assert_eq(bs_changed.exit_code, 2, msg=bs_changed.stderr)
  assert_true(str_contains(bs_changed.stderr, "BOOTSTRAP_ORIGIN_MISMATCH"))

  // 5. `enroll` writer S1, writer S2, and reader R1 via real X.509 chains + SQLite WAL service.
  let enroll_s1 = run_cli([
    "enroll", "--state-dir", dir, "--tenant", "pfm", "--workspace", "pfm",
    "--session", "codex-s1", "--role", "writer", "--json",
  ])
  assert_eq(enroll_s1.exit_code, 0, msg=enroll_s1.stderr)
  assert_eq(v030_extract_json_bool(enroll_s1.stdout, "service_enrolled"), Some(true))
  assert_eq(
    v030_extract_json_bool(enroll_s1.stdout, "workspace_registered_as_holder"),
    Some(true),
  )

  let enroll_s2 = run_cli([
    "enroll", "--state-dir", dir, "--tenant", "pfm", "--workspace", "pfm",
    "--session", "muse-s2", "--role", "writer", "--json",
  ])
  assert_eq(enroll_s2.exit_code, 0, msg=enroll_s2.stderr)
  assert_eq(v030_extract_json_bool(enroll_s2.stdout, "service_enrolled"), Some(true))
  assert_eq(
    v030_extract_json_bool(enroll_s2.stdout, "workspace_registered_as_holder"),
    Some(false),
  )

  let enroll_r1 = run_cli([
    "enroll", "--state-dir", dir, "--tenant", "pfm", "--workspace", "pfm",
    "--session", "reader-r1", "--role", "reader", "--json",
  ])
  assert_eq(enroll_r1.exit_code, 0, msg=enroll_r1.stderr)
  let r1_cert_hex = v030_extract_json_str(enroll_r1.stdout, "cert_sha256")
  assert_true(@pki.is_exact_lower_hex(r1_cert_hex, 64))

  // 6. `seat issue-batch --seats 6` -> Coordinator CA (`pathLen=0`) issues 6 seats with 0 Master signs!
  let batch_ok = run_cli([
    "seat", "issue-batch", "--state-dir", dir, "--tenant", "pfm",
    "--workspace", "pfm", "--seats", "6", "--json",
  ])
  assert_eq(batch_ok.exit_code, 0, msg=batch_ok.stderr)
  assert_eq(v030_extract_json_num(batch_ok.stdout, "seats_issued"), Some(6L))
  assert_eq(v030_extract_json_num(batch_ok.stdout, "master_sign_calls"), Some(0L))
  assert_eq(v030_extract_json_num(batch_ok.stdout, "coordinator_sign_calls"), Some(6L))

  // 7. `renew` -> fresh-key PoP renewal mints a new leaf and deactivates prior leaf!
  let renew_ok = run_cli([
    "renew", "--state-dir", dir, "--tenant", "pfm", "--workspace", "pfm",
    "--session", "reader-r1", "--json",
  ])
  assert_eq(renew_ok.exit_code, 0, msg=renew_ok.stderr)
  let renewed_cert_hex = v030_extract_json_str(renew_ok.stdout, "new_cert_sha256")
  assert_true(@pki.is_exact_lower_hex(renewed_cert_hex, 64))
  assert_true(renewed_cert_hex != r1_cert_hex)
  assert_eq(v030_extract_json_bool(renew_ok.stdout, "prior_active"), Some(false))
  assert_eq(v030_extract_json_bool(renew_ok.stdout, "new_active"), Some(true))
  let reg_reloaded = @pki.EnrollmentRegistry::load_from_dir(v030_pki_dir(dir)).unwrap()
  assert_false(reg_reloaded.has_active_issuance(r1_cert_hex))
  assert_true(reg_reloaded.has_active_issuance(renewed_cert_hex))

  // 8. `transfer --from codex-s1 --to muse-s2` -> real certified holder transfer `epoch 0 -> 1`!
  let xfer_ok = run_cli([
    "transfer", "--state-dir", dir, "--tenant", "pfm", "--workspace", "pfm",
    "--from", "codex-s1", "--to", "muse-s2", "--json",
  ])
  assert_eq(xfer_ok.exit_code, 0, msg=xfer_ok.stderr)
  assert_eq(v030_extract_json_num(xfer_ok.stdout, "previous_epoch"), Some(0L))
  assert_eq(v030_extract_json_num(xfer_ok.stdout, "new_epoch"), Some(1L))
  let new_k15_head = v030_extract_json_str(xfer_ok.stdout, "new_k15_head_sha256")
  assert_true(@pki.is_exact_lower_hex(new_k15_head, 64))
  assert_true(new_k15_head != genesis_hash)

  let meta = v030_load_cli_meta(dir).unwrap()
  let svc_check = v030_open_service(dir, meta, v030_now_utc_s()).unwrap()
  let ws_after = svc_check.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_after.holder_epoch, 1L)
  assert_eq(ws_after.active_holder_id, "muse-s2")
  svc_check.close()

  // 9a. `RB-01` LIVE REAL `handle_daemon_serve` loop via `run_cli`:
  //     Client 1 sends malformed bytes `\x00\x00\x00\x02\xff\xff` -> daemon rejects & STAYS ALIVE!
  //     Client 2 sends genuine PureEdDSA-signed `context:recall` (using CLI-enrolled `reader-r1`
  //     cert with `cli-enroll-...` launch_id) -> daemon dispatches with `outcome_code == 0`!
  @service.fs_unlink(sock_path)
  let client_pid = ffi_v030_fork()
  assert_true(client_pid >= 0)
  if client_pid == 0 {
    if !v030_wait_for_socket(sock_path, 4000) {
      ffi_v030_underscore_exit(11)
    }
    // Malformed client 1: `\x00\x00\x00\x02\xff\xff` (reproduces Fable RB-01 item 2!)
    match @service.unix_connect(sock_path) {
      Ok(bad_fd) => {
        let bad_bytes = Bytes::from_array([
          b'\x00', b'\x00', b'\x00', b'\x02', b'\xff', b'\xff',
        ])
        ignore(@service.unix_write_all(bad_fd, bad_bytes))
        @service.unix_close(bad_fd)
      }
      Err(_) => ffi_v030_underscore_exit(12)
    }
    ignore(ffi_v030_usleep(40000))
    // Genuine signed client 2 (`reader-r1` -> reproduces & closes Fable RB-01 item 1!)
    match
      v030_run_live_recall_client(
        sock_path, dir, inst_hex, "pfm", "pfm", "reader-r1",
      ) {
      Ok(_) => ffi_v030_underscore_exit(0)
      Err(_) => ffi_v030_underscore_exit(13)
    }
  }
  let daemon_live = run_cli([
    "daemon", "serve", "--socket", sock_path, "--state-dir", dir,
    "--max-requests", "1", "--accept-timeout-ms", "5000", "--io-timeout-ms",
    "5000", "--json",
  ])
  let client_rc = v030_wait_exit_code(client_pid)
  assert_eq(client_rc, 0, msg="live daemon client failed with rc=" + client_rc.to_string())
  assert_eq(daemon_live.exit_code, 0, msg=daemon_live.stderr)
  assert_eq(v030_extract_json_num(daemon_live.stdout, "requests_served"), Some(1L))
  assert_eq(v030_extract_json_num(daemon_live.stdout, "requests_rejected"), Some(1L))
  assert_eq(
    v030_extract_json_num(daemon_live.stdout, "last_peer_uid"),
    Some(@service.os_current_peer().uid),
  )
  assert_false(@service.fs_exists(sock_path))

  // 9b. `RB-01` item 3: Unbounded daemon (`max_requests = -1`) MUST NOT exit on idle accept timeout!
  @service.fs_unlink(idle_sock)
  let daemon_pid = ffi_v030_fork()
  assert_true(daemon_pid >= 0)
  if daemon_pid == 0 {
    let out = run_cli([
      "daemon", "serve", "--socket", idle_sock, "--state-dir", dir,
      "--accept-timeout-ms", "80", "--io-timeout-ms", "3000", "--json",
    ])
    ffi_v030_underscore_exit(out.exit_code)
  }
  assert_true(v030_wait_for_socket(idle_sock, 3000))
  // Sleep > 3x accept timeout (300ms > 3 * 80ms) while idle!
  ignore(ffi_v030_usleep(300000))
  // Daemon MUST still be alive and serve a genuine PureEdDSA request cleanly!
  match
    v030_run_live_recall_client(
      idle_sock, dir, inst_hex, "pfm", "pfm", "reader-r1",
    ) {
    Ok(_) => ()
    Err(e) => {
      ignore(ffi_v030_kill(daemon_pid, 15))
      ignore(v030_wait_exit_code(daemon_pid))
      abort("unbounded daemon died during idle timeout: " + e)
    }
  }
  ignore(ffi_v030_kill(daemon_pid, 15))
  ignore(v030_wait_exit_code(daemon_pid))
  @service.fs_unlink(idle_sock)
}

///|
test "v030_cli_external_vault_cmd_locked_restart_and_cli_meta_tamper_denied" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-v030-cli-wbtest-extvault-" + tag
  let vault_dir = root + "/vault_store"
  let state_dir = root + "/state"
  let script_path = root + "/mock_vault.sh"
  let lock_flag = vault_dir + "/LOCKED"
  defer {
    v030_unset_env("DREAMSCAPE_VAULT_CMD")
    v030_rm_tmp_tree(root)
  }

  @ramdisk.mkdir_p(vault_dir, mode=0o700).unwrap()
  let script_body =
    "#!/bin/sh\n" +
    "set -eu\n" +
    "STATE_DIR=\"$1\"\n" +
    "shift\n" +
    "SUBCMD=\"$1\"\n" +
    "shift\n" +
    "if [ -f \"$STATE_DIR/LOCKED\" ]; then\n" +
    "  exit 75\n" +
    "fi\n" +
    "case \"$SUBCMD\" in\n" +
    "  status)\n" +
    "    exit 0\n" +
    "    ;;\n" +
    "  pubkey)\n" +
    "    LABEL=\"\"\n" +
    "    while [ \"$#\" -gt 0 ]; do\n" +
    "      case \"$1\" in\n" +
    "        --label) LABEL=\"$2\"; shift 2 ;;\n" +
    "        --role) shift 2 ;;\n" +
    "        *) shift ;;\n" +
    "      esac\n" +
    "    done\n" +
    "    KEY_FILE=\"$STATE_DIR/key-${LABEL}.der\"\n" +
    "    if [ ! -f \"$KEY_FILE\" ]; then\n" +
    "      openssl genpkey -algorithm ED25519 -outform DER -out \"$KEY_FILE\" 2>/dev/null\n" +
    "    fi\n" +
    "    openssl pkey -inform DER -in \"$KEY_FILE\" -pubout -outform DER 2>/dev/null | tail -c 32 | od -An -tx1 | tr -d ' \\n'\n" +
    "    printf '\\n'\n" +
    "    ;;\n" +
    "  sign)\n" +
    "    LABEL=\"\"\n" +
    "    while [ \"$#\" -gt 0 ]; do\n" +
    "      case \"$1\" in\n" +
    "        --label) LABEL=\"$2\"; shift 2 ;;\n" +
    "        --role|--purpose) shift 2 ;;\n" +
    "        *) shift ;;\n" +
    "      esac\n" +
    "    done\n" +
    "    KEY_FILE=\"$STATE_DIR/key-${LABEL}.der\"\n" +
    "    [ -f \"$KEY_FILE\" ] || exit 2\n" +
    "    TMP_IN=\"$STATE_DIR/in-$$.bin\"\n" +
    "    cat > \"$TMP_IN\"\n" +
    "    openssl pkeyutl -sign -inkey \"$KEY_FILE\" -keyform DER -rawin -in \"$TMP_IN\" 2>/dev/null | od -An -tx1 | tr -d ' \\n'\n" +
    "    rm -f \"${TMP_IN:?}\"\n" +
    "    printf '\\n'\n" +
    "    ;;\n" +
    "  *)\n" +
    "    exit 2\n" +
    "    ;;\n" +
    "esac\n"
  @service.fs_atomic_write(script_path, @utf8.encode(script_body[:]), 0o700).unwrap()
  v030_set_env("DREAMSCAPE_VAULT_CMD", script_path + " " + vault_dir)

  // 1. Locked external vault (exit 75) MUST fail closed with exit 1 `VAULT_LOCKED`!
  @service.fs_atomic_write(lock_flag, @utf8.encode("1"[:]), 0o600).unwrap()
  let locked_out = run_cli([
    "ca", "init", "--state-dir", state_dir, "--owner-principal",
    "uid:1000:ext-owner", "--json",
  ])
  assert_eq(locked_out.exit_code, 1, msg=locked_out.stderr)
  assert_true(str_contains(locked_out.stderr, "VAULT_LOCKED"))
  assert_false(@service.fs_exists(v030_master_der_path(state_dir)))

  // 2. Unlock external vault -> `ca init` succeeds with ZERO `custody.salt` on disk!
  @service.fs_unlink(lock_flag)
  let init_ok = run_cli([
    "ca", "init", "--state-dir", state_dir, "--owner-principal",
    "uid:1000:ext-owner", "--json",
  ])
  assert_eq(init_ok.exit_code, 0, msg=init_ok.stderr)
  assert_eq(
    v030_extract_json_str(init_ok.stdout, "vault_provider"),
    "external_vault_cli",
  )
  let fp = v030_extract_json_str(init_ok.stdout, "anchor_fingerprint")
  assert_true(@pki.is_exact_lower_hex(fp, 64))
  // Zero local signing seed salt created!
  assert_false(
    @service.fs_exists(
      @ramdisk.path_join(v030_vault_signer_dir(state_dir), "custody.salt"),
    ),
  )

  // 3. Restart `ca status` & `tenant bootstrap` + `seat issue-batch` through external vault!
  let st_ok = run_cli(["ca", "status", "--state-dir", state_dir, "--json"])
  assert_eq(st_ok.exit_code, 0, msg=st_ok.stderr)
  assert_eq(v030_extract_json_str(st_ok.stdout, "anchor_fingerprint"), fp)
  assert_eq(
    v030_extract_json_str(st_ok.stdout, "owner_principal"),
    "uid:1000:ext-owner",
  )

  let bs_ok = run_cli([
    "tenant", "bootstrap", "--state-dir", state_dir, "--tenant", "extt",
    "--workspace", "extw", "--ssd-only", "--json",
  ])
  assert_eq(bs_ok.exit_code, 0, msg=bs_ok.stderr)

  let batch_ok = run_cli([
    "seat", "issue-batch", "--state-dir", state_dir, "--tenant", "extt",
    "--workspace", "extw", "--seats", "2", "--json",
  ])
  assert_eq(batch_ok.exit_code, 0, msg=batch_ok.stderr)
  assert_eq(v030_extract_json_num(batch_ok.stdout, "seats_issued"), Some(2L))
  assert_eq(v030_extract_json_num(batch_ok.stdout, "master_sign_calls"), Some(0L))

  // 4. `RB-09` Fable `zzprobe_rb09_cli_meta_owner_swap` control:
  //    Tampering `pki/cli_meta.txt` `owner_principal` MUST be rejected (exit 3 `UNAUTHORIZED_CALLER`)!
  let orig_meta = v030_load_cli_meta(state_dir).unwrap()
  v030_save_cli_meta(state_dir, {
    ..orig_meta,
    owner_principal: "mallory-not-the-owner",
  }).unwrap()
  let evil_bs = run_cli([
    "tenant", "bootstrap", "--state-dir", state_dir, "--tenant", "evil",
    "--workspace", "evil", "--ssd-only", "--json",
  ])
  assert_eq(evil_bs.exit_code, 3, msg=evil_bs.stderr)
  assert_true(str_contains(evil_bs.stderr, "UNAUTHORIZED_CALLER"))

  let evil_status = run_cli(["ca", "status", "--state-dir", state_dir, "--json"])
  assert_eq(evil_status.exit_code, 3, msg=evil_status.stderr)
  assert_true(str_contains(evil_status.stderr, "UNAUTHORIZED_CALLER"))

  // Restore clean meta and verify fail-closed when `enrollment_registry.cbor` is missing!
  v030_save_cli_meta(state_dir, orig_meta).unwrap()
  @service.fs_unlink(
    @ramdisk.path_join(v030_pki_dir(state_dir), "enrollment_registry.cbor"),
  )
  let enroll_missing_reg = run_cli([
    "enroll", "--state-dir", state_dir, "--tenant", "extt", "--workspace",
    "extw", "--session", "s-missing", "--role", "reader", "--json",
  ])
  assert_eq(enroll_missing_reg.exit_code, 1, msg=enroll_missing_reg.stderr)
}

///|
test "v030_cli_concurrent_ca_init_two_processes_single_fingerprint" {
  let tag = test_unique_tag()
  let base = "/tmp/selune-v030-cli-wbtest-race-" + tag
  defer v030_rm_tmp_tree(base)
  @ramdisk.mkdir_p(base, mode=0o700).unwrap()

  // Run 5 independent real two-process concurrent `ca init` races (`RB-09` item 1).
  for round = 0; round < 5; round = round + 1 {
    let race_dir = base + "/r" + round.to_string()
    let child_out_path = base + "/r" + round.to_string() + ".child.json"
    let pid = ffi_v030_fork()
    assert_true(pid >= 0)
    if pid == 0 {
      let c_out = run_cli(["ca", "init", "--state-dir", race_dir, "--json"])
      ignore(
        @service.fs_atomic_write(
          child_out_path,
          @utf8.encode(c_out.stdout[:]),
          0o600,
        ),
      )
      ffi_v030_underscore_exit(c_out.exit_code)
    }
    let p_out = run_cli(["ca", "init", "--state-dir", race_dir, "--json"])
    let c_rc = v030_wait_exit_code(pid)
    assert_eq(p_out.exit_code, 0, msg="parent ca init failed: " + p_out.stderr)
    assert_eq(c_rc, 0, msg="child ca init failed with rc=" + c_rc.to_string())
    let c_raw = @service.fs_read_file(child_out_path, 65536).unwrap()
    let c_json = @service.utf8_to_str(c_raw).unwrap()
    let p_fp = v030_extract_json_str(p_out.stdout, "anchor_fingerprint")
    let c_fp = v030_extract_json_str(c_json, "anchor_fingerprint")
    assert_true(@pki.is_exact_lower_hex(p_fp, 64))
    assert_eq(p_fp, c_fp)

    // Both `ca status` and `tenant bootstrap` MUST succeed with that exact single anchor!
    let st = run_cli(["ca", "status", "--state-dir", race_dir, "--json"])
    assert_eq(st.exit_code, 0, msg=st.stderr)
    assert_eq(v030_extract_json_str(st.stdout, "anchor_fingerprint"), p_fp)

    let bs = run_cli([
      "tenant", "bootstrap", "--state-dir", race_dir, "--tenant", "t1",
      "--workspace", "w1", "--ssd-only", "--json",
    ])
    assert_eq(bs.exit_code, 0, msg=bs.stderr)
  }
}

///|
test "v030_cli_kg_ingest_hydrate_atomic_fault_and_complete_post_cutover_guard" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-v030-cli-wbtest-mig-" + tag
  let tmpfs_base = test_tmpfs_root("selune-v030-cli-wbtest-mig-mnt-" + tag)
  let state_root = root + "/state"
  let scratch_root = tmpfs_base + "/scratch"
  let scratch2 = tmpfs_base + "/scratch2"
  let kg_input1 = root + "/graph1.json"
  let kg_input2 = root + "/graph2.json"
  let stage_src = root + "/stage_src"
  let stage_dst = root + "/stage_dst"
  let ws = "ws-v030-hyd"
  let prev_state = cli_state_root_override.val
  let prev_mount = cli_scratch_mount_override.val
  let prev_mstat = cli_mount_stat_override.val
  let prev_hyd_fail = cli_kg_hydrate_fail_override.val
  cli_state_root_override.val = state_root
  cli_scratch_mount_override.val = scratch_root
  cli_mount_stat_override.val = None
  cli_kg_hydrate_fail_override.val = false
  defer {
    cli_state_root_override.val = prev_state
    cli_scratch_mount_override.val = prev_mount
    cli_mount_stat_override.val = prev_mstat
    cli_kg_hydrate_fail_override.val = prev_hyd_fail
    v030_rm_tmp_tree(root)
    v030_rm_tmp_tree(tmpfs_base)
  }

  @ramdisk.mkdir_p(state_root, mode=0o700).unwrap()
  @ramdisk.mkdir_p(scratch_root, mode=0o755).unwrap()
  @ramdisk.mkdir_p(scratch2, mode=0o755).unwrap()
  @ramdisk.mkdir_p(stage_src, mode=0o700).unwrap()

  // Register real Linux tmpfs scratch mount under `/tmp` via `setup --register-mount`.
  let live_st = @ramdisk.stat_mount(scratch_root).unwrap()
  assert_true(live_st.is_tmpfs)
  let reg_ack = sign_cli_owner_ack_json(
    SetupMount,
    scratch_root,
    live_st.total_bytes,
    NoSwap,
    "nonce-v030-reg-" + tag,
    cli_now_boottime_ms() + 600_000L,
  ).unwrap()
  cli_mount_stat_override.val = Some(live_st)
  let reg_res = run_cli([
    "setup", "--register-mount", "--mount", scratch_root, "--owner-ack", reg_ack,
    "--json",
  ])
  cli_mount_stat_override.val = None
  assert_eq(reg_res.exit_code, 0, msg=reg_res.stderr)

  // 1. Atomic `kg ingest --workspace ... --input ... --hydrate --json` (`DMT-027`).
  let graph_json1 =
    #|{
    #|  "ontology_version": 1,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2},
    #|    {"class_id": "Requirement", "parent_class_id": "Entity", "rank_cert": 1}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "depends_on", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "n1", "label": "DMT-027", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "n2", "label": "Hydrate", "kind": "Requirement", "classes": ["Requirement"]}
    #|  ],
    #|  "edges": [
    #|    {"src_id": "n1", "rel": "depends_on", "dst_id": "n2"}
    #|  ]
    #|}
  let graph_json2 =
    #|{
    #|  "ontology_version": 2,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2},
    #|    {"class_id": "Requirement", "parent_class_id": "Entity", "rank_cert": 1}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "depends_on", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "n1", "label": "DMT-027-v2", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "n2", "label": "Hydrate-v2", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "n3", "label": "Atomic-v2", "kind": "Requirement", "classes": ["Requirement"]}
    #|  ],
    #|  "edges": [
    #|    {"src_id": "n1", "rel": "depends_on", "dst_id": "n2"},
    #|    {"src_id": "n2", "rel": "depends_on", "dst_id": "n3"}
    #|  ]
    #|}
  @service.fs_atomic_write(kg_input1, @utf8.encode(graph_json1[:]), 0o600).unwrap()
  @service.fs_atomic_write(kg_input2, @utf8.encode(graph_json2[:]), 0o600).unwrap()

  let ingest_hyd1 = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_input1, "--hydrate", "--json",
  ])
  assert_eq(ingest_hyd1.exit_code, 0, msg=ingest_hyd1.stderr)
  assert_eq(v030_extract_json_num(ingest_hyd1.stdout, "generation"), Some(1L))
  let gen1_digest = v030_extract_json_str(ingest_hyd1.stdout, "graph_digest")
  assert_eq(v030_extract_json_bool(ingest_hyd1.stdout, "kg_hydrated"), Some(true))
  assert_eq(
    v030_extract_json_str(ingest_hyd1.stdout, "storage_origin"),
    "ram_tmpfs_projection",
  )
  let ram_kg_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(scratch_root, "context"), ws),
    "kg.sqlite",
  )
  assert_true(@ramdisk.is_file(ram_kg_path))
  assert_eq(@ramdisk.file_mode(ram_kg_path).unwrap() & 0o777, 0o400)

  // 2. `SOL-V030-01` bullet 3: Injected hydration failure MUST NOT advance SSD generation!
  cli_kg_hydrate_fail_override.val = true
  let ingest_fail = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_input2, "--hydrate", "--json",
  ])
  cli_kg_hydrate_fail_override.val = false
  assert_eq(ingest_fail.exit_code, 1, msg=ingest_fail.stderr)
  let ssd_db_check = @ramdisk.sql_open(workspace_kg_db_path(ws), read_only=true).unwrap()
  let ssd_meta_after_fail = @ramdisk.kg_read_meta(ssd_db_check, ws).unwrap().unwrap()
  ssd_db_check.close()
  assert_eq(ssd_meta_after_fail.generation, 1L)
  assert_eq(ssd_meta_after_fail.graph_digest, gen1_digest)

  // 3. Execute real on-disk `migrate cutover` against `state_root` (`RB-02`, `DMT-021`).
  let cutover_ok = run_cli([
    "migrate", "cutover", "--state-dir", state_root, "--json",
  ])
  assert_eq(cutover_ok.exit_code, 0, msg=cutover_ok.stderr)
  assert_eq(v030_extract_json_str(cutover_ok.stdout, "active_mode"), "v0.3.0")
  assert_true(@migration.is_v030_cutover_active_on_disk(state_root))
  assert_true(
    @service.fs_exists(@ramdisk.path_join(state_root, "format_version.v030.marker")),
  )

  // 4. `RB-02` Complete post-cutover legacy guard (reproducing Fable `zzprobe_rb02_unguarded_post_cutover`):
  // 4a. VALID signed legacy HMAC `--owner-ack` on `setup --register-mount` -> MUST exit 3!
  let st2 = @ramdisk.stat_mount(scratch2).unwrap()
  let valid_ack2 = sign_cli_owner_ack_json(
    SetupMount,
    scratch2,
    st2.total_bytes,
    NoSwap,
    "nonce-rb02-valid-" + tag,
    cli_now_boottime_ms() + 600_000L,
  ).unwrap()
  cli_mount_stat_override.val = Some(st2)
  let setup_post = run_cli([
    "setup", "--register-mount", "--mount", scratch2, "--owner-ack", valid_ack2,
    "--json",
  ])
  cli_mount_stat_override.val = None
  assert_eq(setup_post.exit_code, 3, msg=setup_post.stderr)

  // 4b. Bare uncredentialed `kg ingest` (EMPTY `--owner-ack`) -> MUST exit 3 with generation UNCHANGED!
  let bare_kg_post = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_input2, "--json",
  ])
  assert_eq(bare_kg_post.exit_code, 3, msg=bare_kg_post.stderr)
  let ssd_db_post = @ramdisk.sql_open(workspace_kg_db_path(ws), read_only=true).unwrap()
  let ssd_meta_post = @ramdisk.kg_read_meta(ssd_db_post, ws).unwrap().unwrap()
  ssd_db_post.close()
  assert_eq(ssd_meta_post.generation, 1L)
  assert_eq(ssd_meta_post.graph_digest, gen1_digest)

  // 4c. `context recall --issue-lease` -> MUST exit 5 (`LEASE_TAMPERED`) and NOT issue legacy lease!
  let recall_lease_post = run_cli([
    "context", "recall", "--workspace", ws, "--issue-lease", "--session",
    "s-fable", "--json",
  ])
  assert_eq(recall_lease_post.exit_code, 5, msg=recall_lease_post.stderr)

  // 4d. All other legacy mutation paths (`context pin`, `context hydrate`, `context fence`,
  //     `flush`, `purge`, `stage`, `checkpoint`) -> refused with exit 3 or 5 & zero mutation!
  let pin_denied = run_cli([
    "context", "pin", "--workspace", ws, "--record-id", "post-cutover-pin",
    "--title", "Blocked", "--body", "Must not commit", "--owner-ack",
    "legacy-hmac-tok", "--json",
  ])
  assert_eq(pin_denied.exit_code, 3, msg=pin_denied.stderr)
  assert_false(@ramdisk.is_file(workspace_authority_db_path(ws)))

  let hyd_denied = run_cli([
    "context", "hydrate", "--workspace", ws, "--mount", scratch_root, "--json",
  ])
  assert_eq(hyd_denied.exit_code, 3, msg=hyd_denied.stderr)

  let fence_denied = run_cli([
    "context", "fence", "--workspace", ws, "--session", "s-fable", "--event",
    "pre_compact", "--json",
  ])
  assert_eq(fence_denied.exit_code, 3, msg=fence_denied.stderr)

  let stage_denied = run_cli([
    "stage", "--origin", stage_src, "--dest", stage_dst, "--json",
  ])
  assert_eq(stage_denied.exit_code, 3, msg=stage_denied.stderr)

  let ckpt_denied = run_cli(["checkpoint", "--workspace", ws, "--json"])
  assert_eq(ckpt_denied.exit_code, 3, msg=ckpt_denied.stderr)

  let flush_ack_denied = run_cli([
    "flush", "--workspace", ws, "--owner-ack", "legacy-hmac-tok", "--json",
  ])
  assert_eq(flush_ack_denied.exit_code, 3, msg=flush_ack_denied.stderr)

  let flush_lease_denied = run_cli([
    "flush", "--workspace", ws, "--lease", "legacy-v02-lease", "--json",
  ])
  assert_eq(flush_lease_denied.exit_code, 5, msg=flush_lease_denied.stderr)

  let purge_lease_denied = run_cli([
    "purge", "--caches", "--confirm", "--mount", scratch_root, "--lease",
    "legacy-v02-lease", "--json",
  ])
  assert_eq(purge_lease_denied.exit_code, 5, msg=purge_lease_denied.stderr)

  let kg_reset_denied = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_input1,
    "--allow-empty-reset", "--owner-ack", "legacy-hmac-tok", "--json",
  ])
  assert_eq(kg_reset_denied.exit_code, 3, msg=kg_reset_denied.stderr)
}

///|
test "v030_cli_rb09_partial_state_delete_trust_store_fails_closed" {
  let tag = test_unique_tag()
  let dir = "/tmp/selune-v030-cli-wbtest-rb09-partial-" + tag
  defer v030_rm_tmp_tree(dir)

  // 1. Initialize real authority, bootstrap tenant, and enroll a session so
  //    `master.der`, `enrollment_registry.cbor`, `high_water.cbor`, `cli_meta.txt`,
  //    `vault_signer/custody.salt`, and `service/` all exist on disk.
  let init_ok = run_cli([
    "ca", "init", "--state-dir", dir, "--owner-principal", "real-owner", "--json",
  ])
  assert_eq(init_ok.exit_code, 0, msg=init_ok.stderr)
  let inst_hex = v030_extract_json_str(init_ok.stdout, "instance_id")
  assert_true(@pki.is_exact_lower_hex(inst_hex, 32))

  let bs_ok = run_cli([
    "tenant", "bootstrap", "--state-dir", dir, "--tenant", "t1", "--workspace",
    "w1", "--ssd-only", "--json",
  ])
  assert_eq(bs_ok.exit_code, 0, msg=bs_ok.stderr)

  let enr_ok = run_cli([
    "enroll", "--state-dir", dir, "--tenant", "t1", "--workspace", "w1",
    "--session", "s-keep", "--role", "reader", "--json",
  ])
  assert_eq(enr_ok.exit_code, 0, msg=enr_ok.stderr)

  let pki_dir = v030_pki_dir(dir)
  let ts_path = @ramdisk.path_join(pki_dir, "trust_store.cbor")
  let reg_path = @ramdisk.path_join(pki_dir, "enrollment_registry.cbor")
  let master_path = v030_master_der_path(dir)
  let master_before = @service.fs_read_file(master_path, 65536).unwrap()
  let reg_before = @service.fs_read_file(reg_path, 262144).unwrap()
  assert_true(reg_before.length() > 100)

  // 2. Subcase A: delete ONLY `pki/trust_store.cbor` -> `ca init --owner-principal mallory`
  //    MUST fail closed (exit 1 `TRUST_STORE_MISSING_OR_TAMPERED`) and leave
  //    `master.der` and `enrollment_registry.cbor` byte-for-byte untouched!
  @service.fs_unlink(ts_path)
  let attack_a = run_cli([
    "ca", "init", "--state-dir", dir, "--owner-principal", "mallory", "--json",
  ])
  assert_eq(attack_a.exit_code, 1, msg=attack_a.stderr)
  assert_true(str_contains(attack_a.stderr, "TRUST_STORE_MISSING_OR_TAMPERED"))
  assert_false(@service.fs_exists(ts_path))
  assert_eq(@service.fs_read_file(master_path, 65536).unwrap(), master_before)
  assert_eq(@service.fs_read_file(reg_path, 262144).unwrap(), reg_before)

  // 3. Subcase B (Fable Blocker #5 exact repro): delete `pki/trust_store.cbor` AND `service/` ->
  //    `ca init --owner-principal mallory --instance-id I` MUST STILL fail closed (exit 1)
  //    and leave `master.der` and `enrollment_registry.cbor` completely untouched!
  v030_rm_tmp_tree(v030_service_dir(dir))
  assert_false(@ramdisk.path_exists(v030_service_dir(dir)))
  let attack_b = run_cli([
    "ca", "init", "--state-dir", dir, "--owner-principal", "mallory",
    "--instance-id", inst_hex, "--json",
  ])
  assert_eq(attack_b.exit_code, 1, msg=attack_b.stderr)
  assert_true(str_contains(attack_b.stderr, "TRUST_STORE_MISSING_OR_TAMPERED"))
  assert_false(@service.fs_exists(ts_path))
  assert_eq(@service.fs_read_file(master_path, 65536).unwrap(), master_before)
  assert_eq(@service.fs_read_file(reg_path, 262144).unwrap(), reg_before)
}

///|
test "v030_cli_sol_concurrent_kg_ingest_hydrate_serializes_matching_pair" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-v030-cli-wbtest-kg-race-" + tag
  let state_root = root + "/state"
  let scratch_root = test_tmpfs_root("selune-v030-cli-wbtest-kg-race-mnt-" + tag)
  let kg_a = root + "/graph_a.json"
  let kg_b = root + "/graph_b.json"
  let child_out_path = root + "/child_kg.json"
  let ws = "ws-kg-concurrent"
  let prev_state = cli_state_root_override.val
  let prev_mount = cli_scratch_mount_override.val
  let prev_mstat = cli_mount_stat_override.val
  cli_state_root_override.val = state_root
  cli_scratch_mount_override.val = scratch_root
  cli_mount_stat_override.val = None
  defer {
    cli_state_root_override.val = prev_state
    cli_scratch_mount_override.val = prev_mount
    cli_mount_stat_override.val = prev_mstat
    v030_rm_tmp_tree(root)
    v030_rm_tmp_tree(scratch_root)
  }

  @ramdisk.mkdir_p(state_root, mode=0o700).unwrap()
  @ramdisk.mkdir_p(scratch_root, mode=0o755).unwrap()

  let live_st = @ramdisk.stat_mount(scratch_root).unwrap()
  assert_true(live_st.is_tmpfs)
  let reg_ack = sign_cli_owner_ack_json(
    SetupMount,
    scratch_root,
    live_st.total_bytes,
    NoSwap,
    "nonce-kgrace-reg-" + tag,
    cli_now_boottime_ms() + 600_000L,
  ).unwrap()
  cli_mount_stat_override.val = Some(live_st)
  let reg_res = run_cli([
    "setup", "--register-mount", "--mount", scratch_root, "--owner-ack", reg_ack,
    "--json",
  ])
  cli_mount_stat_override.val = None
  assert_eq(reg_res.exit_code, 0, msg=reg_res.stderr)

  let graph_a =
    #|{
    #|  "ontology_version": 1,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2},
    #|    {"class_id": "Requirement", "parent_class_id": "Entity", "rank_cert": 1}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "depends_on", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "a1", "label": "GraphA-1", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "a2", "label": "GraphA-2", "kind": "Requirement", "classes": ["Requirement"]}
    #|  ],
    #|  "edges": [
    #|    {"src_id": "a1", "rel": "depends_on", "dst_id": "a2"}
    #|  ]
    #|}
  let graph_b =
    #|{
    #|  "ontology_version": 2,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2},
    #|    {"class_id": "Requirement", "parent_class_id": "Entity", "rank_cert": 1}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "depends_on", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "b1", "label": "GraphB-1", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "b2", "label": "GraphB-2", "kind": "Requirement", "classes": ["Requirement"]},
    #|    {"node_id": "b3", "label": "GraphB-3", "kind": "Requirement", "classes": ["Requirement"]}
    #|  ],
    #|  "edges": [
    #|    {"src_id": "b1", "rel": "depends_on", "dst_id": "b2"},
    #|    {"src_id": "b2", "rel": "depends_on", "dst_id": "b3"}
    #|  ]
    #|}
  @service.fs_atomic_write(kg_a, @utf8.encode(graph_a[:]), 0o600).unwrap()
  @service.fs_atomic_write(kg_b, @utf8.encode(graph_b[:]), 0o600).unwrap()

  // Launch TWO overlapping `kg ingest --hydrate` processes simultaneously (`SOL-V030-01`).
  let pid = ffi_v030_fork()
  assert_true(pid >= 0)
  if pid == 0 {
    let c_out = run_cli([
      "kg", "ingest", "--workspace", ws, "--input", kg_b, "--hydrate", "--json",
    ])
    ignore(
      @service.fs_atomic_write(
        child_out_path,
        @utf8.encode(c_out.stdout[:]),
        0o600,
      ),
    )
    ffi_v030_underscore_exit(c_out.exit_code)
  }
  let p_out = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_a, "--hydrate", "--json",
  ])
  let c_rc = v030_wait_exit_code(pid)
  assert_eq(p_out.exit_code, 0, msg="parent kg ingest failed: " + p_out.stderr)
  assert_eq(c_rc, 0, msg="child kg ingest failed with rc=" + c_rc.to_string())

  let c_json = @service.utf8_to_str(
    @service.fs_read_file(child_out_path, 65536).unwrap(),
  ).unwrap()
  let p_gen = v030_extract_json_num(p_out.stdout, "generation").unwrap()
  let c_gen = v030_extract_json_num(c_json, "generation").unwrap()
  let p_dig = v030_extract_json_str(p_out.stdout, "graph_digest")
  let c_dig = v030_extract_json_str(c_json, "graph_digest")
  // Strictly sequential generations (1 and 2 — NEVER both returning gen 1!).
  assert_true((p_gen == 1L && c_gen == 2L) || (p_gen == 2L && c_gen == 1L))
  let expected_final_digest = if p_gen == 2L { p_dig } else { c_dig }

  // BOTH live SSD `kg.sqlite` AND live RAM `<scratch>/context/<ws>/kg.sqlite`
  // MUST reflect generation 2 with the EXACT SAME matching `graph_digest`!
  let ssd_db = @ramdisk.sql_open(workspace_kg_db_path(ws), read_only=true).unwrap()
  let ssd_meta = @ramdisk.kg_read_meta(ssd_db, ws).unwrap().unwrap()
  ssd_db.close()

  let ram_kg_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(scratch_root, "context"), ws),
    "kg.sqlite",
  )
  let ram_db = @ramdisk.sql_open(ram_kg_path, read_only=true).unwrap()
  let ram_meta = @ramdisk.kg_read_meta(ram_db, ws).unwrap().unwrap()
  ram_db.close()

  assert_eq(ssd_meta.generation, 2L)
  assert_eq(ram_meta.generation, 2L)
  assert_eq(ssd_meta.graph_digest, expected_final_digest)
  assert_eq(ram_meta.graph_digest, expected_final_digest)
}

///|
test "v030_cli_rb02_kg_ingest_vs_migrate_cutover_serialized_no_post_marker_write" {
  let tag = test_unique_tag()
  let base = "/tmp/selune-v030-cli-wbtest-cutrace-" + tag
  let prev_state = cli_state_root_override.val
  defer {
    cli_state_root_override.val = prev_state
    v030_rm_tmp_tree(base)
  }
  @ramdisk.mkdir_p(base, mode=0o700).unwrap()

  let graph1 =
    #|{
    #|  "ontology_version": 1,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "links", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "n1", "label": "Gen1", "kind": "Entity", "classes": ["Entity"]}
    #|  ],
    #|  "edges": []
    #|}
  let graph2 =
    #|{
    #|  "ontology_version": 2,
    #|  "classes": [
    #|    {"class_id": "Entity", "rank_cert": 2}
    #|  ],
    #|  "relations": [
    #|    {"rel_name": "links", "domain_class": "Entity", "range_class": "Entity"}
    #|  ],
    #|  "nodes": [
    #|    {"node_id": "n1", "label": "Gen2-A", "kind": "Entity", "classes": ["Entity"]},
    #|    {"node_id": "n2", "label": "Gen2-B", "kind": "Entity", "classes": ["Entity"]}
    #|  ],
    #|  "edges": [
    #|    {"src_id": "n1", "rel": "links", "dst_id": "n2"}
    #|  ]
    #|}
  let g1_path = base + "/g1.json"
  let g2_path = base + "/g2.json"
  @service.fs_atomic_write(g1_path, @utf8.encode(graph1[:]), 0o600).unwrap()
  @service.fs_atomic_write(g2_path, @utf8.encode(graph2[:]), 0o600).unwrap()

  // Run 8 concurrent `kg ingest` vs `migrate cutover` rounds (Fable Blocker #7 repro):
  // The unified state lock guarantees EVERY round lands in ONE of two consistent states:
  //   - `kg ingest` won first (exit 0) -> BOTH legacy & activated `tenants/default/` are gen 2
  //   - `migrate cutover` won first -> `kg ingest` exits 3 and BOTH trees are gen 1!
  for round = 0; round < 8; round = round + 1 {
    let state_root = base + "/r" + round.to_string()
    @ramdisk.mkdir_p(state_root, mode=0o700).unwrap()
    cli_state_root_override.val = state_root

    let seed_out = run_cli([
      "kg", "ingest", "--workspace", "ws1", "--input", g1_path, "--json",
    ])
    assert_eq(seed_out.exit_code, 0, msg=seed_out.stderr)

    let pid = ffi_v030_fork()
    assert_true(pid >= 0)
    if pid == 0 {
      let cut_out = run_cli([
        "migrate", "cutover", "--state-dir", state_root, "--json",
      ])
      ffi_v030_underscore_exit(cut_out.exit_code)
    }
    let ing_out = run_cli([
      "kg", "ingest", "--workspace", "ws1", "--input", g2_path, "--json",
    ])
    let cut_rc = v030_wait_exit_code(pid)
    assert_eq(cut_rc, 0, msg="migrate cutover failed with rc=" + cut_rc.to_string())
    assert_true(@migration.is_v030_cutover_active_on_disk(state_root))

    let legacy_kg = @ramdisk.path_join(
      @ramdisk.path_join(@ramdisk.path_join(state_root, "workspaces"), "ws1"),
      "kg.sqlite",
    )
    let active_kg = @ramdisk.path_join(
      @ramdisk.path_join(
        @ramdisk.path_join(
          @ramdisk.path_join(@ramdisk.path_join(state_root, "tenants"), "default"),
          "workspaces",
        ),
        "ws1",
      ),
      "kg.sqlite",
    )
    let ldb = @ramdisk.sql_open(legacy_kg, read_only=true).unwrap()
    let lmeta = @ramdisk.kg_read_meta(ldb, "ws1").unwrap().unwrap()
    ldb.close()

    let adb = @ramdisk.sql_open(active_kg, read_only=true).unwrap()
    let ameta = @ramdisk.kg_read_meta(adb, "ws1").unwrap().unwrap()
    adb.close()

    // Activated tree and legacy tree MUST ALWAYS agree on generation & digest!
    assert_eq(lmeta.generation, ameta.generation)
    assert_eq(lmeta.graph_digest, ameta.graph_digest)
    if ing_out.exit_code == 0 {
      assert_eq(ameta.generation, 2L)
    } else {
      assert_eq(ing_out.exit_code, 3, msg=ing_out.stderr)
      assert_eq(ameta.generation, 1L)
    }
  }
}

///|
test "ux_global_state_dir_placement_before_between_after_identical" {
  let sd = "/tmp/selune-ux-state-dir"

  // 1. `ca init`: BEFORE, BEFORE(=), BETWEEN, AFTER, AFTER(=)
  let ca_before = parse_cli_args(["--state-dir", sd, "ca", "init", "--json"])
  let ca_before_eq = parse_cli_args(["--state-dir=" + sd, "ca", "init", "--json"])
  let ca_between = parse_cli_args(["ca", "--state-dir", sd, "init", "--json"])
  let ca_between_eq = parse_cli_args(["ca", "--state-dir=" + sd, "init", "--json"])
  let ca_after = parse_cli_args(["ca", "init", "--state-dir", sd, "--json"])
  let ca_after_eq = parse_cli_args(["ca", "init", "--json", "--state-dir=" + sd])
  assert_eq(ca_before, ca_after)
  assert_eq(ca_before_eq, ca_after)
  assert_eq(ca_between, ca_after)
  assert_eq(ca_between_eq, ca_after)
  assert_eq(ca_after_eq, ca_after)

  // 2. `tenant bootstrap` nested subcommand
  let tb_before = parse_cli_args([
    "--state-dir", sd, "tenant", "bootstrap", "--tenant", "t1", "--workspace",
    "ws1", "--ssd-only",
  ])
  let tb_between = parse_cli_args([
    "tenant", "--state-dir", sd, "bootstrap", "--tenant", "t1", "--workspace",
    "ws1", "--ssd-only",
  ])
  let tb_after = parse_cli_args([
    "tenant", "bootstrap", "--tenant", "t1", "--workspace", "ws1", "--ssd-only",
    "--state-dir", sd,
  ])
  assert_eq(tb_before, tb_after)
  assert_eq(tb_between, tb_after)

  // 3. `kg sync-cell` and top-level `sync` produce IDENTICAL AST in all positions!
  let sync_before = parse_cli_args([
    "--state-dir", sd, "sync", "--workspace", "ws-ecdsa", "--cell-id", "cell-04",
    "--wave", "w1", "--status", "passed", "--artifact", "libs/cli/cli.mbt",
    "--receipt", "sha256:abcd", "--timestamp", "1700000000000", "--json",
  ])
  let sync_after = parse_cli_args([
    "sync", "--workspace", "ws-ecdsa", "--cell-id", "cell-04", "--wave", "w1",
    "--status", "passed", "--artifact", "libs/cli/cli.mbt", "--receipt",
    "sha256:abcd", "--timestamp", "1700000000000", "--state-dir=" + sd, "--json",
  ])
  let kg_sync_between = parse_cli_args([
    "kg", "--state-dir", sd, "sync-cell", "--workspace", "ws-ecdsa", "--cell-id",
    "cell-04", "--wave", "w1", "--status", "passed", "--artifact",
    "libs/cli/cli.mbt", "--receipt", "sha256:abcd", "--timestamp",
    "1700000000000", "--json",
  ])
  assert_eq(sync_before, sync_after)
  assert_eq(kg_sync_between, sync_after)

  // 4. `migrate cutover` and `daemon serve` between subcommand tokens
  let mig_between = parse_cli_args(["migrate", "--state-dir", sd, "cutover"])
  let mig_after = parse_cli_args(["migrate", "cutover", "--state-dir", sd])
  assert_eq(mig_between, mig_after)

  let dmn_between = parse_cli_args([
    "daemon", "--state-dir=" + sd, "serve", "--socket", "/tmp/d.sock",
  ])
  let dmn_after = parse_cli_args([
    "daemon", "serve", "--socket", "/tmp/d.sock", "--state-dir", sd,
  ])
  assert_eq(dmn_between, dmn_after)

  // 5. Idempotent duplicate identical `--state-dir` succeeds; conflicting fails closed!
  let dup_same = parse_cli_args([
    "--state-dir", sd, "ca", "init", "--state-dir=" + sd, "--json",
  ])
  assert_eq(dup_same, ca_after)
  assert_true(
    parse_cli_args(["--state-dir", sd, "ca", "init", "--state-dir", "/tmp/other"])
    is Err(InvalidInput(_)),
  )

  // 6. Relative path, traversal, and missing value rejected fail-closed!
  assert_true(
    parse_cli_args(["--state-dir", "rel/path", "ca", "init"])
    is Err(InvalidInput(_)),
  )
  assert_true(
    parse_cli_args(["--state-dir", "/tmp/../etc", "ca", "init"])
    is Err(InvalidInput(_)),
  )
  assert_true(
    parse_cli_args(["ca", "init", "--state-dir"]) is Err(InvalidInput(_)),
  )

  // 7. Literal `--state-dir` inside free-text flag value is NOT hoisted!
  let pin_res = parse_cli_args([
    "context", "pin", "--workspace", "ws1", "--record-id", "rec1", "--title",
    "--state-dir", "--body", "safe body", "--owner-ack", "tok1",
  ])
  assert_true(pin_res is Ok(ContextPin(title="--state-dir", ..)))
}

///|
test "ux_global_state_dir_end_to_end_run_cli_v030_and_v02" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-ux-e2e-" + tag
  let sd = root + "/state"
  let prev_state = cli_state_root_override.val
  cli_state_root_override.val = ""
  defer {
    cli_state_root_override.val = prev_state
    v030_rm_tmp_tree(root)
  }

  // `ca init` with `--state-dir` BEFORE subcommand
  let init_out = run_cli(["--state-dir", sd, "ca", "init", "--json"])
  assert_eq(init_out.exit_code, 0, msg=init_out.stderr)
  let init_fp = v030_extract_json_str(init_out.stdout, "anchor_fingerprint")
  assert_true(init_fp.length() == 64)

  // `ca status` with `--state-dir=...` BETWEEN subcommand tokens
  let st_out = run_cli(["ca", "--state-dir=" + sd, "status", "--json"])
  assert_eq(st_out.exit_code, 0, msg=st_out.stderr)
  assert_eq(v030_extract_json_str(st_out.stdout, "anchor_fingerprint"), init_fp)

  // `sync` with `--state-dir` BEFORE subcommand writes into `sd/workspaces/...`
  let sync_out = run_cli([
    "--state-dir", sd, "sync", "--workspace", "ws-ux", "--cell-id", "cell-04",
    "--wave", "wave-1", "--status", "passed", "--timestamp", "1700000001000",
    "--json",
  ])
  assert_eq(sync_out.exit_code, 0, msg=sync_out.stderr)
  assert_eq(v030_extract_json_num(sync_out.stdout, "generation"), Some(1L))
  let expected_ssd = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(sd, "workspaces"), "ws-ux"),
    "kg.sqlite",
  )
  assert_true(@ramdisk.is_file(expected_ssd))

  // `kg query` with `--state-dir` BETWEEN `kg` and `query` reads from `sd`!
  let q_out = run_cli([
    "kg", "--state-dir", sd, "query", "--workspace", "ws-ux", "--kind",
    "neighborhood", "--node", "cell:wave-1:cell-04", "--json",
  ])
  assert_eq(q_out.exit_code, 0, msg=q_out.stderr)
  assert_true(q_out.stdout.contains("wave:wave-1"))
}

///|
test "ux_kg_sync_cell_idempotent_deterministic_and_queryable" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-ux-sync-idem-" + tag
  let sd = root + "/state"
  let ws = "ws-sync-idem"
  let prev_state = cli_state_root_override.val
  cli_state_root_override.val = ""
  defer {
    cli_state_root_override.val = prev_state
    v030_rm_tmp_tree(root)
  }

  // First sync (explicit timestamp, unsorted & duplicate artifacts/receipts)
  let r1 = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "ecdsa-w1", "--status", "running", "--artifact", "b/file.mbt",
    "--artifact", "a/file.mbt", "--artifact", "b/file.mbt", "--receipt",
    "sha256:2222", "--receipt", "sha256:1111", "--timestamp", "1700000005000",
    "--summary", "running verification", "--json",
  ])
  assert_eq(r1.exit_code, 0, msg=r1.stderr)
  assert_eq(v030_extract_json_bool(r1.stdout, "idempotent_replay"), Some(false))
  assert_eq(v030_extract_json_num(r1.stdout, "generation"), Some(1L))
  let dig1 = v030_extract_json_str(r1.stdout, "graph_digest")
  let sdig1 = v030_extract_json_str(r1.stdout, "sync_digest")
  assert_true(dig1.length() == 64)

  // Repeat via `kg sync-cell` with different flag ordering -> IDEMPOTENT REPLAY!
  let r2 = run_cli([
    "kg", "sync-cell", "--workspace", ws, "--cell-id", "cell-04", "--wave",
    "ecdsa-w1", "--status", "running", "--artifact", "a/file.mbt", "--artifact",
    "b/file.mbt", "--receipt", "sha256:1111", "--receipt", "sha256:2222",
    "--timestamp", "1700000005000", "--summary", "running verification",
    "--state-dir", sd, "--json",
  ])
  assert_eq(r2.exit_code, 0, msg=r2.stderr)
  assert_eq(v030_extract_json_bool(r2.stdout, "idempotent_replay"), Some(true))
  assert_eq(v030_extract_json_num(r2.stdout, "generation"), Some(1L))
  assert_eq(v030_extract_json_str(r2.stdout, "graph_digest"), dig1)
  assert_eq(v030_extract_json_str(r2.stdout, "sync_digest"), sdig1)

  // Status update (`running` -> `passed`) WITHOUT `--timestamp`: advances gen 1 -> 2,
  // and second identical call WITHOUT `--timestamp` is STILL an idempotent replay!
  let r3 = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "ecdsa-w1", "--status", "passed", "--artifact", "a/file.mbt",
    "--receipt", "sha256:3333", "--summary", "all green", "--json",
  ])
  assert_eq(r3.exit_code, 0, msg=r3.stderr)
  assert_eq(v030_extract_json_bool(r3.stdout, "idempotent_replay"), Some(false))
  assert_eq(v030_extract_json_num(r3.stdout, "generation"), Some(2L))
  let dig2 = v030_extract_json_str(r3.stdout, "graph_digest")
  assert_true(dig2 != dig1)

  let r4 = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "ecdsa-w1", "--status", "passed", "--artifact", "a/file.mbt",
    "--receipt", "sha256:3333", "--summary", "all green", "--json",
  ])
  assert_eq(r4.exit_code, 0, msg=r4.stderr)
  assert_eq(v030_extract_json_bool(r4.stdout, "idempotent_replay"), Some(true))
  assert_eq(v030_extract_json_num(r4.stdout, "generation"), Some(2L))
  assert_eq(v030_extract_json_str(r4.stdout, "graph_digest"), dig2)

  // Verify SQLite integrity, schema, digest parity, and clean single `status=passed` prop!
  let ssd_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(sd, "workspaces"), ws),
    "kg.sqlite",
  )
  let db = @ramdisk.sql_open(ssd_path, read_only=true).unwrap()
  defer db.close()
  assert_eq(cli_query_pragma_text(db, "PRAGMA integrity_check;").unwrap(), "ok")
  @ramdisk.kg_verify_schema(db).unwrap()
  assert_eq(@ramdisk.compute_graph_digest(db, ws).unwrap(), dig2)
  let st = db
    .prepare(
      "SELECT prop_value FROM ont_entity_props WHERE workspace_id = ?1 AND entity_id = ?2 AND prop_name = 'status';",
    )
    .unwrap()
  let _ = st.bind_text(1, ws)
  let _ = st.bind_text(2, "cell:ecdsa-w1:cell-04")
  let statuses : Array[String] = []
  while st.step() == @ramdisk.SQLITE_ROW {
    statuses.push(st.col_text(0))
  }
  st.finalize()
  assert_eq(statuses, ["passed"])

  // Query by ontology class `CellRun`
  let qc = run_cli([
    "--state-dir", sd, "kg", "query", "--workspace", ws, "--kind", "class",
    "--class", "CellRun", "--json",
  ])
  assert_eq(qc.exit_code, 0, msg=qc.stderr)
  assert_true(qc.stdout.contains("cell:ecdsa-w1:cell-04"))
}

///|
test "ux_kg_sync_cell_preserves_existing_domain_graph" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-ux-preserve-" + tag
  let sd = root + "/state"
  let kg_in = root + "/domain.json"
  let ws = "ws-domain-plus-cell"
  let prev_state = cli_state_root_override.val
  cli_state_root_override.val = ""
  defer {
    cli_state_root_override.val = prev_state
    v030_rm_tmp_tree(root)
  }

  @ramdisk.mkdir_p(root, mode=0o700).unwrap()
  let domain_doc =
    #|{
    #|  "ontology_version": 1,
    #|  "classes": [{"class_id": "Module", "rank_cert": 1}],
    #|  "relations": [{"rel_name": "imports", "domain_class": "Module", "range_class": "Module"}],
    #|  "nodes": [
    #|    {"node_id": "mod:ecdsa", "label": "ECDSA Core", "classes": ["Module"]},
    #|    {"node_id": "mod:secp256k1", "label": "secp256k1 Curve", "classes": ["Module"]}
    #|  ],
    #|  "edges": [{"src_id": "mod:ecdsa", "rel": "imports", "dst_id": "mod:secp256k1"}]
    #|}
  @service.fs_atomic_write(kg_in, @utf8.encode(domain_doc[:]), 0o600).unwrap()

  let ing = run_cli([
    "--state-dir", sd, "kg", "ingest", "--workspace", ws, "--input", kg_in,
    "--json",
  ])
  assert_eq(ing.exit_code, 0, msg=ing.stderr)
  assert_eq(v030_extract_json_num(ing.stdout, "generation"), Some(1L))

  let syn = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "wave-ecdsa", "--status", "passed", "--artifact",
    "libs/ramdisk/cmd/kg_sync_cell.mbt", "--json",
  ])
  assert_eq(syn.exit_code, 0, msg=syn.stderr)
  assert_eq(v030_extract_json_num(syn.stdout, "generation"), Some(2L))

  // Pre-existing domain graph AND newly synced cell subgraph MUST both exist!
  let q_dom = run_cli([
    "--state-dir", sd, "kg", "query", "--workspace", ws, "--kind",
    "neighborhood", "--node", "mod:ecdsa", "--json",
  ])
  assert_eq(q_dom.exit_code, 0, msg=q_dom.stderr)
  assert_true(q_dom.stdout.contains("mod:secp256k1"))

  let q_cell = run_cli([
    "--state-dir", sd, "kg", "query", "--workspace", ws, "--kind",
    "neighborhood", "--node", "cell:wave-ecdsa:cell-04", "--json",
  ])
  assert_eq(q_cell.exit_code, 0, msg=q_cell.stderr)
  assert_true(q_cell.stdout.contains("wave:wave-ecdsa"))
}

///|
test "ux_kg_sync_cell_hydrate_atomic_0400_and_rollback" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-ux-sync-hyd-" + tag
  let sd = root + "/state"
  let scratch = test_tmpfs_root("selune-ux-sync-hyd-mnt-" + tag)
  let ws = "ws-sync-hyd"
  let prev_state = cli_state_root_override.val
  let prev_mount = cli_scratch_mount_override.val
  let prev_mstat = cli_mount_stat_override.val
  let prev_hyd_fail = cli_kg_hydrate_fail_override.val
  cli_state_root_override.val = ""
  cli_scratch_mount_override.val = scratch
  cli_mount_stat_override.val = None
  cli_kg_hydrate_fail_override.val = false
  defer {
    cli_state_root_override.val = prev_state
    cli_scratch_mount_override.val = prev_mount
    cli_mount_stat_override.val = prev_mstat
    cli_kg_hydrate_fail_override.val = prev_hyd_fail
    v030_rm_tmp_tree(root)
    v030_rm_tmp_tree(scratch)
  }

  @ramdisk.mkdir_p(sd, mode=0o700).unwrap()
  @ramdisk.mkdir_p(scratch, mode=0o755).unwrap()

  // Register live tmpfs mount under `sd` using global `--state-dir`!
  let live_st = @ramdisk.stat_mount(scratch).unwrap()
  assert_true(live_st.is_tmpfs)
  cli_state_root_override.val = sd
  let reg_ack = sign_cli_owner_ack_json(
    SetupMount,
    scratch,
    live_st.total_bytes,
    NoSwap,
    "nonce-ux-hyd-" + tag,
    cli_now_boottime_ms() + 600_000L,
  ).unwrap()
  cli_state_root_override.val = ""
  cli_mount_stat_override.val = Some(live_st)
  let reg_res = run_cli([
    "--state-dir", sd, "setup", "--register-mount", "--mount", scratch,
    "--owner-ack", reg_ack, "--json",
  ])
  cli_mount_stat_override.val = None
  assert_eq(reg_res.exit_code, 0, msg=reg_res.stderr)

  // 1. Atomic sync + tmpfs hydrate
  let s1 = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "w-hyd", "--status", "passed", "--artifact",
    "libs/ramdisk/cmd/cli_parse.mbt", "--receipt", "sha256:beef", "--timestamp",
    "1700000010000", "--hydrate", "--mount", scratch, "--json",
  ])
  assert_eq(s1.exit_code, 0, msg=s1.stderr)
  assert_eq(v030_extract_json_bool(s1.stdout, "kg_hydrated"), Some(true))
  assert_eq(v030_extract_json_bool(s1.stdout, "idempotent_replay"), Some(false))
  assert_eq(v030_extract_json_num(s1.stdout, "generation"), Some(1L))
  let dig1 = v030_extract_json_str(s1.stdout, "graph_digest")

  let ram_kg_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(scratch, "context"), ws),
    "kg.sqlite",
  )
  let ram_dir = @ramdisk.open_mount_dirfd(scratch, require_tmpfs=true).unwrap()
  let ram_st = ram_dir.stat("context/" + ws + "/kg.sqlite").unwrap()
  ram_dir.close()
  assert_eq(ram_st.mode & 0o777, 0o400)

  let rdb = @ramdisk.sql_open(ram_kg_path, read_only=true).unwrap()
  assert_eq(cli_query_pragma_text(rdb, "PRAGMA integrity_check;").unwrap(), "ok")
  let rmeta = @ramdisk.kg_read_meta(rdb, ws).unwrap().unwrap()
  rdb.close()
  assert_eq(rmeta.generation, 1L)
  assert_eq(rmeta.graph_digest, dig1)

  // 2. Injected hydration failure leaves SSD generation at 1 (two-phase atomicity!)
  cli_kg_hydrate_fail_override.val = true
  let s_fail = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "w-hyd", "--status", "completed", "--timestamp", "1700000020000",
    "--hydrate", "--mount", scratch, "--json",
  ])
  cli_kg_hydrate_fail_override.val = false
  assert_true(s_fail.exit_code != 0)

  let ssd_kg_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(sd, "workspaces"), ws),
    "kg.sqlite",
  )
  let sdb_chk = @ramdisk.sql_open(ssd_kg_path, read_only=true).unwrap()
  let smeta_chk = @ramdisk.kg_read_meta(sdb_chk, ws).unwrap().unwrap()
  sdb_chk.close()
  assert_eq(smeta_chk.generation, 1L)
  assert_eq(smeta_chk.graph_digest, dig1)

  // 3. Idempotent replay with `--hydrate` preserves `0400` and does NOT bump generation!
  let s_idem = run_cli([
    "--state-dir", sd, "sync", "--workspace", ws, "--cell-id", "cell-04",
    "--wave", "w-hyd", "--status", "passed", "--artifact",
    "libs/ramdisk/cmd/cli_parse.mbt", "--receipt", "sha256:beef", "--timestamp",
    "1700000010000", "--hydrate", "--mount", scratch, "--json",
  ])
  assert_eq(s_idem.exit_code, 0, msg=s_idem.stderr)
  assert_eq(v030_extract_json_bool(s_idem.stdout, "idempotent_replay"), Some(true))
  assert_eq(v030_extract_json_bool(s_idem.stdout, "kg_hydrated"), Some(true))
  assert_eq(v030_extract_json_num(s_idem.stdout, "generation"), Some(1L))
  assert_eq(v030_extract_json_str(s_idem.stdout, "graph_digest"), dig1)
  let ram_dir2 = @ramdisk.open_mount_dirfd(scratch, require_tmpfs=true).unwrap()
  let ram_st2 = ram_dir2.stat("context/" + ws + "/kg.sqlite").unwrap()
  ram_dir2.close()
  assert_eq(ram_st2.mode & 0o777, 0o400)
}
