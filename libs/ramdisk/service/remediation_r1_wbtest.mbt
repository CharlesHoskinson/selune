///|
/// Remediation Wave R1B adversarial & negative-control test suite (`libs/ramdisk/service/`).
/// Directly verifies and regression-locks every R1B finding from `audit-fable-r1.md`:
/// - RB-01: `@pki.verify_certificate_chain` enrollment, plain `INSERT`, missing issuer refusal, real daemon serve path
/// - RB-04: Per-rule concrete target authorization (no cross-workspace mask union, `flush:write` vs `flush:delete` separation)
/// - RB-05: Authenticated signed reservation creation, signed `reservation_id` + `intent_digest_hex` binding, atomic `WHERE status='reserved'` + `changes()==1`
/// - RB-10: Missing witness fail-closed on existing DB, missing issuer CA fail-closed, DB error fail-closed
/// - RB-11: Approver tenant confinement, revoker tenant confinement, per-issuer-chain `REVOCATION_VIEW_STALE` isolation
/// - RB-12: Publication-guard recheck of approver revocation/expiry, request expiry & quotas inside `BEGIN IMMEDIATE`
/// - RB-13: Verb-routed read-only execution (no generation/revision bump; pending approval preserved) & signed `context:recall` lease issuance
/// - RB-14: Mutation-killing negative controls asserting exact `error_code` + unchanged `generation` & `effect_count`

///|
fn r1_build_x509_cert(
  serial_tag : Byte,
  subject_id : Bytes,
  issuer_cn : String,
  issuer_ski : Bytes,
  subject_pub : Bytes,
  issuer_seed : Bytes,
  not_before_s : Int64,
  not_after_s : Int64,
  capabilities : @pki.CapPayload,
  permitted_uri_hosts : Array[String],
) -> (Bytes, @pki.ParsedDreamscapeCert) {
  let serial = Bytes::makei(16, fn(i) {
    if i == 0 {
      b'\x01'
    } else if i == 15 {
      serial_tag
    } else {
      b'\x00'
    }
  })
  let tpl : @pki.CertTemplate = {
    serial,
    subject_id,
    issuer_cn,
    issuer_ski,
    subject_public_key: subject_pub,
    not_before_s,
    not_after_s,
    capabilities,
    permitted_uri_hosts,
  }
  let tbs = match @pki.build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => abort("build_dreamscape_tbs failed: " + pki_err_msg(e))
  }
  let sig = match @pki.ed25519_sign(issuer_seed, tbs) {
    Ok(s) => s
    Err(e) => abort("ed25519_sign failed: " + pki_err_msg(e))
  }
  let der = match @pki.assemble_dreamscape_cert(tbs, sig) {
    Ok(d) => d
    Err(e) => abort("assemble_dreamscape_cert failed: " + pki_err_msg(e))
  }
  let parsed = match @pki.parse_dreamscape_cert(der) {
    Ok(p) => p
    Err(e) => abort("parse_dreamscape_cert failed: " + pki_err_msg(e))
  }
  (der, parsed)
}

///|
fn r1_default_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 1_048_576L,
    tmpfs_inodes: 1024L,
    ssd_bytes: 4_194_304L,
    kg_nodes: 10_000L,
    rag_nodes: 10_000L,
    lease_ms: 900_000L,
  }
}

///|
fn r1_assert_ws_unchanged(
  svc : DreamscapeService,
  tenant : String,
  ws_id : String,
  expected_gen : Int64,
  expected_effects : Int64,
) -> Unit raise {
  let ws = svc.load_workspace(tenant, ws_id).unwrap()
  assert_eq(ws.generation, expected_gen)
  assert_eq(ws.effect_count, expected_effects)
}

// ============================================================================
// Test 12: RB-01 + RB-04 — Real `@pki` Chain Enrollment, Per-Rule Auth,
// `flush:write` vs `flush:delete`, Plain INSERT & Real Unix Daemon Entry
// ============================================================================

///|
test "RB-01 & RB-04: verified PKI chain enrollment, per-rule workspace isolation, flush write/delete separation, plain INSERT & Unix daemon dispatch" {
  ensure_test_dir()
  let db_path = test_scratch_dir + "/r1_rb01_rb04.sqlite"
  let hw_path = test_scratch_dir + "/r1_rb01_rb04.hwm"
  let sock_path = test_scratch_dir + "/r1_daemon.sock"
  cleanup_test_files(db_path, hw_path)
  fs_unlink(sock_path)

  let inst_id = make_fixed_bytes(16, b'\x42')
  let inst_hex = bytes_to_hex(inst_id)
  let boot_id = os_boot_id()
  let policy_digest = sha256_hex("policy-r1b")
  let now_s = 1_795_100_000L
  let now_mono = 700_000L
  let peer = os_current_peer()
  let q = r1_default_quotas()

  let master_kp = ed25519_keypair_from_seed(make_test_seed(201)).unwrap()
  let tenant_kp = ed25519_keypair_from_seed(make_test_seed(202)).unwrap()
  let split_kp = ed25519_keypair_from_seed(make_test_seed(203)).unwrap()
  let del_only_kp = ed25519_keypair_from_seed(make_test_seed(204)).unwrap()
  let appr_kp = ed25519_keypair_from_seed(make_test_seed(205)).unwrap()

  let master_id = make_fixed_bytes(16, b'\x51')
  let master_cn = @pki.format_subject_cn(@pki.PkiRole::Master, bytes_to_hex(master_id))
  let master_spki = @pki.build_ed25519_spki_der(master_kp.public_key).unwrap()
  let master_ski = sha256_bytes(master_spki)
  let all_pki_caps = @pki.PKI_CAP_CONTEXT_RECALL |
    @pki.PKI_CAP_CHECKPOINT_WRITE |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_FLUSH_DELETE |
    @pki.PKI_CAP_KG_RESET |
    @pki.PKI_CAP_PLAN_APPROVE |
    @pki.PKI_CAP_CERT_REVOKE |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_PROVIDER_RECOVER

  let (master_der, master_parsed) = r1_build_x509_cert(
    b'\x01',
    master_id,
    master_cn,
    master_ski,
    master_kp.public_key,
    master_kp.seed,
    now_s - 3600L,
    now_s + 86_400L * 365L,
    {
      role: @pki.PkiRole::Master,
      instance_id: inst_id,
      tenant: None,
      namespace_str: None,
      session_id: None,
      quotas: q,
      rules: [
        {
          tenant: None,
          workspace: None,
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: all_pki_caps,
        },
      ],
    },
    [],
  )

  let tenant_id_b = make_fixed_bytes(16, b'\x52')
  let pfm_host = @pki.format_uri_host(inst_hex, Some("pfm"))
  let (tenant_der, tenant_parsed) = r1_build_x509_cert(
    b'\x02',
    tenant_id_b,
    master_parsed.subject_cn,
    master_parsed.ski,
    tenant_kp.public_key,
    master_kp.seed,
    now_s - 600L,
    now_s + 86_400L * 30L,
    {
      role: @pki.PkiRole::Tenant,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/*"),
      session_id: None,
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: None,
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: all_pki_caps,
        },
      ],
    },
    [pfm_host],
  )

  // Multi-rule leaf: ONLY `recall` on ws-a, ONLY `checkpoint` + `recall` on ws-b!
  // Must NEVER gain `checkpoint` on ws-a!
  let split_sid = make_fixed_bytes(16, b'\x53')
  let split_rules_raw : Array[@pki.CapRule] = [
    {
      tenant: Some("pfm"),
      workspace: Some("ws-a"),
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: @pki.PKI_CAP_CONTEXT_RECALL,
    },
    {
      tenant: Some("pfm"),
      workspace: Some("ws-b"),
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: @pki.PKI_CAP_CHECKPOINT_WRITE | @pki.PKI_CAP_CONTEXT_RECALL,
    },
  ]
  let split_rules = @pki.sort_cap_rules_canonical(split_rules_raw).unwrap()
  let (split_der, split_parsed) = r1_build_x509_cert(
    b'\x03',
    split_sid,
    tenant_parsed.subject_cn,
    tenant_parsed.ski,
    split_kp.public_key,
    tenant_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/*"),
      session_id: Some(split_sid),
      quotas: q,
      rules: split_rules,
    },
    [],
  )

  // Leaf with ONLY `flush:delete` + `context:recall` (NO `flush:write`!)
  let del_sid = make_fixed_bytes(16, b'\x54')
  let (del_der, del_parsed) = r1_build_x509_cert(
    b'\x04',
    del_sid,
    tenant_parsed.subject_cn,
    tenant_parsed.ski,
    del_only_kp.public_key,
    tenant_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/ws-a"),
      session_id: Some(del_sid),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("ws-a"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_FLUSH_DELETE | @pki.PKI_CAP_CONTEXT_RECALL,
        },
      ],
    },
    [],
  )

  // Approval leaf derived strictly from PKI Approval role + EKU!
  let appr_id_b = make_fixed_bytes(16, b'\x55')
  let (appr_der, _appr_parsed) = r1_build_x509_cert(
    b'\x05',
    appr_id_b,
    tenant_parsed.subject_cn,
    tenant_parsed.ski,
    appr_kp.public_key,
    tenant_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Approval,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/*"),
      session_id: None,
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: None,
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_PLAN_APPROVE,
        },
      ],
    },
    [],
  )

  let vctx : @pki.VerifierTrustContext = {
    instance_id: inst_id,
    policy_digest_hex: policy_digest,
    trust_epoch: 1L,
    pinned_anchors: [
      {
        anchor_der: master_der,
        der_sha256_hex: master_parsed.der_sha256_hex,
        instance_id: inst_id,
        trust_epoch: 1L,
        activate_utc_s: now_s - 3600L,
        retire_utc_s: None,
      },
    ],
    clock_high_water_s: now_s - 60L,
  }

  let svc = DreamscapeService::open(
    db_path,
    hw_path,
    inst_id,
    boot_id,
    policy_digest,
    now_s,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()

  // RB-01: Refuses enrolling leaf BEFORE its issuer Tenant CA is enrolled!
  match
    svc.enroll_verified_cert_chain(
      [split_der, tenant_der, master_der],
      vctx,
      peer,
      "launch-split",
      now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "ISSUER_CA_NOT_ENROLLED")
    }
    Ok(_) => abort("leaf with unenrolled issuer CA MUST be refused")
  }

  // Enroll Master -> Tenant CA -> leaves strictly via `@pki.verify_certificate_chain`!
  let enr_master = svc
    .enroll_verified_cert_chain([master_der], vctx, peer, "launch-master", now_s)
    .unwrap()
  assert_true(enr_master.is_revoker)
  assert_false(enr_master.is_approval_leaf)

  let enr_tenant = svc
    .enroll_verified_cert_chain(
      [tenant_der, master_der],
      vctx,
      peer,
      "launch-tenant",
      now_s,
    )
    .unwrap()
  assert_true(enr_tenant.is_revoker)

  // RB-01: Plain INSERT rejects re-enrolling an already-enrolled cert (no overwrite!)
  match
    svc.enroll_verified_cert_chain(
      [tenant_der, master_der],
      vctx,
      peer,
      "launch-tenant-overwrite",
      now_s,
    ) {
    Err(d) => assert_eq(d.error_code, "CERT_ALREADY_ENROLLED")
    Ok(_) => abort("duplicate enroll_verified_cert_chain must fail")
  }

  let enr_split = svc
    .enroll_verified_cert_chain(
      [split_der, tenant_der, master_der],
      vctx,
      peer,
      "launch-split",
      now_s,
    )
    .unwrap()
  assert_false(enr_split.is_revoker)
  assert_false(enr_split.is_approval_leaf)

  let enr_del = svc
    .enroll_verified_cert_chain(
      [del_der, tenant_der, master_der],
      vctx,
      peer,
      "launch-del",
      now_s,
    )
    .unwrap()
  assert_false(enr_del.is_revoker)

  let enr_appr = svc
    .enroll_verified_cert_chain(
      [appr_der, tenant_der, master_der],
      vctx,
      peer,
      "launch-appr",
      now_s,
    )
    .unwrap()
  assert_true(enr_appr.is_approval_leaf)
  assert_false(enr_appr.is_revoker)

  // Register ws-a (holder = del_only leaf) and ws-b (holder = split leaf)
  let init_head = sha256_hex("k15-r1")
  let init_plan = sha256_hex("plan-r1")
  let init_rev = sha256_hex("rev-r1")
  assert_true(
    svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-a",
      active_holder_id: "del-holder",
      holder_epoch: 1L,
      k15_head_sha256_hex: init_head,
      active_writer_cert_hex: enr_del.cert_sha256_hex,
      active_writer_spki_hex: enr_del.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: init_rev,
      live_plan_hex: init_plan,
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )
  // Note 10 / RB-01: Plain INSERT refuses re-registering existing workspace (cannot roll back epoch 1 -> 0!)
  match
    svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-a",
      active_holder_id: "hijack",
      holder_epoch: 0L,
      k15_head_sha256_hex: init_head,
      active_writer_cert_hex: enr_del.cert_sha256_hex,
      active_writer_spki_hex: enr_del.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: init_rev,
      live_plan_hex: init_plan,
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    }) {
    Err(d) => assert_eq(d.error_code, "WORKSPACE_ALREADY_REGISTERED")
    Ok(_) => abort("register_workspace MUST NOT overwrite or lower epoch")
  }
  assert_true(
    svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-b",
      active_holder_id: "split-holder",
      holder_epoch: 0L,
      k15_head_sha256_hex: init_head,
      active_writer_cert_hex: enr_split.cert_sha256_hex,
      active_writer_spki_hex: enr_split.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: init_rev,
      live_plan_hex: init_plan,
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )

  // RB-04 Check 1: Multi-rule leaf gets `recall` on ws-a, DENIED `checkpoint` on ws-a!
  let split_lease_a = svc
    .issue_recall_lease(
      enr_split.cert_sha256_hex,
      peer,
      "launch-split",
      "ws-a",
      sha256_hex("pkt-a"),
      now_s,
      now_mono,
    )
    .unwrap()
  let split_lease_a_b = hex_to_bytes(split_lease_a.lease_id_hex).unwrap()
  let split_cert_b = hex_to_bytes(split_parsed.der_sha256_hex).unwrap()
  let args_ck = make_canonical_args("ckpt-ws-a")
  let ch_a = issue_conn_challenge(
    svc,
    peer,
    "conn-split",
    WIRE_PROFILE_NATIVE_V2,
    now_s,
    now_mono,
  )
  let env_ck_a = sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: split_cert_b,
      session_id: split_sid,
      connection_challenge: ch_a,
      request_id: make_fixed_bytes(16, b'\x61'),
      operation: { capability_bit: 5, command_verb: "checkpoint:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-a"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_ck),
      expires_utc_s: now_s + 30L,
      lease_id: Some(split_lease_a_b),
      approval_sha256: None,
      share_sha256: None,
    },
    split_kp.seed,
  )
  match
    svc.execute_request({
      connection_id: "conn-split",
      peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-split",
      envelope: env_ck_a,
      args_cbor: args_ck,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CAPABILITY_DENIED")
    }
    Ok(_) => abort("multi-rule leaf MUST NOT get checkpoint on ws-a")
  }
  r1_assert_ws_unchanged(svc, "pfm", "ws-a", 1L, 0L)

  // Same multi-rule leaf DOES get `checkpoint:write` on ws-b!
  let split_lease_b = svc
    .issue_recall_lease(
      enr_split.cert_sha256_hex,
      peer,
      "launch-split",
      "ws-b",
      sha256_hex("pkt-b"),
      now_s,
      now_mono,
    )
    .unwrap()
  let split_lease_b_b = hex_to_bytes(split_lease_b.lease_id_hex).unwrap()
  let ch_b = issue_conn_challenge(
    svc,
    peer,
    "conn-split",
    WIRE_PROFILE_NATIVE_V2,
    now_s,
    now_mono,
  )
  let env_ck_b = sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: split_cert_b,
      session_id: split_sid,
      connection_challenge: ch_b,
      request_id: make_fixed_bytes(16, b'\x62'),
      operation: { capability_bit: 5, command_verb: "checkpoint:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-b"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_ck),
      expires_utc_s: now_s + 30L,
      lease_id: Some(split_lease_b_b),
      approval_sha256: None,
      share_sha256: None,
    },
    split_kp.seed,
  )
  assert_true(
    svc.execute_request({
      connection_id: "conn-split",
      peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-split",
      envelope: env_ck_b,
      args_cbor: args_ck,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(Executed(_, _, 2L)),
  )

  // RB-04 Check 2: `flush:delete`-only leaf MUST NOT get `flush:write`!
  let del_lease = svc
    .issue_recall_lease(
      enr_del.cert_sha256_hex,
      peer,
      "launch-del",
      "ws-a",
      sha256_hex("pkt-del"),
      now_s,
      now_mono,
    )
    .unwrap()
  let del_lease_b = hex_to_bytes(del_lease.lease_id_hex).unwrap()
  let del_cert_b = hex_to_bytes(del_parsed.der_sha256_hex).unwrap()
  let ch_fw = issue_conn_challenge(
    svc,
    peer,
    "conn-del",
    WIRE_PROFILE_NATIVE_V2,
    now_s,
    now_mono,
  )
  let args_fw = make_canonical_args("flush-write-probe")
  let env_fw = sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: del_cert_b,
      session_id: del_sid,
      connection_challenge: ch_fw,
      request_id: make_fixed_bytes(16, b'\x63'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-a"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_fw),
      expires_utc_s: now_s + 30L,
      lease_id: Some(del_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    del_only_kp.seed,
  )
  match
    svc.execute_request({
      connection_id: "conn-del",
      peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-del",
      envelope: env_fw,
      args_cbor: args_fw,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CAPABILITY_DENIED")
    }
    Ok(_) => abort("flush:delete-only leaf MUST NOT get flush:write")
  }
  r1_assert_ws_unchanged(svc, "pfm", "ws-a", 1L, 0L)

  // RB-01 Check 3: Real Unix socket daemon path (`unix_listen` -> `unix_connect` -> `unix_accept` ->
  // `negotiate_unix_connection` (kernel SO_PEERCRED + WireHello) -> client signs -> `dispatch_unix_command`)!
  let lfd = unix_listen(sock_path).unwrap()
  let cfd = unix_connect(sock_path).unwrap()
  let sfd = unix_accept(lfd, 2000).unwrap()
  let hello_v2 = encode_wire_hello({
    client_versions: [@contracts.DREAMSCAPE_WIRE_V2],
    max_frame_bytes: 8192,
    profile_id: WIRE_PROFILE_NATIVE_V2,
  }).unwrap()
  assert_true(socket_send_frame(cfd, hello_v2, 8192) is Ok(_))
  let srv_conn = svc
    .negotiate_unix_connection(sfd, 2000, now_s, now_mono, server_max_frame=8192)
    .unwrap()
  let cli_hello_ok_bytes = socket_recv_frame(cfd, 8192, 2000).unwrap()
  let srv_challenge = match
    decode_wire_message(cli_hello_ok_bytes, Some(2), 8192) {
    Ok(HelloOk(ok)) => ok.challenge
    _ => abort("expected WireHelloOk from negotiate_unix_connection")
  }
  let rid_daemon = make_fixed_bytes(16, b'\x64')
  let daemon_args = make_canonical_args("ckpt-via-daemon")
  let daemon_env = sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: split_cert_b,
      session_id: split_sid,
      connection_challenge: srv_challenge,
      request_id: rid_daemon,
      operation: { capability_bit: 5, command_verb: "checkpoint:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-b"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(daemon_args),
      expires_utc_s: now_s + 30L,
      lease_id: Some(split_lease_b_b),
      approval_sha256: None,
      share_sha256: None,
    },
    split_kp.seed,
  )
  let daemon_wire = encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
    request_id: rid_daemon,
    envelope_cbor: encode_signed_envelope(daemon_env).unwrap(),
    args_cbor: daemon_args,
    trace_id: Some("r1-daemon-trace"),
  }).unwrap()
  assert_true(socket_send_frame(cfd, daemon_wire, 8192) is Ok(_))
  let served_peer = svc
    .dispatch_unix_command(sfd, srv_conn, 2000, "launch-split", now_s, now_mono)
    .unwrap()
  assert_eq(served_peer.uid, peer.uid)
  let cli_reply = socket_recv_frame(cfd, 8192, 2000).unwrap()
  match decode_wire_message(cli_reply, Some(2), 8192) {
    Ok(ResultMsg(r)) => {
      assert_eq(r.request_id, rid_daemon)
      assert_eq(r.outcome_code, 0)
    }
    _ => abort("expected v2 WireResultMsg from daemon serve loop")
  }
  unix_close(cfd)
  unix_close(sfd)

  // Also exercise `accept_and_dispatch_once` directly on an unsupported-version handshake!
  let cfd_bad = unix_connect(sock_path).unwrap()
  let bad_h = encode_wire_hello({
    client_versions: [99],
    max_frame_bytes: 4096,
    profile_id: WIRE_PROFILE_NATIVE_V2,
  }).unwrap()
  assert_true(socket_send_frame(cfd_bad, bad_h, 4096) is Ok(_))
  match
    svc.accept_and_dispatch_once(
      lfd,
      2000,
      2000,
      "launch-split",
      now_s,
      now_mono,
      server_max_frame=4096,
    ) {
    Err(d) => assert_eq(d.error_code, "UNSUPPORTED_WIRE_VERSION")
    Ok(_) => abort("unsupported wire version must fail in accept_and_dispatch_once")
  }
  unix_close(cfd_bad)
  unix_close(lfd)
  fs_unlink(sock_path)

  svc.close()
  cleanup_test_files(db_path, hw_path)
}

// ============================================================================
// Test 13: RB-05 — Signed Provider Reservation Creation, Bound `sign:recover`,
// Cross-Reservation Denial & Atomic `changes()==1` Single-Reconcile Guard
// ============================================================================

///|
test "RB-05: authenticated reservation creation, signed reservation_id & intent binding, cross-reservation denial & atomic single-reconcile" {
  let f = build_fixture("r1_rb05_reservations")
  let codex_lease = f.svc
    .issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-r05"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()

  // Create res-A and res-B via authenticated `create_signed_provider_reservation`
  let mk_reserve_input = fn(res_id : String, rid_byte : Byte) -> RequestExecutionInput {
    let args = make_canonical_args(res_id)
    let ch = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-res",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: make_fixed_bytes(16, rid_byte),
        operation: { capability_bit: 8, command_verb: "flush:write" },
        target: {
          tenant: "pfm",
          workspace: Some("pfm"),
          kind: TARGET_KIND_WORKSPACE,
          resource_id: None,
        },
        args_sha256: sha256_bytes(args),
        expires_utc_s: f.now_s + 60L,
        lease_id: Some(codex_lease_b),
        approval_sha256: None,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    {
      connection_id: "conn-res",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }
  }

  let res_a = f.svc
    .create_signed_provider_reservation(
      "res-A",
      100L,
      mk_reserve_input("res-A", b'\x11'),
    )
    .unwrap()
  let _res_b = f.svc
    .create_signed_provider_reservation(
      "res-B",
      200L,
      mk_reserve_input("res-B", b'\x12'),
    )
    .unwrap()

  // Plain INSERT rejects duplicate reservation creation!
  match
    f.svc.create_signed_provider_reservation(
      "res-A",
      100L,
      mk_reserve_input("res-A", b'\x13'),
    ) {
    Err(d) => assert_eq(d.error_code, "RESERVATION_ALREADY_EXISTS")
    Ok(_) => abort("duplicate reservation MUST fail (plain INSERT)")
  }

  let mk_recover_input = fn(
    signed_res_id : String,
    signed_intent : String,
    rid_byte : Byte,
  ) -> RequestExecutionInput {
    let args = cbor_encode(
      CborValue::CArray([
        CborValue::CText(signed_res_id),
        CborValue::CText(signed_intent),
      ]),
    ).unwrap()
    let ch = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-rec",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: make_fixed_bytes(16, rid_byte),
        operation: { capability_bit: 19, command_verb: "sign:recover" },
        target: {
          tenant: "pfm",
          workspace: Some("pfm"),
          kind: TARGET_KIND_WORKSPACE,
          resource_id: None,
        },
        args_sha256: sha256_bytes(args),
        expires_utc_s: f.now_s + 60L,
        lease_id: Some(codex_lease_b),
        approval_sha256: None,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    {
      connection_id: "conn-rec",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }
  }

  // RB-05 Negative 1: Request signed for "res-A" trying to reconcile "res-B" MUST BE DENIED!
  match
    f.svc.recover_provider_reservation(
      "res-B",
      mk_recover_input("res-A", res_a.intent_digest_hex, b'\x21'),
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_ID_MISMATCH")
    }
    Ok(_) => abort("signed res-A request MUST NOT reconcile res-B")
  }
  assert_eq(
    f.svc.load_provider_reservation("res-B").unwrap().status,
    ProviderReservationStatus::Reserved,
  )

  // RB-05 Negative 2: Wrong intent_digest_hex MUST BE DENIED!
  match
    f.svc.recover_provider_reservation(
      "res-A",
      mk_recover_input("res-A", sha256_hex("wrong-intent"), b'\x22'),
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_INTENT_MISMATCH")
    }
    Ok(_) => abort("wrong intent_digest_hex MUST fail")
  }

  // Valid recovery of res-A succeeds once
  let rec_ok = f.svc
    .recover_provider_reservation(
      "res-A",
      mk_recover_input("res-A", res_a.intent_digest_hex, b'\x23'),
    )
    .unwrap()
  assert_eq(rec_ok.status, ProviderReservationStatus::Reconciled)

  // RB-05 Negative 3: Second recovery fails inside BEGIN IMMEDIATE (`changes() == 0`)!
  match
    f.svc.recover_provider_reservation(
      "res-A",
      mk_recover_input("res-A", res_a.intent_digest_hex, b'\x24'),
    ) {
    Err(d) => assert_eq(d.error_code, "RESERVATION_NOT_PENDING")
    Ok(_) => abort("double reconciliation of res-A must fail")
  }

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 14: RB-10 — All 3 Revocation Fail-Open Bugs Fixed & Verified
// ============================================================================

///|
test "RB-10: missing high-water witness fails closed on existing DB, missing issuer CA fails closed, DB error fails closed" {
  let f = build_fixture("r1_rb10_fail_closed")
  // Revoke codex session so DB has real state & epochs
  assert_true(
    f.svc.commit_local_revocation(
      f.ca_cert_hex,
      REVOKE_KIND_SESSION,
      f.codex_session_id,
      1,
      None,
      f.now_s,
    )
    is Ok(1L),
  )
  f.svc.close()

  // Bug 1: Delete external highwater.witness on an EXISTING DB -> MUST fail closed (NOT recreate witness!)
  fs_unlink(f.hw_path)
  let svc_missing_hw = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    f.now_s + 1L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  assert_true(svc_missing_hw.rollback_detected)
  assert_false(fs_exists(f.hw_path)) // NEVER silently recreated!
  match
    svc_missing_hw.issue_recall_lease(
      f.muse_cert_hex,
      f.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-missing-hw"),
      f.now_s + 1L,
      f.now_mono + 1000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_ROLLBACK_DETECTED")
    }
    Ok(_) => abort("missing highwater witness on existing DB MUST fail closed")
  }
  svc_missing_hw.close()
  cleanup_test_files(f.db_path, f.hw_path)

  // Bug 2: Missing non-empty issuer CA in chain walk MUST fail closed (`ISSUER_CA_MISSING`)!
  let f2 = build_fixture("r1_rb10_missing_issuer")
  // Simulate missing issuer row (delete Tenant CA directly in SQLite while leaf still references it)
  assert_true(
    f2.svc.db.exec(
      "DELETE FROM enrolled_certs WHERE cert_sha256_hex = '" +
      f2.ca_cert_hex +
      "'",
    )
    is Ok(_),
  )
  let muse_cert = f2.svc.lookup_cert(f2.muse_cert_hex).unwrap()
  assert_true(f2.svc.is_cert_or_chain_revoked(muse_cert))
  match
    f2.svc.issue_recall_lease(
      f2.muse_cert_hex,
      f2.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-no-ca"),
      f2.now_s,
      f2.now_mono,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "ISSUER_CA_MISSING")
    }
    Ok(_) => abort("leaf with missing issuer CA MUST fail closed")
  }

  // Bug 3: Closed DB handle causes `is_revoked_entry_checked` to return Err (`REVOCATION_DB_ERROR`), NEVER Ok(false)!
  f2.svc.close()
  let muse_sid_hex = bytes_to_hex(f2.muse_session_id)
  match f2.svc.is_revoked_entry_checked(REVOKE_KIND_SESSION, muse_sid_hex) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "REVOCATION_DB_ERROR")
    }
    Ok(_) => abort("DB error on revocation check MUST fail closed")
  }
  assert_true(f2.svc.is_revoked_entry(REVOKE_KIND_SESSION, muse_sid_hex))
  cleanup_test_files(f2.db_path, f2.hw_path)
}

// ============================================================================
// Test 15: RB-11 — Tenant Confinement on Approvals & Revocations + Per-Issuer Freshness
// ============================================================================

///|
test "RB-11: evil-tenant approver denied, evil-tenant revoker denied cross-tenant & evil short next_update does not DoS pfm" {
  let f = build_fixture("r1_rb11_tenant_confinement")
  // Enroll separate `evil` Tenant CA, `evil` approval leaf, and `evil` session leaf!
  let evil_ca_kp = ed25519_keypair_from_seed(make_test_seed(301)).unwrap()
  let evil_appr_kp = ed25519_keypair_from_seed(make_test_seed(302)).unwrap()
  let evil_sess_kp = ed25519_keypair_from_seed(make_test_seed(303)).unwrap()
  let evil_ca_bytes = sha256_bytes(str_to_utf8("cert:evil-ca"))
  let evil_ca_hex = bytes_to_hex(evil_ca_bytes)
  let evil_appr_bytes = sha256_bytes(str_to_utf8("cert:evil-appr"))
  let evil_appr_hex = bytes_to_hex(evil_appr_bytes)
  let evil_sess_bytes = sha256_bytes(str_to_utf8("cert:evil-sess"))
  let evil_sess_hex = bytes_to_hex(evil_sess_bytes)
  let evil_sid = make_fixed_bytes(16, b'\xe1')
  let nb_ms = (f.now_s - 600L) * 1000L
  let na_ms = (f.now_s + 3600L) * 1000L

  assert_true(
    f.svc.enroll_cert({
      cert_sha256_hex: evil_ca_hex,
      spki_sha256_hex: sha256_bytes_hex(evil_ca_kp.public_key),
      public_key: evil_ca_kp.public_key,
      issuer_ca_sha256_hex: "",
      issuer_ski_serial: "evil-ca:0001",
      scope: {
        instance_id_hex: bytes_to_hex(f.instance_id),
        tenant_id: "evil",
        namespace_prefix: "tenant:evil/*",
        role: @contracts.CertRole::TenantCa,
        path_len: 0,
        capability_mask: @contracts.CAP_REVOKE | @contracts.CAP_CONTEXT_RECALL,
        limits: default_test_limits(),
        not_before_ms: nb_ms,
        not_after_ms: na_ms,
      },
      bound_uid: f.peer.uid,
      bound_gid: f.peer.gid,
      launch_id: "launch-evil-ca",
      session_id_hex: "",
      is_approval_leaf: false,
      is_revoker: true,
    })
    is Ok(_),
  )
  assert_true(
    f.svc.enroll_cert({
      cert_sha256_hex: evil_appr_hex,
      spki_sha256_hex: sha256_bytes_hex(evil_appr_kp.public_key),
      public_key: evil_appr_kp.public_key,
      issuer_ca_sha256_hex: evil_ca_hex,
      issuer_ski_serial: "evil-ca:0002",
      scope: {
        instance_id_hex: bytes_to_hex(f.instance_id),
        tenant_id: "evil",
        namespace_prefix: "tenant:evil/*",
        role: @contracts.CertRole::SessionLeaf,
        path_len: 0,
        capability_mask: @contracts.CAP_PLAN_APPROVE,
        limits: default_test_limits(),
        not_before_ms: nb_ms,
        not_after_ms: na_ms,
      },
      bound_uid: f.peer.uid,
      bound_gid: f.peer.gid,
      launch_id: "launch-evil-appr",
      session_id_hex: "",
      is_approval_leaf: true,
      is_revoker: false,
    })
    is Ok(_),
  )
  assert_true(
    f.svc.enroll_cert({
      cert_sha256_hex: evil_sess_hex,
      spki_sha256_hex: sha256_bytes_hex(evil_sess_kp.public_key),
      public_key: evil_sess_kp.public_key,
      issuer_ca_sha256_hex: evil_ca_hex,
      issuer_ski_serial: "evil-ca:0003",
      scope: {
        instance_id_hex: bytes_to_hex(f.instance_id),
        tenant_id: "evil",
        namespace_prefix: "tenant:evil/evilws",
        role: @contracts.CertRole::SessionLeaf,
        path_len: 0,
        capability_mask: @contracts.CAP_CONTEXT_RECALL,
        limits: default_test_limits(),
        not_before_ms: nb_ms,
        not_after_ms: na_ms,
      },
      bound_uid: f.peer.uid,
      bound_gid: f.peer.gid,
      launch_id: "launch-evil-sess",
      session_id_hex: bytes_to_hex(evil_sid),
      is_approval_leaf: false,
      is_revoker: false,
    })
    is Ok(_),
  )
  assert_true(
    f.svc.register_workspace({
      tenant_id: "evil",
      workspace_id: "evilws",
      active_holder_id: "evil-holder",
      holder_epoch: 0L,
      k15_head_sha256_hex: sha256_hex("evil-head"),
      active_writer_cert_hex: evil_sess_hex,
      active_writer_spki_hex: sha256_bytes_hex(evil_sess_kp.public_key),
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: sha256_hex("evil-rev"),
      live_plan_hex: sha256_hex("evil-plan"),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )

  // RB-11 Check 1: `evil` approval leaf trying to approve `kg:reset` on `pfm/pfm` -> DENIED (`APPROVER_SCOPE_DENIED`)!
  let codex_lease = f.svc
    .issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-r11"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let pfm_target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let reset_args = make_canonical_args("evil-approved-reset")
  let evil_appr_body = encode_approval_body({
    instance_id: f.instance_id,
    approval_id: make_fixed_bytes(16, b'\xe2'),
    approval_cert_der_sha256: evil_appr_bytes,
    session_cert_der_sha256: f.codex_cert_bytes,
    operation: op_reset,
    target: pfm_target,
    args_sha256: sha256_bytes(reset_args),
    reviewed_plan_sha256: f.init_plan,
    target_revision_sha256: f.init_rev,
    expires_utc_s: f.now_s + 120L,
  }).unwrap()
  let evil_appr_env = sign_canonical_envelope(
    DOMAIN_APPROVAL_V1,
    evil_appr_body,
    evil_appr_kp.seed,
  ).unwrap()
  let ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r11",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let req_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch1,
      request_id: make_fixed_bytes(16, b'\xe3'),
      operation: op_reset,
      target: pfm_target,
      args_sha256: sha256_bytes(reset_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: Some(sha256_bytes(evil_appr_body)),
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-r11",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: req_env,
      args_cbor: reset_args,
      approval_envelope: Some(evil_appr_env),
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVER_SCOPE_DENIED")
    }
    Ok(_) => abort("evil tenant approval leaf MUST NOT approve pfm/pfm")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // RB-11 Check 2: `evil` Tenant CA trying to revoke `pfm` session (batch AND local) -> DENIED!
  let genesis_prev = hex_to_bytes(REVOCATION_GENESIS_PREV_HEX).unwrap()
  let evil_cross_batch_body = encode_revocation_batch_body({
    instance_id: f.instance_id,
    issuer_cert_der_sha256: evil_ca_bytes,
    sequence: 1L,
    previous_sha256: genesis_prev,
    issued_utc_s: f.now_s,
    next_update_utc_s: f.now_s + 5L,
    entries: [
      { kind: REVOKE_KIND_SESSION, target_id: f.codex_session_id, reason: 1 },
    ],
  }).unwrap()
  let evil_cross_batch = sign_canonical_envelope(
    DOMAIN_REVOCATION_V1,
    evil_cross_batch_body,
    evil_ca_kp.seed,
  ).unwrap()
  match f.svc.import_revocation_batch(evil_cross_batch, f.now_s) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REVOCATION_CROSS_TENANT_DENIED")
    }
    Ok(_) => abort("evil CA batch MUST NOT revoke pfm session")
  }
  match
    f.svc.commit_local_revocation(
      evil_ca_hex,
      REVOKE_KIND_SESSION,
      f.codex_session_id,
      1,
      None,
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REVOCATION_CROSS_TENANT_DENIED")
    }
    Ok(_) => abort("evil CA local revocation MUST NOT revoke pfm session")
  }
  assert_false(f.svc.is_revoked_entry(REVOKE_KIND_SESSION, f.codex_session_hex))

  // RB-11 Check 3: `evil` Tenant CA imports valid own-tenant batch with short `next_update = now + 5s`;
  // at `now + 10s`, `evil` fails with `REVOCATION_VIEW_STALE` (exit 1), while `pfm` STILL SUCCEEDS!
  let evil_own_body = encode_revocation_batch_body({
    instance_id: f.instance_id,
    issuer_cert_der_sha256: evil_ca_bytes,
    sequence: 1L,
    previous_sha256: genesis_prev,
    issued_utc_s: f.now_s,
    next_update_utc_s: f.now_s + 5L,
    entries: [],
  }).unwrap()
  let evil_own_batch = sign_canonical_envelope(
    DOMAIN_REVOCATION_V1,
    evil_own_body,
    evil_ca_kp.seed,
  ).unwrap()
  assert_true(f.svc.import_revocation_batch(evil_own_batch, f.now_s) is Ok(_))
  // At now + 10s, evil leaf fails closed (`REVOCATION_VIEW_STALE`)
  match
    f.svc.issue_recall_lease(
      evil_sess_hex,
      f.peer,
      "launch-evil-sess",
      "evilws",
      sha256_hex("pkt-evil-stale"),
      f.now_s + 10L,
      f.now_mono + 10_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "REVOCATION_VIEW_STALE")
    }
    Ok(_) => abort("evil leaf under stale evil CA must fail closed")
  }
  // At the exact same timestamp `now + 10s`, pfm leaf is 100% UNAFFECTED!
  assert_true(
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-pfm-healthy"),
      f.now_s + 10L,
      f.now_mono + 10_000L,
    )
    is Ok(_),
  )

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 16: RB-12 — Publication Guard Rechecks Approver Revocation, Approval Expiry,
// Request Expiry & Resource Quotas INSIDE `BEGIN IMMEDIATE`
// ============================================================================

///|
test "RB-12: publication guard rechecks approver revocation, approval expiry, request expiry & quotas inside commit transaction" {
  let f = build_fixture("r1_rb12_pub_guard")
  let lease = f.svc
    .issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-r12"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let lease_b = hex_to_bytes(lease.lease_id_hex).unwrap()
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let args = make_canonical_args("rb12-reset")

  let stage_approved = fn(
    appr_byte : Byte,
    req_byte : Byte,
    appr_exp : Int64,
    req_exp : Int64,
  ) -> StagedPublication {
    let ab = encode_approval_body({
      instance_id: f.instance_id,
      approval_id: make_fixed_bytes(16, appr_byte),
      approval_cert_der_sha256: f.approval_cert_bytes,
      session_cert_der_sha256: f.codex_cert_bytes,
      operation: op_reset,
      target,
      args_sha256: sha256_bytes(args),
      reviewed_plan_sha256: f.init_plan,
      target_revision_sha256: f.init_rev,
      expires_utc_s: appr_exp,
    }).unwrap()
    let aenv = sign_canonical_envelope(DOMAIN_APPROVAL_V1, ab, f.approval_kp.seed).unwrap()
    let ch = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-r12",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let renv = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: make_fixed_bytes(16, req_byte),
        operation: op_reset,
        target,
        args_sha256: sha256_bytes(args),
        expires_utc_s: req_exp,
        lease_id: Some(lease_b),
        approval_sha256: Some(sha256_bytes(ab)),
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    f.svc
      .admit_and_stage_request({
        connection_id: "conn-r12",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-codex-0",
        envelope: renv,
        args_cbor: args,
        approval_envelope: Some(aenv),
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 1,
        token_cost: 10L,
        fault: WriteBoundaryFault::NoFault,
      })
      .unwrap()
  }

  // Check 1: Stage `kg:reset` with valid approval, advance past approval expiry -> DENIED at commit!
  let staged_appr_exp = stage_approved(
    b'\x11',
    b'\x21',
    f.now_s + 10L,
    f.now_s + 60L,
  )
  match
    f.svc.commit_staged_publication(
      staged_appr_exp,
      f.now_s + 15L,
      f.now_mono + 15_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVAL_EXPIRED")
    }
    Ok(_) => abort("expired approval at commit MUST fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // Check 2: Stage `kg:reset`, advance past request expiry -> DENIED at commit!
  let staged_req_exp = stage_approved(
    b'\x12',
    b'\x22',
    f.now_s + 120L,
    f.now_s + 20L,
  )
  match
    f.svc.commit_staged_publication(
      staged_req_exp,
      f.now_s + 25L,
      f.now_mono + 25_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REQUEST_EXPIRED_AT_PUBLISH")
    }
    Ok(_) => abort("expired request at commit MUST fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // Check 3: Stage `kg:reset` with valid approval, REVOKE approver leaf, commit -> DENIED (`APPROVAL_CERT_REVOKED`)!
  let staged_rev_appr = stage_approved(
    b'\x13',
    b'\x23',
    f.now_s + 180L,
    f.now_s + 180L,
  )
  assert_true(
    f.svc.commit_local_revocation(
      f.ca_cert_hex,
      REVOKE_KIND_CERT,
      str_to_utf8("ca-ski:0002"), // approval_cert issuer_ski_serial!
      1,
      None,
      f.now_s + 26L,
    )
    is Ok(_),
  )
  match
    f.svc.commit_staged_publication(
      staged_rev_appr,
      f.now_s + 26L,
      f.now_mono + 26_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVAL_CERT_REVOKED")
    }
    Ok(_) => abort("revoked approver at publication guard MUST fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // Check 4: Two concurrent staged writes each requesting 600 KiB on 1 MiB quota ->
  // first commits, second fails INSIDE commit transaction with `QUOTA_EXCEEDED_AT_PUBLISH` (exit 4)!
  let stage_sized_write = fn(req_byte : Byte) -> StagedPublication {
    let wargs = make_canonical_args("sized-write")
    let ch = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-q",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s + 26L,
      f.now_mono + 26_000L,
    )
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: make_fixed_bytes(16, req_byte),
        operation: { capability_bit: 8, command_verb: "flush:write" },
        target,
        args_sha256: sha256_bytes(wargs),
        expires_utc_s: f.now_s + 120L,
        lease_id: Some(lease_b),
        approval_sha256: None,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    f.svc
      .admit_and_stage_request({
        connection_id: "conn-q",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-codex-0",
        envelope: env,
        args_cbor: wargs,
        approval_envelope: None,
        now_utc_s: f.now_s + 26L,
        now_mono_ms: f.now_mono + 26_000L,
        requested_bytes: 600_000L,
        requested_inodes: 10L,
        turn_cost: 1,
        token_cost: 10L,
        fault: WriteBoundaryFault::NoFault,
      })
      .unwrap()
  }
  let sq1 = stage_sized_write(b'\x31')
  let sq2 = stage_sized_write(b'\x32')
  assert_true(
    f.svc.commit_staged_publication(
      sq1,
      f.now_s + 26L,
      f.now_mono + 26_000L,
      WriteBoundaryFault::NoFault,
    )
    is Ok(Executed(_, _, 2L)),
  )
  match
    f.svc.commit_staged_publication(
      sq2,
      f.now_s + 26L,
      f.now_mono + 26_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 4)
      assert_eq(d.error_code, "QUOTA_EXCEEDED_AT_PUBLISH")
    }
    Ok(_) => abort("quota race at commit guard MUST fail with exit 4")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 2L, 1L)

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 17: RB-13 — Read-Only Verbs Never Mutate Generation / Void Approvals
// & Signed `context:recall` Lease Issuance (`DMT-016`)
// ============================================================================

///|
test "RB-13: read-only verbs do not advance generation or void pending approvals; issue_signed_recall_lease verifies PoP & delivery" {
  let f = build_fixture("r1_rb13_verb_routing")
  let codex_lease = f.svc
    .issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-r13-codex"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()

  // Pre-sign an owner approval for `kg:reset` bound to current gen=1 `init_rev`!
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let reset_args = make_canonical_args("reset-after-reads")
  let appr_body = encode_approval_body({
    instance_id: f.instance_id,
    approval_id: make_fixed_bytes(16, b'\x91'),
    approval_cert_der_sha256: f.approval_cert_bytes,
    session_cert_der_sha256: f.codex_cert_bytes,
    operation: op_reset,
    target,
    args_sha256: sha256_bytes(reset_args),
    reviewed_plan_sha256: f.init_plan,
    target_revision_sha256: f.init_rev,
    expires_utc_s: f.now_s + 180L,
  }).unwrap()
  let appr_env = sign_canonical_envelope(
    DOMAIN_APPROVAL_V1,
    appr_body,
    f.approval_kp.seed,
  ).unwrap()

  // Reader seat M1 runs SIGNED `context:recall` via `issue_signed_recall_lease` (PoP + challenge + delivery)!
  let pkt_m1 = sha256_hex("pkt-m1-signed")
  let recall_args = cbor_encode(
    CborValue::CArray([CborValue::CText("deliv-m1-01"), CborValue::CText(pkt_m1)]),
  ).unwrap()
  let ch_rec = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m1",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let recall_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.reader_cert_bytes,
      session_id: f.reader_session_id,
      connection_challenge: ch_rec,
      request_id: make_fixed_bytes(16, b'\x92'),
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target,
      args_sha256: sha256_bytes(recall_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.reader_kp.seed,
  )
  let m1_lease = f.svc
    .issue_signed_recall_lease(
      {
        connection_id: "conn-m1",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-seat-m1",
        envelope: recall_env,
        args_cbor: recall_args,
        approval_envelope: None,
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 0,
        token_cost: 0L,
        fault: WriteBoundaryFault::NoFault,
      },
      "deliv-m1-01",
      pkt_m1,
    )
    .unwrap()
  let m1_lease_b = hex_to_bytes(m1_lease.lease_id_hex).unwrap()

  // Reader seat M1 ALSO executes `context:recall`, `kg:query`, and `context:hydrate_read` via `execute_request`!
  let read_ops : Array[OperationSpec] = [
    { capability_bit: 0, command_verb: "context:recall" },
    { capability_bit: 3, command_verb: "kg:query" },
    { capability_bit: 1, command_verb: "context:hydrate_read" },
  ]
  for i = 0; i < read_ops.length(); i = i + 1 {
    let rop = read_ops[i]
    let rargs = make_canonical_args("read-op-" + i.to_string())
    let ch_r = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-m1",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let renv = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.reader_cert_bytes,
        session_id: f.reader_session_id,
        connection_challenge: ch_r,
        request_id: make_fixed_bytes(16, (0x93 + i).to_byte()),
        operation: rop,
        target,
        args_sha256: sha256_bytes(rargs),
        expires_utc_s: f.now_s + 30L,
        lease_id: Some(m1_lease_b),
        approval_sha256: None,
        share_sha256: None,
      },
      f.reader_kp.seed,
    )
    match
      f.svc.execute_request({
        connection_id: "conn-m1",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-seat-m1",
        envelope: renv,
        args_cbor: rargs,
        approval_envelope: None,
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 1,
        token_cost: 10L,
        fault: WriteBoundaryFault::NoFault,
      }) {
      Ok(Executed(_, _, gen)) => assert_eq(gen, 1L)
      _ => abort("read-only op must succeed with unchanged gen=1")
    }
  }
  // Workspace generation, effect_count, AND target_revision_hex MUST be 100% UNCHANGED!
  let ws_mid = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_mid.generation, 1L)
  assert_eq(ws_mid.effect_count, 0L)
  assert_eq(ws_mid.target_revision_hex, bytes_to_hex(f.init_rev))

  // Previously signed owner approval STILL SUCCEEDS (NOT voided by reader recall/reads)!
  let ch_rst = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-codex",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let rst_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_rst,
      request_id: make_fixed_bytes(16, b'\x99'),
      operation: op_reset,
      target,
      args_sha256: sha256_bytes(reset_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: Some(sha256_bytes(appr_body)),
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-codex",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: rst_env,
      args_cbor: reset_args,
      approval_envelope: Some(appr_env),
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(Executed(_, _, 2L)),
  )

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 18: RB-14 — Explicit Mutation-Killing Negative-Control Matrix
// ============================================================================

///|
test "RB-14: mutation-killing negative controls asserting exact error_code and zero state change for every MUST check" {
  let f = build_fixture("r1_rb14_must_kills")
  let codex_lease = f.svc
    .issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-r14-c"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let reader_lease = f.svc
    .issue_recall_lease(
      f.reader_cert_hex,
      f.peer,
      "launch-seat-m1",
      "pfm",
      sha256_hex("pkt-r14-r"),
      f.now_s,
      f.now_mono,
    )
    .unwrap()
  let reader_lease_b = hex_to_bytes(reader_lease.lease_id_hex).unwrap()
  let target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }

  // 1. ARGS_DIGEST_MISMATCH (valid signature over args_A, supplied args_B!)
  let args_a = make_canonical_args("args-A")
  let args_b = make_canonical_args("args-B")
  let ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_args_mismatch = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch1,
      request_id: make_fixed_bytes(16, b'\x01'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target,
      args_sha256: sha256_bytes(args_a),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-m",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_args_mismatch,
      args_cbor: args_b,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "ARGS_DIGEST_MISMATCH")
    }
    Ok(_) => abort("ARGS_DIGEST_MISMATCH must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 2. REQUEST_EXPIRED (valid signature with expires_utc_s < now_utc_s!)
  let ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_expired = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch2,
      request_id: make_fixed_bytes(16, b'\x02'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target,
      args_sha256: sha256_bytes(args_a),
      expires_utc_s: f.now_s - 1L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-m",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_expired,
      args_cbor: args_a,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REQUEST_EXPIRED")
    }
    Ok(_) => abort("REQUEST_EXPIRED must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 3. CAPABILITY_DENIED (reader leaf WITH valid lease attempting flush:write!)
  let ch3 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_cap = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.reader_cert_bytes,
      session_id: f.reader_session_id,
      connection_challenge: ch3,
      request_id: make_fixed_bytes(16, b'\x03'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target,
      args_sha256: sha256_bytes(args_a),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(reader_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.reader_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-m",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-seat-m1",
      envelope: env_cap,
      args_cbor: args_a,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CAPABILITY_DENIED")
    }
    Ok(_) => abort("CAPABILITY_DENIED must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 4. SCOPE_DENIED (codex leaf scoped to tenant:pfm/pfm targeting tenant:pfm/other-ws!)
  let ch4 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_scope = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch4,
      request_id: make_fixed_bytes(16, b'\x04'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("other-ws"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_a),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-m",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_scope,
      args_cbor: args_a,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "SCOPE_DENIED")
    }
    Ok(_) => abort("SCOPE_DENIED must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 5. Invalid owner-approval signature (`POP_SIGNATURE_INVALID`)!
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let ab = encode_approval_body({
    instance_id: f.instance_id,
    approval_id: make_fixed_bytes(16, b'\x05'),
    approval_cert_der_sha256: f.approval_cert_bytes,
    session_cert_der_sha256: f.codex_cert_bytes,
    operation: op_reset,
    target,
    args_sha256: sha256_bytes(args_a),
    reviewed_plan_sha256: f.init_plan,
    target_revision_sha256: f.init_rev,
    expires_utc_s: f.now_s + 120L,
  }).unwrap()
  // Sign approval with WRONG key (codex key instead of owner approval key!)
  let bad_appr_env = sign_canonical_envelope(
    DOMAIN_APPROVAL_V1,
    ab,
    f.codex_kp.seed,
  ).unwrap()
  let ch5 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_bad_appr = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch5,
      request_id: make_fixed_bytes(16, b'\x05'),
      operation: op_reset,
      target,
      args_sha256: sha256_bytes(args_a),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: Some(sha256_bytes(ab)),
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-m",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_bad_appr,
      args_cbor: args_a,
      approval_envelope: Some(bad_appr_env),
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "POP_SIGNATURE_INVALID")
    }
    Ok(_) => abort("forged approval signature must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 6. Invalid revocation-batch signature (`POP_SIGNATURE_INVALID`)!
  let genesis_prev = hex_to_bytes(REVOCATION_GENESIS_PREV_HEX).unwrap()
  let rev_body = encode_revocation_batch_body({
    instance_id: f.instance_id,
    issuer_cert_der_sha256: f.ca_cert_bytes,
    sequence: 1L,
    previous_sha256: genesis_prev,
    issued_utc_s: f.now_s,
    next_update_utc_s: f.now_s + 600L,
    entries: [
      { kind: REVOKE_KIND_SESSION, target_id: f.codex_session_id, reason: 1 },
    ],
  }).unwrap()
  // Signed by WRONG key (reader key instead of CA key!)
  let bad_rev_env = sign_canonical_envelope(
    DOMAIN_REVOCATION_V1,
    rev_body,
    f.reader_kp.seed,
  ).unwrap()
  match f.svc.import_revocation_batch(bad_rev_env, f.now_s) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "POP_SIGNATURE_INVALID")
    }
    Ok(_) => abort("forged revocation-batch signature must fail")
  }
  assert_false(f.svc.is_revoked_entry(REVOKE_KIND_SESSION, f.codex_session_hex))

  // 7. Invalid holder-transfer authorizer signature AND invalid incoming accept signature (`POP_SIGNATURE_INVALID`)!
  let muse_spki_b = hex_to_bytes(f.muse_spki_hex).unwrap()
  let inc_ch = make_fixed_bytes(32, b'\xcc')
  let tb = encode_holder_transfer_body({
    instance_id: f.instance_id,
    tenant: "pfm",
    workspace: "pfm",
    transfer_id: make_fixed_bytes(16, b'\x71'),
    expected_epoch: 0L,
    next_epoch: 1L,
    expected_k15_head_sha256: f.init_k15_head,
    outgoing_writer_cert_sha256: f.codex_cert_bytes,
    incoming_writer_cert_sha256: f.muse_cert_bytes,
    incoming_spki_sha256: muse_spki_b,
    authorizing_cert_sha256: f.codex_cert_bytes,
    expires_utc_s: f.now_s + 120L,
  }).unwrap()
  let acc_b = encode_holder_accept_body({
    instance_id: f.instance_id,
    transfer_body_sha256: sha256_bytes(tb),
    incoming_challenge: inc_ch,
  }).unwrap()
  let good_t = sign_canonical_envelope(
    DOMAIN_HOLDER_TRANSFER_V1,
    tb,
    f.codex_kp.seed,
  ).unwrap()
  let bad_t = sign_canonical_envelope(
    DOMAIN_HOLDER_TRANSFER_V1,
    tb,
    f.reader_kp.seed, // wrong authorizer key!
  ).unwrap()
  let good_a = sign_canonical_envelope(
    DOMAIN_HOLDER_ACCEPT_V1,
    acc_b,
    f.muse_kp.seed,
  ).unwrap()
  let bad_a = sign_canonical_envelope(
    DOMAIN_HOLDER_ACCEPT_V1,
    acc_b,
    f.reader_kp.seed, // wrong incoming key!
  ).unwrap()
  match f.svc.commit_holder_transfer(bad_t, good_a, inc_ch, "pfm-muse", f.now_s) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "POP_SIGNATURE_INVALID")
    }
    Ok(_) => abort("forged holder-transfer authorizer signature must fail")
  }
  match f.svc.commit_holder_transfer(good_t, bad_a, inc_ch, "pfm-muse", f.now_s) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "POP_SIGNATURE_INVALID")
    }
    Ok(_) => abort("forged holder-accept signature must fail")
  }
  let ws_still = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_still.holder_epoch, 0L)
  assert_eq(ws_still.k15_head_sha256_hex, bytes_to_hex(f.init_k15_head))
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}
