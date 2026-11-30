///|
/// End-to-End Whitebox Tests for Dreamscape v0.3.0 Native Authority CLI
/// (`SOL-V030-01`, `RB-01`, `RB-02`, `DMT-001..031`).
///
/// Exercises `run_cli(...)` across EVERY native v0.3.0 command:
///   1. `ca init --vault-locked` -> exit 1 fail-closed (`VAULT_LOCKED`)
///   2. `ca init` -> exit 0 + real X.509 v3 DER anchor persisted to `DIR/pki/`
///   3. `ca status` -> fresh reload across simulated restart preserving pinned fingerprint
///   4. `tenant bootstrap` -> real X.509 chain verification + `@tenant_store.TenantStore`
///   5. `enroll` (writer S1, writer S2, reader R1) -> real X.509 leaf + `@service.DreamscapeService`
///   6. `seat issue-batch --seats 6` -> real `pathLen=0` Coordinator CA, 0 Master sign calls
///   7. `renew` -> fresh-key PoP renewal, prior leaf deactivated, new leaf active
///   8. `transfer --from S1 --to S2` -> real certified holder transfer `epoch 0 -> 1`
///   9. `kg ingest --hydrate` -> atomic SSD ingest + verified tmpfs RAM projection (`DMT-027`)
///  10. `migrate cutover` -> fsynced `format_version.v030.marker` + post-cutover legacy refusal
///      (`--owner-ack` exit 3, `--lease` exit 5, zero state mutation) (`RB-02`)
///  11. `daemon serve` -> real Linux `AF_UNIX` bind/cleanup + live `SO_PEERCRED` + wire v2
///      negotiation + PureEdDSA-signed `RequestEnvelope` round-trip (`RB-01`)

///|
fn v030_rm_tmp_tree(path : String) -> Unit {
  if str_starts_with(path, "/tmp/selune-v030-cli-wbtest-") {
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
test "v030_cli_ca_tenant_enroll_seats_renew_transfer_and_daemon_e2e" {
  let tag = test_unique_tag()
  let dir = "/tmp/selune-v030-cli-wbtest-auth-" + tag
  let sock_path = "/tmp/selune-v030-cli-wbtest-sock-" + tag + ".sock"
  defer {
    @service.fs_unlink(sock_path)
    v030_rm_tmp_tree(dir)
  }

  // 1. Locked vault `ca init --vault-locked` MUST fail closed with exit 1 (`RuntimeUnavailable`)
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
    @service.fs_exists(@ramdisk.path_join(v030_pki_dir(locked_dir), "trust_store.cbor")),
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

  // 4. `tenant bootstrap` -> verifies real X.509 chain & bootstraps `@tenant_store.TenantStore`.
  let bs_ok = run_cli([
    "tenant", "bootstrap", "--state-dir", dir, "--tenant", "pfm",
    "--workspace", "pfm", "--ssd-only", "--json",
  ])
  assert_eq(bs_ok.exit_code, 0, msg=bs_ok.stderr)
  assert_eq(v030_extract_json_bool(bs_ok.stdout, "chain_verified"), Some(true))
  assert_eq(v030_extract_json_bool(bs_ok.stdout, "ssd_only"), Some(true))
  let genesis_hash = v030_extract_json_str(bs_ok.stdout, "genesis_anchor_hash")
  assert_true(@pki.is_exact_lower_hex(genesis_hash, 64))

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
  // Confirm across reload from disk:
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

  // Verify persisted DreamscapeService SQLite WAL reflects holder `muse-s2` at epoch 1!
  let meta = v030_load_cli_meta(dir).unwrap()
  let svc_check = v030_open_service(dir, meta, v030_now_utc_s()).unwrap()
  let ws_after = svc_check.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_after.holder_epoch, 1L)
  assert_eq(ws_after.active_holder_id, "muse-s2")
  svc_check.close()

  // 9a. `daemon serve --max-requests 0` via `run_cli` proves real AF_UNIX bind + clean socket cleanup.
  let daemon_smoke = run_cli([
    "daemon", "serve", "--socket", sock_path, "--state-dir", dir,
    "--max-requests", "0", "--json",
  ])
  assert_eq(daemon_smoke.exit_code, 0, msg=daemon_smoke.stderr)
  assert_eq(v030_extract_json_bool(daemon_smoke.stdout, "socket_cleaned"), Some(true))
  assert_false(@service.fs_exists(sock_path))

  // 9b. Live Linux `AF_UNIX` + kernel `SO_PEERCRED` + wire v2 handshake + server challenge +
  //     PureEdDSA-signed `RequestEnvelope` (`kg:query`) dispatched against CLI-initialized `DIR/service`!
  let svc_live = v030_open_service(dir, meta, v030_now_utc_s()).unwrap()
  defer svc_live.close()
  @service.fs_unlink(sock_path)
  let listen_fd = @service.unix_listen(sock_path).unwrap()
  defer {
    @service.unix_close(listen_fd)
    @service.fs_unlink(sock_path)
  }
  let cli_fd = @service.unix_connect(sock_path).unwrap()
  defer @service.unix_close(cli_fd)
  let srv_fd = @service.unix_accept(listen_fd, 2000).unwrap()
  defer @service.unix_close(srv_fd)

  let hello_payload = @service.encode_wire_hello({
    client_versions: [@contracts.DREAMSCAPE_WIRE_V2],
    max_frame_bytes: 65536,
    profile_id: @service.WIRE_PROFILE_NATIVE_V2,
  }).unwrap()
  assert_true(@service.socket_send_frame(cli_fd, hello_payload, 65536) is Ok(_))

  let now_s = v030_now_utc_s()
  let now_mono = cli_now_boottime_ms()
  let conn = svc_live
    .negotiate_unix_connection(srv_fd, 2000, now_s, now_mono)
    .unwrap()
  let self_peer = @service.os_current_peer()
  assert_eq(conn.peer.uid, self_peer.uid)
  assert_eq(conn.peer.gid, self_peer.gid)
  assert_eq(conn.peer.pid, self_peer.pid)

  let hello_ok_bytes = @service.socket_recv_frame(cli_fd, 65536, 2000).unwrap()
  let hello_ok = match
    @service.decode_wire_message(hello_ok_bytes, None, 65536).unwrap() {
    @service.WireMessage::HelloOk(ok) => ok
    _ => abort("expected WireMessage::HelloOk")
  }
  assert_eq(hello_ok.selected_version, @contracts.DREAMSCAPE_WIRE_V2)
  assert_eq(hello_ok.challenge.length(), 32)

  // Sign a real PureEdDSA `context:recall` request using the renewed `reader-r1` leaf key!
  let r1_kv = v030_parse_kv_file(
    v030_session_meta_path(dir, "pfm", "pfm", "reader-r1"),
  ).unwrap()
  let r1_sid = @pki.hex_to_bytes(r1_kv.get("session_id_hex").unwrap()).unwrap()
  let r1_cert = @pki.hex_to_bytes(r1_kv.get("cert_sha256_hex").unwrap()).unwrap()
  let r1_seed = @service.fs_read_file(
    v030_session_seed_path(dir, "pfm", "pfm", "reader-r1"),
    128,
  ).unwrap()
  let args_cbor = @service.cbor_encode(
    @service.CborValue::CArray([@service.CborValue::CText("context:recall:pfm")]),
  ).unwrap()
  let req_id = @pki.pki_os_getrandom(16).unwrap()
  let inst_bytes = @pki.hex_to_bytes(inst_hex).unwrap()
  let req_body : @service.RequestBody = {
    instance_id: inst_bytes,
    cert_der_sha256: r1_cert,
    session_id: r1_sid,
    connection_challenge: hello_ok.challenge,
    request_id: req_id,
    operation: { capability_bit: 0, command_verb: "context:recall" },
    target: {
      tenant: "pfm",
      workspace: Some("pfm"),
      kind: @service.TARGET_KIND_WORKSPACE,
      resource_id: None,
    },
    args_sha256: @pki.sha256(args_cbor),
    expires_utc_s: now_s + 60L,
    lease_id: None,
    approval_sha256: None,
    share_sha256: None,
  }
  let req_body_bytes = @service.encode_request_body(req_body).unwrap()
  let req_env = @service.sign_canonical_envelope(
    @service.DOMAIN_REQUEST_V1,
    req_body_bytes,
    r1_seed,
  ).unwrap()
  let req_env_cbor = @service.encode_signed_envelope(req_env).unwrap()
  let req_payload = @service.encode_wire_request(
    @contracts.DREAMSCAPE_WIRE_V2,
    {
      request_id: req_id,
      envelope_cbor: req_env_cbor,
      args_cbor,
      trace_id: Some("trace-cli-daemon-wbtest"),
    },
  ).unwrap()
  assert_true(@service.socket_send_frame(cli_fd, req_payload, 65536) is Ok(_))

  let dispatched_peer = svc_live
    .dispatch_unix_command(
      srv_fd,
      conn,
      2000,
      r1_kv.get("launch_id").unwrap(),
      now_s,
      now_mono,
    )
    .unwrap()
  assert_eq(dispatched_peer.uid, self_peer.uid)

  let reply_bytes = @service.socket_recv_frame(cli_fd, 65536, 2000).unwrap()
  match
    @service.decode_wire_message(
      reply_bytes,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65536,
    ).unwrap() {
    @service.WireMessage::ResultMsg(res) => {
      assert_eq(res.outcome_code, 0)
      assert_eq(res.request_id, req_id)
      assert_true(res.receipt_digest_hex is Some(_))
    }
    @service.WireMessage::ErrorMsg(err) =>
      abort("unexpected daemon error: " + err.error_code + " " + err.redacted_message)
    _ => abort("expected WireMessage::ResultMsg")
  }
}

///|
test "v030_cli_kg_ingest_hydrate_atomic_and_migrate_cutover_legacy_guard" {
  let tag = test_unique_tag()
  let root = "/tmp/selune-v030-cli-wbtest-mig-" + tag
  let state_root = root + "/state"
  let scratch_root = root + "/scratch"
  let kg_input = root + "/graph.json"
  let ws = "ws-v030-hyd"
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
  }

  @ramdisk.mkdir_p(state_root, mode=0o700).unwrap()
  @ramdisk.mkdir_p(scratch_root, mode=0o755).unwrap()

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
  let graph_json =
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
  @service.fs_atomic_write(kg_input, @utf8.encode(graph_json[:]), 0o600).unwrap()

  let ingest_hyd = run_cli([
    "kg", "ingest", "--workspace", ws, "--input", kg_input, "--hydrate", "--json",
  ])
  assert_eq(ingest_hyd.exit_code, 0, msg=ingest_hyd.stderr)
  assert_eq(v030_extract_json_bool(ingest_hyd.stdout, "ok"), Some(true))
  assert_eq(v030_extract_json_num(ingest_hyd.stdout, "generation"), Some(1L))
  assert_eq(v030_extract_json_bool(ingest_hyd.stdout, "kg_hydrated"), Some(true))
  assert_eq(
    v030_extract_json_str(ingest_hyd.stdout, "storage_origin"),
    "ram_tmpfs_projection",
  )
  let ram_kg_path = @ramdisk.path_join(
    @ramdisk.path_join(@ramdisk.path_join(scratch_root, "context"), ws),
    "kg.sqlite",
  )
  assert_true(@ramdisk.is_file(ram_kg_path))
  assert_eq(@ramdisk.file_mode(ram_kg_path).unwrap() & 0o777, 0o400)

  // 2. Execute real on-disk `migrate cutover` against `state_root` (`RB-02`, `DMT-021`).
  let cutover_ok = run_cli([
    "migrate", "cutover", "--state-dir", state_root, "--json",
  ])
  assert_eq(cutover_ok.exit_code, 0, msg=cutover_ok.stderr)
  assert_eq(v030_extract_json_str(cutover_ok.stdout, "active_mode"), "v0.3.0")
  assert_true(@migration.is_v030_cutover_active_on_disk(state_root))
  assert_true(
    @service.fs_exists(@ramdisk.path_join(state_root, "format_version.v030.marker")),
  )

  // 3. Post-cutover legacy guard (`RB-02`): legacy HMAC `--owner-ack` MUST exit 3
  //    and legacy `--lease` MUST exit 5 with ZERO state mutation!
  let pin_denied = run_cli([
    "context", "pin", "--workspace", ws, "--record-id", "post-cutover-pin",
    "--title", "Blocked", "--body", "Must not commit", "--owner-ack",
    "legacy-hmac-tok", "--json",
  ])
  assert_eq(pin_denied.exit_code, 3, msg=pin_denied.stderr)
  assert_false(@ramdisk.is_file(workspace_authority_db_path(ws)))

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
    "kg", "ingest", "--workspace", ws, "--input", kg_input,
    "--allow-empty-reset", "--owner-ack", "legacy-hmac-tok", "--json",
  ])
  assert_eq(kg_reset_denied.exit_code, 3, msg=kg_reset_denied.stderr)
}
