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

///|
/// Full X.509 v3 verified-chain fixture enrolled strictly via `enroll_verified_cert_chain`
/// (ZERO `enroll_cert`, ZERO `issue_recall_lease` — exercises the real production trust path).
struct VerifiedR3Fixture {
  db_path : String
  hw_path : String
  svc : DreamscapeService
  instance_id : Bytes
  boot_id : String
  policy_digest : String
  now_s : Int64
  now_mono : Int64
  peer : PeerCredentials
  vctx : @pki.VerifierTrustContext
  master_der : Bytes
  master_cert : EnrolledCert
  pfm_ca_kp : Ed25519Keypair
  pfm_ca_der : Bytes
  pfm_ca_parsed : @pki.ParsedDreamscapeCert
  pfm_ca_cert : EnrolledCert
  codex_kp : Ed25519Keypair
  codex_cert : EnrolledCert
  codex_cert_bytes : Bytes
  codex_session_id : Bytes
  reader_kp : Ed25519Keypair
  reader_cert : EnrolledCert
  reader_cert_bytes : Bytes
  reader_session_id : Bytes
  muse_kp : Ed25519Keypair
  muse_cert : EnrolledCert
  muse_cert_bytes : Bytes
  appr_cert_bytes : Bytes
  evil_ca_kp : Ed25519Keypair
  evil_ca_cert : EnrolledCert
  evil_appr_kp : Ed25519Keypair
  evil_appr_cert_bytes : Bytes
  evil_sess_kp : Ed25519Keypair
  evil_sess_cert : EnrolledCert
  init_rev : Bytes
  init_plan : Bytes
  init_k15_head : Bytes
}

///|
fn r3_all_pki_caps() -> UInt64 {
  @pki.PKI_CAP_CONTEXT_RECALL |
  @pki.PKI_CAP_CONTEXT_HYDRATE |
  @pki.PKI_CAP_CONTEXT_FENCE |
  @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
  @pki.PKI_CAP_KG_QUERY |
  @pki.PKI_CAP_KG_INGEST |
  @pki.PKI_CAP_CHECKPOINT_WRITE |
  @pki.PKI_CAP_CONTEXT_HANDOFF |
  @pki.PKI_CAP_FLUSH_WRITE |
  @pki.PKI_CAP_CERT_ISSUE |
  @pki.PKI_CAP_HOLDER_TRANSFER |
  @pki.PKI_CAP_CERT_REVOKE |
  @pki.PKI_CAP_TENANT_BOOTSTRAP |
  @pki.PKI_CAP_CONTEXT_PIN |
  @pki.PKI_CAP_KG_RESET |
  @pki.PKI_CAP_FLUSH_DELETE |
  @pki.PKI_CAP_PURGE_CACHES |
  @pki.PKI_CAP_MOUNT_REGISTER |
  @pki.PKI_CAP_PLAN_APPROVE |
  @pki.PKI_CAP_PROVIDER_RECOVER
}

///|
fn r3_writer_leaf_pki_caps() -> UInt64 {
  @pki.PKI_CAP_CONTEXT_RECALL |
  @pki.PKI_CAP_CONTEXT_HYDRATE |
  @pki.PKI_CAP_CONTEXT_FENCE |
  @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
  @pki.PKI_CAP_KG_QUERY |
  @pki.PKI_CAP_KG_INGEST |
  @pki.PKI_CAP_CHECKPOINT_WRITE |
  @pki.PKI_CAP_CONTEXT_HANDOFF |
  @pki.PKI_CAP_FLUSH_WRITE |
  @pki.PKI_CAP_HOLDER_TRANSFER |
  @pki.PKI_CAP_CONTEXT_PIN |
  @pki.PKI_CAP_KG_RESET |
  @pki.PKI_CAP_FLUSH_DELETE |
  @pki.PKI_CAP_PURGE_CACHES |
  @pki.PKI_CAP_MOUNT_REGISTER |
  @pki.PKI_CAP_PROVIDER_RECOVER
}

///|
fn build_verified_r3_fixture(tag : String) -> VerifiedR3Fixture {
  ensure_test_dir()
  let db_path = test_scratch_dir + "/" + tag + ".sqlite"
  let hw_path = test_scratch_dir + "/" + tag + ".hwm"
  cleanup_test_files(db_path, hw_path)

  let inst_id = make_fixed_bytes(16, b'\x61')
  let inst_hex = bytes_to_hex(inst_id)
  let boot_id = os_boot_id()
  let policy_digest = sha256_hex("policy-r3-" + tag)
  let now_s = 1_795_200_000L
  let now_mono = 800_000L
  let peer = os_current_peer()
  let q = r1_default_quotas()
  let all_caps = r3_all_pki_caps()
  let writer_caps = r3_writer_leaf_pki_caps()
  let reader_caps = @pki.PKI_CAP_CONTEXT_RECALL |
    @pki.PKI_CAP_CONTEXT_HYDRATE |
    @pki.PKI_CAP_KG_QUERY

  let master_kp = ed25519_keypair_from_seed(make_test_seed(401)).unwrap()
  let pfm_ca_kp = ed25519_keypair_from_seed(make_test_seed(402)).unwrap()
  let codex_kp = ed25519_keypair_from_seed(make_test_seed(403)).unwrap()
  let reader_kp = ed25519_keypair_from_seed(make_test_seed(404)).unwrap()
  let muse_kp = ed25519_keypair_from_seed(make_test_seed(405)).unwrap()
  let appr_kp = ed25519_keypair_from_seed(make_test_seed(406)).unwrap()
  let evil_ca_kp = ed25519_keypair_from_seed(make_test_seed(407)).unwrap()
  let evil_appr_kp = ed25519_keypair_from_seed(make_test_seed(408)).unwrap()
  let evil_sess_kp = ed25519_keypair_from_seed(make_test_seed(409)).unwrap()

  let master_id = make_fixed_bytes(16, b'\x71')
  let master_cn = @pki.format_subject_cn(
    @pki.PkiRole::Master,
    bytes_to_hex(master_id),
  )
  let master_spki = @pki.build_ed25519_spki_der(master_kp.public_key).unwrap()
  let master_ski = sha256_bytes(master_spki)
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
          mask: all_caps,
        },
      ],
    },
    [],
  )

  let pfm_host = @pki.format_uri_host(inst_hex, Some("pfm"))
  let (pfm_ca_der, pfm_ca_parsed) = r1_build_x509_cert(
    b'\x02',
    make_fixed_bytes(16, b'\x72'),
    master_parsed.subject_cn,
    master_parsed.ski,
    pfm_ca_kp.public_key,
    master_kp.seed,
    now_s - 3600L,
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
          mask: all_caps,
        },
      ],
    },
    [pfm_host],
  )

  let codex_session_id = make_fixed_bytes(16, b'\xa1')
  let (codex_der, _) = r1_build_x509_cert(
    b'\x03',
    codex_session_id,
    pfm_ca_parsed.subject_cn,
    pfm_ca_parsed.ski,
    codex_kp.public_key,
    pfm_ca_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(codex_session_id),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: writer_caps,
        },
      ],
    },
    [],
  )

  let reader_session_id = make_fixed_bytes(16, b'\xa2')
  let (reader_der, _) = r1_build_x509_cert(
    b'\x04',
    reader_session_id,
    pfm_ca_parsed.subject_cn,
    pfm_ca_parsed.ski,
    reader_kp.public_key,
    pfm_ca_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(reader_session_id),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: reader_caps,
        },
      ],
    },
    [],
  )

  let muse_session_id = make_fixed_bytes(16, b'\xa3')
  let (muse_der, _) = r1_build_x509_cert(
    b'\x05',
    muse_session_id,
    pfm_ca_parsed.subject_cn,
    pfm_ca_parsed.ski,
    muse_kp.public_key,
    pfm_ca_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(muse_session_id),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: writer_caps,
        },
      ],
    },
    [],
  )

  let (appr_der, _) = r1_build_x509_cert(
    b'\x06',
    make_fixed_bytes(16, b'\x76'),
    pfm_ca_parsed.subject_cn,
    pfm_ca_parsed.ski,
    appr_kp.public_key,
    pfm_ca_kp.seed,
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

  let evil_host = @pki.format_uri_host(inst_hex, Some("evil"))
  let (evil_ca_der, evil_ca_parsed) = r1_build_x509_cert(
    b'\x07',
    make_fixed_bytes(16, b'\x77'),
    master_parsed.subject_cn,
    master_parsed.ski,
    evil_ca_kp.public_key,
    master_kp.seed,
    now_s - 3600L,
    now_s + 86_400L * 30L,
    {
      role: @pki.PkiRole::Tenant,
      instance_id: inst_id,
      tenant: Some("evil"),
      namespace_str: Some("tenant:evil/*"),
      session_id: None,
      quotas: q,
      rules: [
        {
          tenant: Some("evil"),
          workspace: None,
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: all_caps,
        },
      ],
    },
    [evil_host],
  )

  let (evil_appr_der, _) = r1_build_x509_cert(
    b'\x08',
    make_fixed_bytes(16, b'\x78'),
    evil_ca_parsed.subject_cn,
    evil_ca_parsed.ski,
    evil_appr_kp.public_key,
    evil_ca_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Approval,
      instance_id: inst_id,
      tenant: Some("evil"),
      namespace_str: Some("tenant:evil/*"),
      session_id: None,
      quotas: q,
      rules: [
        {
          tenant: Some("evil"),
          workspace: None,
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_PLAN_APPROVE,
        },
      ],
    },
    [],
  )

  let evil_session_id = make_fixed_bytes(16, b'\xe1')
  let (evil_sess_der, _) = r1_build_x509_cert(
    b'\x09',
    evil_session_id,
    evil_ca_parsed.subject_cn,
    evil_ca_parsed.ski,
    evil_sess_kp.public_key,
    evil_ca_kp.seed,
    now_s - 60L,
    now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: inst_id,
      tenant: Some("evil"),
      namespace_str: Some("tenant:evil/evilws"),
      session_id: Some(evil_session_id),
      quotas: q,
      rules: [
        {
          tenant: Some("evil"),
          workspace: Some("evilws"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: writer_caps,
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
        instance_id: inst_id,
        trust_epoch: 1L,
        anchor_der: master_der,
        der_sha256_hex: master_parsed.der_sha256_hex,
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

  let master_cert = svc
    .enroll_verified_cert_chain([master_der], vctx, peer, "launch-master", now_s)
    .unwrap()
  let pfm_ca_cert = svc
    .enroll_verified_cert_chain(
      [pfm_ca_der, master_der],
      vctx,
      peer,
      "launch-pfm-ca",
      now_s,
    )
    .unwrap()
  let codex_cert = svc
    .enroll_verified_cert_chain(
      [codex_der, pfm_ca_der, master_der],
      vctx,
      peer,
      "launch-codex-0",
      now_s,
    )
    .unwrap()
  let reader_cert = svc
    .enroll_verified_cert_chain(
      [reader_der, pfm_ca_der, master_der],
      vctx,
      peer,
      "launch-seat-m1",
      now_s,
    )
    .unwrap()
  let muse_cert = svc
    .enroll_verified_cert_chain(
      [muse_der, pfm_ca_der, master_der],
      vctx,
      peer,
      "launch-muse-1",
      now_s,
    )
    .unwrap()
  let appr_cert = svc
    .enroll_verified_cert_chain(
      [appr_der, pfm_ca_der, master_der],
      vctx,
      peer,
      "launch-pfm-appr",
      now_s,
    )
    .unwrap()
  let evil_ca_cert = svc
    .enroll_verified_cert_chain(
      [evil_ca_der, master_der],
      vctx,
      peer,
      "launch-evil-ca",
      now_s,
    )
    .unwrap()
  let evil_appr_cert = svc
    .enroll_verified_cert_chain(
      [evil_appr_der, evil_ca_der, master_der],
      vctx,
      peer,
      "launch-evil-appr",
      now_s,
    )
    .unwrap()
  let evil_sess_cert = svc
    .enroll_verified_cert_chain(
      [evil_sess_der, evil_ca_der, master_der],
      vctx,
      peer,
      "launch-evil-sess",
      now_s,
    )
    .unwrap()

  let init_rev = sha256_bytes(str_to_utf8("r3-init-rev-" + tag))
  let init_plan = sha256_bytes(str_to_utf8("r3-init-plan-" + tag))
  let init_k15_head = sha256_bytes(str_to_utf8("r3-init-k15-" + tag))

  let _ = svc
    .register_workspace({
      tenant_id: "pfm",
      workspace_id: "pfm",
      active_holder_id: "pfm-codex",
      holder_epoch: 0L,
      k15_head_sha256_hex: bytes_to_hex(init_k15_head),
      active_writer_cert_hex: codex_cert.cert_sha256_hex,
      active_writer_spki_hex: codex_cert.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: bytes_to_hex(init_rev),
      live_plan_hex: bytes_to_hex(init_plan),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    .unwrap()
  let _ = svc
    .register_workspace({
      tenant_id: "evil",
      workspace_id: "evilws",
      active_holder_id: "evil-holder",
      holder_epoch: 0L,
      k15_head_sha256_hex: sha256_hex("evil-head-" + tag),
      active_writer_cert_hex: evil_sess_cert.cert_sha256_hex,
      active_writer_spki_hex: evil_sess_cert.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: sha256_hex("evil-rev-" + tag),
      live_plan_hex: sha256_hex("evil-plan-" + tag),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    .unwrap()

  {
    db_path,
    hw_path,
    svc,
    instance_id: inst_id,
    boot_id,
    policy_digest,
    now_s,
    now_mono,
    peer,
    vctx,
    master_der,
    master_cert,
    pfm_ca_kp,
    pfm_ca_der,
    pfm_ca_parsed,
    pfm_ca_cert,
    codex_kp,
    codex_cert,
    codex_cert_bytes: hex_to_bytes(codex_cert.cert_sha256_hex).unwrap(),
    codex_session_id,
    reader_kp,
    reader_cert,
    reader_cert_bytes: hex_to_bytes(reader_cert.cert_sha256_hex).unwrap(),
    reader_session_id,
    muse_kp,
    muse_cert,
    muse_cert_bytes: hex_to_bytes(muse_cert.cert_sha256_hex).unwrap(),
    appr_cert_bytes: hex_to_bytes(appr_cert.cert_sha256_hex).unwrap(),
    evil_ca_kp,
    evil_ca_cert,
    evil_appr_kp,
    evil_appr_cert_bytes: hex_to_bytes(evil_appr_cert.cert_sha256_hex).unwrap(),
    evil_sess_kp,
    evil_sess_cert,
    init_rev,
    init_plan,
    init_k15_head,
  }
}

///|
fn r3_issue_signed_lease(
  svc : DreamscapeService,
  instance_id : Bytes,
  peer : PeerCredentials,
  cert : EnrolledCert,
  seed : Bytes,
  tenant : String,
  workspace : String,
  conn_id : String,
  delivery_id : String,
  pkt_digest : String,
  req_tag : Byte,
  now_s : Int64,
  now_mono : Int64,
) -> Result[FreshnessLeaseRecord, ServiceDenial] {
  let ch = issue_conn_challenge(
    svc,
    peer,
    conn_id,
    WIRE_PROFILE_NATIVE_V2,
    now_s,
    now_mono,
  )
  let args_cbor = cbor_encode(
    CArray([CText(delivery_id), CText(pkt_digest)]),
  ).unwrap()
  let env = sign_req(
    {
      instance_id,
      cert_der_sha256: hex_to_bytes(cert.cert_sha256_hex).unwrap(),
      session_id: hex_to_bytes(cert.session_id_hex).unwrap(),
      connection_challenge: ch,
      request_id: make_fixed_bytes(16, req_tag),
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: {
        tenant,
        workspace: Some(workspace),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_cbor),
      expires_utc_s: now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    seed,
  )
  svc.issue_signed_recall_lease(
    {
      connection_id: conn_id,
      peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: cert.launch_id,
      envelope: env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    },
    delivery_id,
    pkt_digest,
  )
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
  // Enrolled strictly via verified X.509 chains (`enroll_verified_cert_chain`) + signed recall leases!
  let f = build_verified_r3_fixture("r1_rb11_tenant_confinement")
  let evil_ca_bytes = hex_to_bytes(f.evil_ca_cert.cert_sha256_hex).unwrap()

  // RB-11 Check 1: `evil` approval leaf trying to approve `kg:reset` on `pfm/pfm` -> DENIED (`APPROVER_SCOPE_DENIED`)!
  let codex_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r11-l1",
    "deliv-r11-1",
    sha256_hex("pkt-r11"),
    b'\xe0',
    f.now_s,
    f.now_mono,
  ).unwrap()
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
    approval_cert_der_sha256: f.evil_appr_cert_bytes,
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
    f.evil_appr_kp.seed,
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

  // RB-11 Check 2: `evil` Tenant CA trying to revoke `pfm` session (batch AND local)
  // AND an unknown/unregistered session (`rb11_unresolved_target`) -> ALL DENIED!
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
    f.evil_ca_kp.seed,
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
      f.evil_ca_cert.cert_sha256_hex,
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
  // Kills `rb11_unresolved_target`: Tenant CA revoking an unregistered session MUST be denied!
  match
    f.svc.commit_local_revocation(
      f.evil_ca_cert.cert_sha256_hex,
      REVOKE_KIND_SESSION,
      make_fixed_bytes(16, b'\xfe'),
      1,
      None,
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REVOCATION_CROSS_TENANT_DENIED")
    }
    Ok(_) => abort("non-Master CA revoking unknown session MUST fail closed")
  }
  assert_false(
    f.svc.is_revoked_entry(
      REVOKE_KIND_SESSION,
      f.codex_cert.session_id_hex,
    ),
  )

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
    f.evil_ca_kp.seed,
  ).unwrap()
  assert_true(f.svc.import_revocation_batch(evil_own_batch, f.now_s) is Ok(_))
  // At now + 10s, evil leaf fails closed (`REVOCATION_VIEW_STALE`) via signed recall!
  match
    r3_issue_signed_lease(
      f.svc,
      f.instance_id,
      f.peer,
      f.evil_sess_cert,
      f.evil_sess_kp.seed,
      "evil",
      "evilws",
      "conn-r11-evil-stale",
      "deliv-evil-stale",
      sha256_hex("pkt-evil-stale"),
      b'\xe4',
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
    r3_issue_signed_lease(
      f.svc,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r11-pfm-ok",
      "deliv-pfm-ok",
      sha256_hex("pkt-pfm-healthy"),
      b'\xe5',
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
  // Enrolled strictly via verified X.509 chains (`enroll_verified_cert_chain`) + signed recall leases!
  let f = build_verified_r3_fixture("r1_rb14_must_kills")
  let codex_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r14-lc",
    "deliv-r14-c",
    sha256_hex("pkt-r14-c"),
    b'\xc1',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let reader_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.reader_cert,
    f.reader_kp.seed,
    "pfm",
    "pfm",
    "conn-r14-lr",
    "deliv-r14-r",
    sha256_hex("pkt-r14-r"),
    b'\xc2',
    f.now_s,
    f.now_mono,
  ).unwrap()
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

  // 3. CAPABILITY_DENIED on verified PKI chain (reader leaf WITH valid lease attempting flush:write!)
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

  // 4a. SCOPE_DENIED on verified PKI chain — wrong workspace namespace (kills `scope_pki_ns`!)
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
    Ok(_) => abort("SCOPE_DENIED (workspace namespace) must fail")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 1L, 0L)

  // 4b. SCOPE_DENIED on verified PKI chain — wrong tenant (kills `scope_pki_tenant`!)
  let ch4b = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_scope_tenant = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch4b,
      request_id: make_fixed_bytes(16, b'\x4b'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "evil",
        workspace: Some("evilws"),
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
      envelope: env_scope_tenant,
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
    Ok(_) => abort("SCOPE_DENIED (tenant) must fail")
  }
  r1_assert_ws_unchanged(f.svc, "evil", "evilws", 1L, 0L)

  // 5. Invalid owner-approval signature (`POP_SIGNATURE_INVALID`)!
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let ab = encode_approval_body({
    instance_id: f.instance_id,
    approval_id: make_fixed_bytes(16, b'\x05'),
    approval_cert_der_sha256: f.appr_cert_bytes,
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
  let pfm_ca_bytes = hex_to_bytes(f.pfm_ca_cert.cert_sha256_hex).unwrap()
  let rev_body = encode_revocation_batch_body({
    instance_id: f.instance_id,
    issuer_cert_der_sha256: pfm_ca_bytes,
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
  assert_false(
    f.svc.is_revoked_entry(
      REVOKE_KIND_SESSION,
      f.codex_cert.session_id_hex,
    ),
  )

  // 7. Invalid holder-transfer authorizer signature AND invalid incoming accept signature (`POP_SIGNATURE_INVALID`)!
  let muse_spki_b = hex_to_bytes(f.muse_cert.spki_sha256_hex).unwrap()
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

// ============================================================================
// Test 19: R3 RB-01 — Trust Anchor / Policy / Monotonic Epoch Pinning (Probe P4),
// rb01 Survivors & Multi-Client Daemon launch_id Derivation
// ============================================================================

///|
test "R3 RB-01: trust anchor/policy/epoch pinning (Probe P4), rb01 survivors & daemon launch_id derivation" {
  let f = build_verified_r3_fixture("r3_rb01_trust_pin")
  let q = r1_default_quotas()
  let all_caps = r3_all_pki_caps()

  // 1. Probe P4: unrelated second self-signed Master with different anchor, different policy, trust_epoch=7 -> DENIED!
  let rogue_kp = ed25519_keypair_from_seed(make_test_seed(501)).unwrap()
  let rogue_id = make_fixed_bytes(16, b'\x91')
  let rogue_cn = @pki.format_subject_cn(
    @pki.PkiRole::Master,
    bytes_to_hex(rogue_id),
  )
  let rogue_spki = @pki.build_ed25519_spki_der(rogue_kp.public_key).unwrap()
  let rogue_ski = sha256_bytes(rogue_spki)
  let (rogue_master_der, rogue_master_parsed) = r1_build_x509_cert(
    b'\x11',
    rogue_id,
    rogue_cn,
    rogue_ski,
    rogue_kp.public_key,
    rogue_kp.seed,
    f.now_s - 3600L,
    f.now_s + 86_400L * 365L,
    {
      role: @pki.PkiRole::Master,
      instance_id: f.instance_id,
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
          mask: all_caps,
        },
      ],
    },
    [],
  )
  let rogue_vctx : @pki.VerifierTrustContext = {
    instance_id: f.instance_id,
    policy_digest_hex: sha256_hex("rogue-policy-p4"),
    trust_epoch: 7L,
    pinned_anchors: [
      {
        instance_id: f.instance_id,
        trust_epoch: 7L,
        anchor_der: rogue_master_der,
        der_sha256_hex: rogue_master_parsed.der_sha256_hex,
        activate_utc_s: f.now_s - 3600L,
        retire_utc_s: None,
      },
    ],
    clock_high_water_s: f.now_s - 60L,
  }
  match
    f.svc.enroll_verified_cert_chain(
      [rogue_master_der],
      rogue_vctx,
      f.peer,
      "launch-rogue-master",
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "TRUST_ANCHOR_MISMATCH")
    }
    Ok(_) => abort("Probe P4: unrelated second Master MUST be denied")
  }
  assert_true(f.svc.lookup_cert(rogue_master_parsed.der_sha256_hex) is None)

  // 2. Tampered `policy_digest_hex` on same pinned Master -> DENIED (`TRUST_POLICY_MISMATCH`)!
  let extra_kp = ed25519_keypair_from_seed(make_test_seed(502)).unwrap()
  let (extra_leaf_der, _) = r1_build_x509_cert(
    b'\x12',
    make_fixed_bytes(16, b'\x92'),
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    extra_kp.public_key,
    f.pfm_ca_kp.seed,
    f.now_s - 60L,
    f.now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(make_fixed_bytes(16, b'\x92')),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_CONTEXT_RECALL,
        },
      ],
    },
    [],
  )
  let bad_pol_vctx : @pki.VerifierTrustContext = {
    instance_id: f.vctx.instance_id,
    policy_digest_hex: sha256_hex("tampered-policy"),
    trust_epoch: f.vctx.trust_epoch,
    pinned_anchors: f.vctx.pinned_anchors,
    clock_high_water_s: f.vctx.clock_high_water_s,
  }
  match
    f.svc.enroll_verified_cert_chain(
      [extra_leaf_der, f.pfm_ca_der, f.master_der],
      bad_pol_vctx,
      f.peer,
      "launch-extra-bad-pol",
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "TRUST_POLICY_MISMATCH")
    }
    Ok(_) => abort("tampered policy_digest_hex MUST be denied")
  }

  // 3. Monotonic `trust_epoch`: advance to 2 on valid leaf, then rollback to 1 -> DENIED (`TRUST_EPOCH_ROLLBACK`)!
  let vctx_ep2 : @pki.VerifierTrustContext = {
    instance_id: f.vctx.instance_id,
    policy_digest_hex: f.vctx.policy_digest_hex,
    trust_epoch: 2L,
    pinned_anchors: f.vctx.pinned_anchors,
    clock_high_water_s: f.vctx.clock_high_water_s,
  }
  assert_true(
    f.svc.enroll_verified_cert_chain(
      [extra_leaf_der, f.pfm_ca_der, f.master_der],
      vctx_ep2,
      f.peer,
      "launch-cli-seat-7",
      f.now_s,
    )
    is Ok(_),
  )
  let extra2_kp = ed25519_keypair_from_seed(make_test_seed(503)).unwrap()
  let (extra2_der, _) = r1_build_x509_cert(
    b'\x13',
    make_fixed_bytes(16, b'\x93'),
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    extra2_kp.public_key,
    f.pfm_ca_kp.seed,
    f.now_s - 60L,
    f.now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(make_fixed_bytes(16, b'\x93')),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_CONTEXT_RECALL,
        },
      ],
    },
    [],
  )
  match
    f.svc.enroll_verified_cert_chain(
      [extra2_der, f.pfm_ca_der, f.master_der],
      f.vctx, // trust_epoch=1 < pinned 2!
      f.peer,
      "launch-extra-rollback",
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "TRUST_EPOCH_ROLLBACK")
    }
    Ok(_) => abort("regressed trust_epoch MUST be denied")
  }

  // 4. Kills `rb01_inst_ctx`: verifier_ctx.instance_id != svc.instance_id -> `INSTANCE_MISMATCH`!
  let wrong_inst = make_fixed_bytes(16, b'\xff')
  let bad_inst_vctx : @pki.VerifierTrustContext = {
    instance_id: wrong_inst,
    policy_digest_hex: f.vctx.policy_digest_hex,
    trust_epoch: 2L,
    pinned_anchors: f.vctx.pinned_anchors,
    clock_high_water_s: f.vctx.clock_high_water_s,
  }
  match
    f.svc.enroll_verified_cert_chain(
      [extra2_der, f.pfm_ca_der, f.master_der],
      bad_inst_vctx,
      f.peer,
      "launch-wrong-ctx-inst",
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "INSTANCE_MISMATCH")
    }
    Ok(_) => abort("rb01_inst_ctx: mismatched verifier_ctx.instance_id must fail")
  }

  // 5. Kills `rb01_inst_leaf`: verifier_ctx.instance_id == svc.instance_id while cert.capabilities.instance_id != svc.instance_id!
  let wrong_leaf_kp = ed25519_keypair_from_seed(make_test_seed(504)).unwrap()
  let wrong_leaf_id = make_fixed_bytes(16, b'\x94')
  let wrong_leaf_cn = @pki.format_subject_cn(
    @pki.PkiRole::Master,
    bytes_to_hex(wrong_leaf_id),
  )
  let wrong_leaf_spki = @pki.build_ed25519_spki_der(wrong_leaf_kp.public_key).unwrap()
  let wrong_leaf_ski = sha256_bytes(wrong_leaf_spki)
  let (wrong_inst_master_der, wrong_inst_master_parsed) = r1_build_x509_cert(
    b'\x14',
    wrong_leaf_id,
    wrong_leaf_cn,
    wrong_leaf_ski,
    wrong_leaf_kp.public_key,
    wrong_leaf_kp.seed,
    f.now_s - 3600L,
    f.now_s + 86_400L * 365L,
    {
      role: @pki.PkiRole::Master,
      instance_id: wrong_inst, // DIFFERENT from svc.instance_id!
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
          mask: all_caps,
        },
      ],
    },
    [],
  )
  let matching_ctx_wrong_cert_vctx : @pki.VerifierTrustContext = {
    instance_id: f.instance_id, // MATCHES svc.instance_id so line 1307 passes!
    policy_digest_hex: f.policy_digest,
    trust_epoch: 2L,
    pinned_anchors: [
      {
        instance_id: wrong_inst,
        trust_epoch: 2L,
        anchor_der: wrong_inst_master_der,
        der_sha256_hex: wrong_inst_master_parsed.der_sha256_hex,
        activate_utc_s: f.now_s - 3600L,
        retire_utc_s: None,
      },
    ],
    clock_high_water_s: f.now_s - 60L,
  }
  match
    f.svc.enroll_verified_cert_chain(
      [wrong_inst_master_der],
      matching_ctx_wrong_cert_vctx,
      f.peer,
      "launch-wrong-leaf-inst",
      f.now_s,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "INSTANCE_MISMATCH")
    }
    Ok(_) => abort("rb01_inst_leaf: cert with wrong instance_id must fail")
  }

  // 6. Kills `rb01_nonroot_single`: single non-root cert rejected end-to-end AND directly!
  match
    f.svc.enroll_verified_cert_chain(
      [f.pfm_ca_der],
      vctx_ep2,
      f.peer,
      "launch-nonroot-single",
      f.now_s,
    ) {
    Err(d) => assert_eq(d.exit_code(), 3)
    Ok(_) => abort("single non-root cert must be denied")
  }
  match validate_single_cert_root_role(1, @pki.PkiRole::Tenant) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "NON_ROOT_MISSING_ISSUER")
    }
    Ok(_) => abort("rb01_nonroot_single: Tenant single cert must fail")
  }
  assert_true(validate_single_cert_root_role(1, @pki.PkiRole::Master) is Ok(_))

  // 7. Daemon `accept_and_dispatch_once` with `launch_id = ""` dispatches real CLI-enrolled cert!
  let sock_path = test_scratch_dir + "/r3_daemon_launch.sock"
  fs_unlink(sock_path)
  let lfd = unix_listen(sock_path).unwrap()
  let cfd = unix_connect(sock_path).unwrap()
  let hello_payload = encode_wire_hello({
    client_versions: [@contracts.DREAMSCAPE_WIRE_V1, @contracts.DREAMSCAPE_WIRE_V2],
    max_frame_bytes: 65_536,
    profile_id: WIRE_PROFILE_NATIVE_V2,
  }).unwrap()
  assert_true(socket_send_frame(cfd, hello_payload, 65_536) is Ok(_))
  // Negotiate on accepted fd using `serve_single_unix_connection` via `accept_and_dispatch_once`
  // We split accept + negotiate + send signed command + dispatch_unix_command so single thread doesn't deadlock:
  let sfd = unix_accept(lfd, 2000).unwrap()
  let dconn = f.svc
    .negotiate_unix_connection(sfd, 2000, f.now_s, f.now_mono)
    .unwrap()
  let hok_payload = socket_recv_frame(cfd, 65_536, 2000).unwrap()
  let hok = match
    decode_wire_message(
      hok_payload,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65_536,
    ).unwrap() {
    WireMessage::HelloOk(h) => h
    _ => abort("expected HelloOk")
  }
  let extra_cert = f.svc
    .lookup_cert(sha256_bytes_hex(extra_leaf_der))
    .unwrap()
  assert_eq(extra_cert.launch_id, "launch-cli-seat-7")
  let req_id_d = make_fixed_bytes(16, b'\xd7')
  let args_d = make_canonical_args("daemon-recall-ok")
  let env_d = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: hex_to_bytes(extra_cert.cert_sha256_hex).unwrap(),
      session_id: make_fixed_bytes(16, b'\x92'),
      connection_challenge: hok.challenge,
      request_id: req_id_d,
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_d),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    extra_kp.seed,
  )
  let cmd_payload = encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
    request_id: req_id_d,
    envelope_cbor: encode_signed_envelope(env_d).unwrap(),
    args_cbor: args_d,
    trace_id: Some("trace-r3-cli"),
  }).unwrap()
  assert_true(socket_send_frame(cfd, cmd_payload, 65_536) is Ok(_))
  // Empty `launch_id = ""` derives & validates `"launch-cli-seat-7"` strictly from enrolled cert + PoP + SO_PEERCRED!
  assert_true(
    f.svc.dispatch_unix_command(sfd, dconn, 2000, "", f.now_s, f.now_mono) is Ok(_),
  )
  let reply_payload = socket_recv_frame(cfd, 65_536, 2000).unwrap()
  match
    decode_wire_message(
      reply_payload,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65_536,
    ).unwrap() {
    WireMessage::ResultMsg(res) => {
      assert_eq(res.outcome_code, 0)
      assert_true(res.receipt_digest_hex is Some(_))
    }
    WireMessage::ErrorMsg(e) =>
      abort("daemon multi-client launch_id=\"\" failed: " + e.error_code)
    _ => abort("expected Result frame")
  }
  unix_close(sfd)
  unix_close(cfd)

  // Verify explicit wrong launch_id ("daemon-serve-0") is STILL rejected (`LAUNCH_MISMATCH`)!
  let cfd2 = unix_connect(sock_path).unwrap()
  assert_true(socket_send_frame(cfd2, hello_payload, 65_536) is Ok(_))
  let sfd2 = unix_accept(lfd, 2000).unwrap()
  let dconn2 = f.svc
    .negotiate_unix_connection(sfd2, 2000, f.now_s + 1L, f.now_mono + 1000L)
    .unwrap()
  let hok2_payload = socket_recv_frame(cfd2, 65_536, 2000).unwrap()
  let hok2 = match
    decode_wire_message(
      hok2_payload,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65_536,
    ).unwrap() {
    WireMessage::HelloOk(h) => h
    _ => abort("expected HelloOk 2")
  }
  let req_id_d2 = make_fixed_bytes(16, b'\xd8')
  let env_d2 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: hex_to_bytes(extra_cert.cert_sha256_hex).unwrap(),
      session_id: make_fixed_bytes(16, b'\x92'),
      connection_challenge: hok2.challenge,
      request_id: req_id_d2,
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_d),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    extra_kp.seed,
  )
  let cmd2_payload = encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
    request_id: req_id_d2,
    envelope_cbor: encode_signed_envelope(env_d2).unwrap(),
    args_cbor: args_d,
    trace_id: None,
  }).unwrap()
  assert_true(socket_send_frame(cfd2, cmd2_payload, 65_536) is Ok(_))
  assert_true(
    f.svc.dispatch_unix_command(
      sfd2,
      dconn2,
      2000,
      "daemon-serve-0",
      f.now_s + 1L,
      f.now_mono + 1000L,
    )
    is Ok(_),
  )
  let err2_payload = socket_recv_frame(cfd2, 65_536, 2000).unwrap()
  match
    decode_wire_message(
      err2_payload,
      Some(@contracts.DREAMSCAPE_WIRE_V2),
      65_536,
    ).unwrap() {
    WireMessage::ErrorMsg(e) => {
      assert_eq(e.exit_code, 3)
      assert_eq(e.error_code, "LAUNCH_MISMATCH")
    }
    _ => abort("expected LAUNCH_MISMATCH error frame")
  }
  unix_close(sfd2)
  unix_close(cfd2)
  unix_close(lfd)
  fs_unlink(sock_path)

  // 8. Kills `rb01_issuer_revoked`: revoke pfm Tenant CA, then enrolling a new leaf under it -> DENIED (`ISSUER_CA_REVOKED`)!
  assert_true(
    f.svc.commit_local_revocation(
      f.master_cert.cert_sha256_hex,
      REVOKE_KIND_TENANT_CA_VERSION,
      hex_to_bytes(f.pfm_ca_cert.cert_sha256_hex).unwrap(),
      1,
      None,
      f.now_s + 2L,
    )
    is Ok(_),
  )
  match
    f.svc.enroll_verified_cert_chain(
      [extra2_der, f.pfm_ca_der, f.master_der],
      vctx_ep2,
      f.peer,
      "launch-under-revoked-ca",
      f.now_s + 2L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "ISSUER_CA_REVOKED")
    }
    Ok(_) => abort("rb01_issuer_revoked: leaf under revoked CA must fail")
  }

  // 9. Restart service from SQLite WAL and verify Probe P4 trust-anchor pin survives restart!
  f.svc.close()
  let svc_re = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    f.now_s + 5L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  match
    svc_re.enroll_verified_cert_chain(
      [rogue_master_der],
      rogue_vctx,
      f.peer,
      "launch-rogue-after-restart",
      f.now_s + 5L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "TRUST_ANCHOR_MISMATCH")
    }
    Ok(_) => abort("Probe P4 MUST remain denied across service restart")
  }
  svc_re.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 20: R3 RB-05 — Authenticated Reservation Survivors
// (`rb05_create_resid`, `rb05_create_holder`, `rb05_verb`, `rb05_scope`)
// ============================================================================

///|
test "R3 RB-05: authenticated reservation survivors (rb05_create_resid, rb05_create_holder, rb05_verb, rb05_scope)" {
  let f = build_verified_r3_fixture("r3_rb05_survivors")
  let q = r1_default_quotas()
  let writer_caps = r3_writer_leaf_pki_caps()

  // Register a second workspace `pfm/ws-b` with its own verified holder leaf (`wsb_leaf`)!
  let wsb_kp = ed25519_keypair_from_seed(make_test_seed(520)).unwrap()
  let wsb_sid = make_fixed_bytes(16, b'\xb2')
  let (wsb_der, _) = r1_build_x509_cert(
    b'\x21',
    wsb_sid,
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    wsb_kp.public_key,
    f.pfm_ca_kp.seed,
    f.now_s - 60L,
    f.now_s + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/ws-b"),
      session_id: Some(wsb_sid),
      quotas: q,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("ws-b"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: writer_caps,
        },
      ],
    },
    [],
  )
  let wsb_cert = f.svc
    .enroll_verified_cert_chain(
      [wsb_der, f.pfm_ca_der, f.master_der],
      f.vctx,
      f.peer,
      "launch-wsb-holder",
      f.now_s,
    )
    .unwrap()
  assert_true(
    f.svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-b",
      active_holder_id: "wsb-holder",
      holder_epoch: 0L,
      k15_head_sha256_hex: sha256_hex("wsb-head"),
      active_writer_cert_hex: wsb_cert.cert_sha256_hex,
      active_writer_spki_hex: wsb_cert.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: sha256_hex("wsb-rev"),
      live_plan_hex: sha256_hex("wsb-plan"),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )

  let codex_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r5-lc",
    "deliv-r5-c",
    sha256_hex("pkt-r5-c"),
    b'\x51',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let codex_lease_b = hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let wsb_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    wsb_cert,
    wsb_kp.seed,
    "pfm",
    "ws-b",
    "conn-r5-lb",
    "deliv-r5-b",
    sha256_hex("pkt-r5-b"),
    b'\x52',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let wsb_lease_b = hex_to_bytes(wsb_lease.lease_id_hex).unwrap()

  // 1. Kills `rb05_create_resid`: request signed for "res-A" passed with reservation_id="res-other" -> DENIED!
  let res_a_args = cbor_encode(CArray([CText("res-A")])).unwrap()
  let ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r5",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_mismatch_create = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch1,
      request_id: make_fixed_bytes(16, b'\x53'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(res_a_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.create_signed_provider_reservation("res-other", 10L, {
      connection_id: "conn-r5",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_mismatch_create,
      args_cbor: res_a_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_ID_MISMATCH")
    }
    Ok(_) => abort("rb05_create_resid: mismatched reservation_id must fail")
  }
  assert_true(f.svc.load_provider_reservation("res-other") is None)

  // 2. Kills `rb05_create_holder`: non-holder reader seat submits admitted `context:recall`
  // binding "res-unauth" to `create_signed_provider_reservation` -> DENIED (`WRITER_FENCED_OR_NOT_HOLDER`)!
  let res_unauth_args = cbor_encode(CArray([CText("res-unauth")])).unwrap()
  let ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r5",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_reader_create = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.reader_cert_bytes,
      session_id: f.reader_session_id,
      connection_challenge: ch2,
      request_id: make_fixed_bytes(16, b'\x54'),
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(res_unauth_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.reader_kp.seed,
  )
  match
    f.svc.create_signed_provider_reservation("res-unauth", 10L, {
      connection_id: "conn-r5",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-seat-m1",
      envelope: env_reader_create,
      args_cbor: res_unauth_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "WRITER_FENCED_OR_NOT_HOLDER")
    }
    Ok(_) => abort("rb05_create_holder: non-holder MUST NOT create reservation")
  }
  assert_true(f.svc.load_provider_reservation("res-unauth") is None)

  // Create valid "res-A" on `pfm/pfm` via active holder `codex`!
  let ch3 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r5",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_ok_create = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch3,
      request_id: make_fixed_bytes(16, b'\x55'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(res_a_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  let res_a = f.svc
    .create_signed_provider_reservation("res-A", 25L, {
      connection_id: "conn-r5",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_ok_create,
      args_cbor: res_a_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    })
    .unwrap()
  assert_eq(res_a.status, ProviderReservationStatus::Reserved)

  // 3. Kills `rb05_verb`: `recover_provider_reservation` called with `flush:write` instead of `sign:recover` -> DENIED!
  let rec_args = cbor_encode(
    CArray([CText("res-A"), CText(res_a.intent_digest_hex)]),
  ).unwrap()
  let ch4 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r5",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_wrong_verb = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch4,
      request_id: make_fixed_bytes(16, b'\x56'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(rec_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.recover_provider_reservation("res-A", {
      connection_id: "conn-r5",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_wrong_verb,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RECOVERY_POLICY_MISMATCH")
    }
    Ok(_) => abort("rb05_verb: non-sign:recover verb must fail")
  }

  // 4. Kills `rb05_scope`: active holder of `pfm/ws-b` signs valid `sign:recover` on `pfm/ws-b`
  // naming "res-A" (which belongs to `pfm/pfm`!) -> DENIED (`RESERVATION_SCOPE_MISMATCH`)!
  let ch5 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r5-b",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_cross_ws_rec = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: hex_to_bytes(wsb_cert.cert_sha256_hex).unwrap(),
      session_id: wsb_sid,
      connection_challenge: ch5,
      request_id: make_fixed_bytes(16, b'\x57'),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-b"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(rec_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(wsb_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    wsb_kp.seed,
  )
  match
    f.svc.recover_provider_reservation("res-A", {
      connection_id: "conn-r5-b",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-wsb-holder",
      envelope: env_cross_ws_rec,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_SCOPE_MISMATCH")
    }
    Ok(_) => abort("rb05_scope: cross-workspace reservation recovery must fail")
  }
  assert_eq(
    f.svc.load_provider_reservation("res-A").unwrap().status,
    ProviderReservationStatus::Reserved,
  )

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 21: R3 RB-13 — Signed Recall Verb/Args Enforcement & Non-Mutating Verb Routing
// (`rb13_recall_verb`, `rb13_recall_args`, `rb13_route_nonmut`)
// ============================================================================

///|
test "R3 RB-13: signed recall verb/args enforcement & non-mutating verb generation invariance" {
  let f = build_verified_r3_fixture("r3_rb13_survivors")
  let pfm_target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let valid_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r13-ok",
    "deliv-r13-ok",
    sha256_hex("pkt-r13-ok"),
    b'\x60',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let valid_lease_b = hex_to_bytes(valid_lease.lease_id_hex).unwrap()

  // 1. Kills `rb13_recall_verb`: calling `issue_signed_recall_lease` with an admitted `kg:query`
  // request (NOT `context:recall`) -> DENIED (`RECALL_VERB_REQUIRED`)!
  let pkt_q = sha256_hex("pkt-r13-badverb")
  let q_args = cbor_encode(CArray([CText("deliv-badverb"), CText(pkt_q)])).unwrap()
  let ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r13",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_kg_query = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch1,
      request_id: make_fixed_bytes(16, b'\x61'),
      operation: { capability_bit: 3, command_verb: "kg:query" },
      target: pfm_target,
      args_sha256: sha256_bytes(q_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(valid_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.issue_signed_recall_lease(
      {
        connection_id: "conn-r13",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-codex-0",
        envelope: env_kg_query,
        args_cbor: q_args,
        approval_envelope: None,
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 0,
        token_cost: 0L,
        fault: WriteBoundaryFault::NoFault,
      },
      "deliv-badverb",
      pkt_q,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RECALL_VERB_REQUIRED")
    }
    Ok(_) => abort("rb13_recall_verb: non-context:recall verb must NOT yield lease")
  }

  // 2. Kills `rb13_recall_args`: calling `issue_signed_recall_lease` with a signed `context:recall`
  // whose `args_cbor` binds `["deliv-A", pkt_a]` while requesting `"deliv-B"` -> DENIED (`RECALL_DELIVERY_ARGS_MISMATCH`)!
  let pkt_a = sha256_hex("pkt-r13-a")
  let a_args = cbor_encode(CArray([CText("deliv-A"), CText(pkt_a)])).unwrap()
  let ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r13",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_recall_a = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch2,
      request_id: make_fixed_bytes(16, b'\x62'),
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: pfm_target,
      args_sha256: sha256_bytes(a_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.issue_signed_recall_lease(
      {
        connection_id: "conn-r13",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-codex-0",
        envelope: env_recall_a,
        args_cbor: a_args,
        approval_envelope: None,
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 0,
        token_cost: 0L,
        fault: WriteBoundaryFault::NoFault,
      },
      "deliv-B", // MISMATCHED delivery_id!
      pkt_a,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RECALL_DELIVERY_ARGS_MISMATCH")
    }
    Ok(_) => abort("rb13_recall_args: mismatched delivery args must fail")
  }

  // 3. Kills `rb13_route_nonmut`: execute non-mutating, non-read-only verb `context:fence` (bit 2)
  // -> succeeds AND workspace `generation`, `target_revision_hex`, and `effect_count` stay UNCHANGED!
  let ws_before = f.svc.load_workspace("pfm", "pfm").unwrap()
  let fence_args = make_canonical_args("fence-nonmut")
  let ch3 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r13",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_fence = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch3,
      request_id: make_fixed_bytes(16, b'\x63'),
      operation: { capability_bit: 6, command_verb: "context:fence" },
      target: pfm_target,
      args_sha256: sha256_bytes(fence_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-r13",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_fence,
      args_cbor: fence_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Ok(Executed(_, _, gen)) => assert_eq(gen, ws_before.generation)
    Ok(ReplayedFromReceipt(_, _, _)) => abort("unexpected replay")
    Err(d) => abort("context:fence failed: " + d.error_code)
  }
  let ws_after = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_after.generation, ws_before.generation)
  assert_eq(ws_after.target_revision_hex, ws_before.target_revision_hex)
  assert_eq(ws_after.effect_count, ws_before.effect_count)

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 22: R3 Probe P3 Int64 Quota Overflow Regression & RB-12 Publish-Guard Survivors
// (`rb12_cert_expiry_publish`, `rb12_quota_inodes_publish`, `rb12_approver_cert_expiry`)
// ============================================================================

///|
test "R3 Probe P3 Int64 quota overflow regression & RB-12 publish-guard survivors" {
  let f = build_verified_r3_fixture("r3_p3_rb12")
  let pfm_target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-p3-l",
    "deliv-p3-l",
    sha256_hex("pkt-p3-l"),
    b'\x80',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let lease_b = hex_to_bytes(lease.lease_id_hex).unwrap()

  // 1. Probe P3 Step 1: flush:write with requested_bytes=10L, requested_inodes=1L -> Executed!
  let a1 = make_canonical_args("p3-step1")
  let ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-p3",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env1 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch1,
      request_id: make_fixed_bytes(16, b'\x81'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: pfm_target,
      args_sha256: sha256_bytes(a1),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-p3",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env1,
      args_cbor: a1,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 10L,
      requested_inodes: 1L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(Executed(_, _, 2L)),
  )
  let ws_p3_mid = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_p3_mid.used_bytes, 10L)
  assert_eq(ws_p3_mid.used_inodes, 1L)

  // 2. Probe P3 Step 2 (bytes Int64 max overflow): requested_bytes = 9223372036854775807L -> DENIED `QUOTA_EXCEEDED` (exit 4)!
  let a2 = make_canonical_args("p3-overflow-bytes")
  let ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-p3",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env2 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch2,
      request_id: make_fixed_bytes(16, b'\x82'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: pfm_target,
      args_sha256: sha256_bytes(a2),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-p3",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env2,
      args_cbor: a2,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 9223372036854775807L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 4)
      assert_eq(d.error_code, "QUOTA_EXCEEDED")
    }
    Ok(_) => abort("Probe P3: INT64_MAX requested_bytes MUST be denied")
  }

  // 3. Probe P3 Step 3 (inodes Int64 max overflow): requested_inodes = 9223372036854775807L -> DENIED `QUOTA_EXCEEDED` (exit 4)!
  let a3 = make_canonical_args("p3-overflow-inodes")
  let ch3 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-p3",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env3 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch3,
      request_id: make_fixed_bytes(16, b'\x83'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: pfm_target,
      args_sha256: sha256_bytes(a3),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-p3",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env3,
      args_cbor: a3,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 9223372036854775807L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 4)
      assert_eq(d.error_code, "QUOTA_EXCEEDED")
    }
    Ok(_) => abort("Probe P3: INT64_MAX requested_inodes MUST be denied")
  }
  let ws_p3_after = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_p3_after.used_bytes, 10L)
  assert_eq(ws_p3_after.used_inodes, 1L)
  assert_eq(ws_p3_after.generation, 2L)

  // 4. Probe P3 inside publish guard (`commit_staged_publication`): INT64_MAX staged -> DENIED `QUOTA_EXCEEDED_AT_PUBLISH`!
  let a4 = make_canonical_args("p3-publish-overflow")
  let ch4 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-p3",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env4 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch4,
      request_id: make_fixed_bytes(16, b'\x84'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: pfm_target,
      args_sha256: sha256_bytes(a4),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  let staged_ok = f.svc
    .admit_and_stage_request({
      connection_id: "conn-p3",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env4,
      args_cbor: a4,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    .unwrap()
  let staged_overflow : StagedPublication = {
    request_body: staged_ok.request_body,
    cert_sha256_hex: staged_ok.cert_sha256_hex,
    peer: staged_ok.peer,
    launch_id: staged_ok.launch_id,
    args_cbor: staged_ok.args_cbor,
    intent_digest_hex: staged_ok.intent_digest_hex,
    approval_body: staged_ok.approval_body,
    approval_sha256_hex: staged_ok.approval_sha256_hex,
    requested_bytes: 9223372036854775807L,
    requested_inodes: 0L,
    turn_cost: 1,
    token_cost: 10L,
    staged_at_utc_s: staged_ok.staged_at_utc_s,
    staged_at_mono_ms: staged_ok.staged_at_mono_ms,
  }
  match
    f.svc.commit_staged_publication(
      staged_overflow,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 4)
      assert_eq(d.error_code, "QUOTA_EXCEEDED_AT_PUBLISH")
    }
    Ok(_) => abort("Probe P3 publish guard MUST reject INT64_MAX bytes")
  }

  // 5. Kills `rb12_cert_expiry_publish` AND `rb12_quota_inodes_publish` on a dedicated workspace `pfm/ws-tight`!
  // Enroll a verified short-lived leaf (`not_after = now_s + 20L`, `tmpfs_inodes = 3L`)!
  let tight_kp = ed25519_keypair_from_seed(make_test_seed(530)).unwrap()
  let tight_sid = make_fixed_bytes(16, b'\x85')
  let tight_quotas : @pki.CapQuotas = {
    tmpfs_bytes: 1_048_576L,
    tmpfs_inodes: 3L,
    ssd_bytes: 4_194_304L,
    kg_nodes: 10_000L,
    rag_nodes: 10_000L,
    lease_ms: 900_000L,
  }
  let (tight_der, _) = r1_build_x509_cert(
    b'\x31',
    tight_sid,
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    tight_kp.public_key,
    f.pfm_ca_kp.seed,
    f.now_s - 60L,
    f.now_s + 20L, // Expires at now_s + 20L!
    {
      role: @pki.PkiRole::Session,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/ws-tight"),
      session_id: Some(tight_sid),
      quotas: tight_quotas,
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("ws-tight"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: r3_writer_leaf_pki_caps(),
        },
      ],
    },
    [],
  )
  let tight_cert = f.svc
    .enroll_verified_cert_chain(
      [tight_der, f.pfm_ca_der, f.master_der],
      f.vctx,
      f.peer,
      "launch-tight",
      f.now_s,
    )
    .unwrap()
  let tight_cert_b = hex_to_bytes(tight_cert.cert_sha256_hex).unwrap()
  let tight_rev = sha256_bytes(str_to_utf8("tight-rev"))
  let tight_plan = sha256_bytes(str_to_utf8("tight-plan"))
  assert_true(
    f.svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-tight",
      active_holder_id: "tight-holder",
      holder_epoch: 0L,
      k15_head_sha256_hex: sha256_hex("tight-head"),
      active_writer_cert_hex: tight_cert.cert_sha256_hex,
      active_writer_spki_hex: tight_cert.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: bytes_to_hex(tight_rev),
      live_plan_hex: bytes_to_hex(tight_plan),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )
  let tight_lease = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    tight_cert,
    tight_kp.seed,
    "pfm",
    "ws-tight",
    "conn-tight-l",
    "deliv-tight-l",
    sha256_hex("pkt-tight-l"),
    b'\x87',
    f.now_s,
    f.now_mono,
  ).unwrap()
  let tight_lease_b = hex_to_bytes(tight_lease.lease_id_hex).unwrap()
  let tight_target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("ws-tight"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }

  // 5a. Kills `rb12_quota_inodes_publish`: stage TWO requests each asking for 0 bytes, 2 inodes (ceiling=3);
  // commit first -> used_inodes=2; commit second -> DENIED `QUOTA_EXCEEDED_AT_PUBLISH` (exit 4)!
  let ti_a1 = make_canonical_args("tight-inode-1")
  let ti_a2 = make_canonical_args("tight-inode-2")
  let ti_ch1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-tight",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let ti_ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-tight",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let ti_s1 = f.svc
    .admit_and_stage_request({
      connection_id: "conn-tight",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-tight",
      envelope: sign_req(
        {
          instance_id: f.instance_id,
          cert_der_sha256: tight_cert_b,
          session_id: tight_sid,
          connection_challenge: ti_ch1,
          request_id: make_fixed_bytes(16, b'\x88'),
          operation: { capability_bit: 8, command_verb: "flush:write" },
          target: tight_target,
          args_sha256: sha256_bytes(ti_a1),
          expires_utc_s: f.now_s + 60L,
          lease_id: Some(tight_lease_b),
          approval_sha256: None,
          share_sha256: None,
        },
        tight_kp.seed,
      ),
      args_cbor: ti_a1,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 2L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    .unwrap()
  let ti_s2 = f.svc
    .admit_and_stage_request({
      connection_id: "conn-tight",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-tight",
      envelope: sign_req(
        {
          instance_id: f.instance_id,
          cert_der_sha256: tight_cert_b,
          session_id: tight_sid,
          connection_challenge: ti_ch2,
          request_id: make_fixed_bytes(16, b'\x89'),
          operation: { capability_bit: 8, command_verb: "flush:write" },
          target: tight_target,
          args_sha256: sha256_bytes(ti_a2),
          expires_utc_s: f.now_s + 60L,
          lease_id: Some(tight_lease_b),
          approval_sha256: None,
          share_sha256: None,
        },
        tight_kp.seed,
      ),
      args_cbor: ti_a2,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 2L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    .unwrap()
  assert_true(
    f.svc.commit_staged_publication(
      ti_s1,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    )
    is Ok(Executed(_, _, 2L)),
  )
  match
    f.svc.commit_staged_publication(
      ti_s2,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 4)
      assert_eq(d.error_code, "QUOTA_EXCEEDED_AT_PUBLISH")
    }
    Ok(_) => abort("rb12_quota_inodes_publish: second 2-inode commit must fail")
  }
  assert_eq(f.svc.load_workspace("pfm", "ws-tight").unwrap().used_inodes, 2L)

  // 5b. Kills `rb12_cert_expiry_publish`: stage valid request (`req.expires = now_s + 60L`),
  // commit at `now_s + 25L` (past cert `not_after = now_s + 20L`, STILL before `req.expires`) -> DENIED!
  let ce_args = make_canonical_args("tight-cert-exp")
  let ce_ch = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-tight",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let ce_staged = f.svc
    .admit_and_stage_request({
      connection_id: "conn-tight",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-tight",
      envelope: sign_req(
        {
          instance_id: f.instance_id,
          cert_der_sha256: tight_cert_b,
          session_id: tight_sid,
          connection_challenge: ce_ch,
          request_id: make_fixed_bytes(16, b'\x8a'),
          operation: { capability_bit: 8, command_verb: "flush:write" },
          target: tight_target,
          args_sha256: sha256_bytes(ce_args),
          expires_utc_s: f.now_s + 60L,
          lease_id: Some(tight_lease_b),
          approval_sha256: None,
          share_sha256: None,
        },
        tight_kp.seed,
      ),
      args_cbor: ce_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    .unwrap()
  match
    f.svc.commit_staged_publication(
      ce_staged,
      f.now_s + 25L,
      f.now_mono + 25_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CERT_EXPIRED_AT_PUBLISH")
    }
    Ok(_) => abort("rb12_cert_expiry_publish: expired requester cert must fail at publish")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "ws-tight", 2L, 1L)

  // 6. Kills `rb12_approver_cert_expiry`: short-lived verified approval leaf (`not_after = now_s + 15L`)
  // approves `kg:reset` with approval `expires = now_s + 60L`, commit at `now_s + 20L` -> DENIED (`APPROVAL_CERT_EXPIRED`)!
  let short_appr_kp = ed25519_keypair_from_seed(make_test_seed(531)).unwrap()
  let (short_appr_der, _) = r1_build_x509_cert(
    b'\x32',
    make_fixed_bytes(16, b'\x8b'),
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    short_appr_kp.public_key,
    f.pfm_ca_kp.seed,
    f.now_s - 60L,
    f.now_s + 15L, // Approval cert expires at now_s + 15L!
    {
      role: @pki.PkiRole::Approval,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/*"),
      session_id: None,
      quotas: r1_default_quotas(),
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
  let short_appr_cert = f.svc
    .enroll_verified_cert_chain(
      [short_appr_der, f.pfm_ca_der, f.master_der],
      f.vctx,
      f.peer,
      "launch-short-appr",
      f.now_s,
    )
    .unwrap()
  let short_appr_b = hex_to_bytes(short_appr_cert.cert_sha256_hex).unwrap()
  let ws_pfm_cur = f.svc.load_workspace("pfm", "pfm").unwrap()
  let op_reset : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let reset_args = make_canonical_args("short-appr-reset")
  let ab = encode_approval_body({
    instance_id: f.instance_id,
    approval_id: make_fixed_bytes(16, b'\x8c'),
    approval_cert_der_sha256: short_appr_b,
    session_cert_der_sha256: f.codex_cert_bytes,
    operation: op_reset,
    target: pfm_target,
    args_sha256: sha256_bytes(reset_args),
    reviewed_plan_sha256: hex_to_bytes(ws_pfm_cur.live_plan_hex).unwrap(),
    target_revision_sha256: hex_to_bytes(ws_pfm_cur.target_revision_hex).unwrap(),
    expires_utc_s: f.now_s + 60L,
  }).unwrap()
  let appr_env = sign_canonical_envelope(
    DOMAIN_APPROVAL_V1,
    ab,
    short_appr_kp.seed,
  ).unwrap()
  let ae_ch = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-p3",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let ae_staged = f.svc
    .admit_and_stage_request({
      connection_id: "conn-p3",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: sign_req(
        {
          instance_id: f.instance_id,
          cert_der_sha256: f.codex_cert_bytes,
          session_id: f.codex_session_id,
          connection_challenge: ae_ch,
          request_id: make_fixed_bytes(16, b'\x8d'),
          operation: op_reset,
          target: pfm_target,
          args_sha256: sha256_bytes(reset_args),
          expires_utc_s: f.now_s + 60L,
          lease_id: Some(lease_b),
          approval_sha256: Some(sha256_bytes(ab)),
          share_sha256: None,
        },
        f.codex_kp.seed,
      ),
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
    .unwrap()
  match
    f.svc.commit_staged_publication(
      ae_staged,
      f.now_s + 20L,
      f.now_mono + 20_000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVAL_CERT_EXPIRED")
    }
    Ok(_) => abort("rb12_approver_cert_expiry: expired approver cert must fail at publish")
  }
  r1_assert_ws_unchanged(f.svc, "pfm", "pfm", 2L, 1L)

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 23: R4 RB-01 Blocker #4 — Multi-Handle Concurrent CLI Witness Refresh
// vs Real Witness / Clock / Instance / Deletion Rollback Fail-Closed
// ============================================================================

///|
test "R4 RB-01: concurrent CLI enroll/witness advance keeps running daemon healthy while real rollbacks fail closed" {
  let f = build_verified_r3_fixture("r4_rb01_daemon_witness_refresh")
  let t0 = f.now_s
  let pfm_target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  // Snapshot initial witness bytes from t0 (used later to simulate a real backward witness restore!)
  let old_witness_bytes = fs_read_file(f.hw_path, 65_536).unwrap()

  // 1. Daemon (`f.svc`) serves a signed `context:recall` cleanly at t0
  let lease0 = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r4-d0",
    "deliv-r4-0",
    sha256_hex("pkt-r4-0"),
    b'\x90',
    t0,
    f.now_mono,
  ).unwrap()
  let lease0_b = hex_to_bytes(lease0.lease_id_hex).unwrap()
  assert_false(f.svc.rollback_detected)

  // 2. While `f.svc` (daemon) stays OPEN, a separate CLI process (`svc_cli`) opens the SAME
  //    state directory at `t0 + 10L` (advancing SQLite + on-disk witness to `t0 + 10L`)
  //    AND enrolls a brand-new verified session leaf (`cli_leaf`) via `enroll_verified_cert_chain`!
  let svc_cli = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    t0 + 10L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  let cli_kp = ed25519_keypair_from_seed(make_test_seed(610)).unwrap()
  let cli_sid = make_fixed_bytes(16, b'\xd1')
  let (cli_der, _) = r1_build_x509_cert(
    b'\x41',
    cli_sid,
    f.pfm_ca_parsed.subject_cn,
    f.pfm_ca_parsed.ski,
    cli_kp.public_key,
    f.pfm_ca_kp.seed,
    t0 - 60L,
    t0 + 600L,
    {
      role: @pki.PkiRole::Session,
      instance_id: f.instance_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/pfm"),
      session_id: Some(cli_sid),
      quotas: r1_default_quotas(),
      rules: [
        {
          tenant: Some("pfm"),
          workspace: Some("pfm"),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: @pki.PKI_CAP_CONTEXT_RECALL | @pki.PKI_CAP_KG_QUERY,
        },
      ],
    },
    [],
  )
  let cli_cert = svc_cli
    .enroll_verified_cert_chain(
      [cli_der, f.pfm_ca_der, f.master_der],
      f.vctx,
      f.peer,
      "launch-cli-live-enroll",
      t0 + 10L,
    )
    .unwrap()
  // Also advance epochs via a legitimate local revocation of an evil session on `svc_cli`!
  assert_true(
    svc_cli.commit_local_revocation(
      f.evil_ca_cert.cert_sha256_hex,
      REVOKE_KIND_SESSION,
      hex_to_bytes(f.evil_sess_cert.session_id_hex).unwrap(),
      1,
      None,
      t0 + 10L,
    )
    is Ok(_),
  )
  svc_cli.close()

  // 3. Running daemon (`f.svc`, still holding stale `t0` in memory!) serves signed requests at `t0 + 11L`:
  //    MUST advance cached high-water + epochs cleanly WITHOUT latching `rollback_detected`!
  let lease1 = r3_issue_signed_lease(
    f.svc,
    f.instance_id,
    f.peer,
    f.codex_cert,
    f.codex_kp.seed,
    "pfm",
    "pfm",
    "conn-r4-d1",
    "deliv-r4-1",
    sha256_hex("pkt-r4-1"),
    b'\x91',
    t0 + 11L,
    f.now_mono + 11_000L,
  ).unwrap()
  assert_false(f.svc.rollback_detected)
  assert_true(f.svc.high_water_utc_s >= t0 + 10L)
  assert_true(f.svc.high_water.high_water_utc_s >= t0 + 10L)
  assert_true(f.svc.revocation_epoch >= 1L)
  assert_true(f.svc.control_epoch >= 1L)
  let lease1_b = hex_to_bytes(lease1.lease_id_hex).unwrap()

  // Running daemon ALSO immediately serves the newly CLI-enrolled session leaf!
  assert_true(
    r3_issue_signed_lease(
      f.svc,
      f.instance_id,
      f.peer,
      cli_cert,
      cli_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-cli-leaf",
      "deliv-r4-cli",
      sha256_hex("pkt-r4-cli"),
      b'\x92',
      t0 + 11L,
      f.now_mono + 11_000L,
    )
    is Ok(_),
  )

  // Running daemon executes a mutating `flush:write` at `t0 + 12L` and advances witness monotonically!
  let flush_args = make_canonical_args("r4-daemon-flush-ok")
  let ch_f = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-r4-w",
    WIRE_PROFILE_NATIVE_V2,
    t0 + 12L,
    f.now_mono + 12_000L,
  )
  let env_f = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_f,
      request_id: make_fixed_bytes(16, b'\x93'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: pfm_target,
      args_sha256: sha256_bytes(flush_args),
      expires_utc_s: t0 + 42L,
      lease_id: Some(lease1_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-r4-w",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_f,
      args_cbor: flush_args,
      approval_envelope: None,
      now_utc_s: t0 + 12L,
      now_mono_ms: f.now_mono + 12_000L,
      requested_bytes: 16L,
      requested_inodes: 1L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(Executed(_, _, 2L)),
  )
  let _ = lease0_b
  assert_false(f.svc.rollback_detected)

  // 4A. Real clock rollback (`now_s < disk_hw`): peer CLI advances witness to `t0 + 30L`;
  //     running daemon called with `now_s = t0 + 25L` (< `t0 + 30L`) MUST fail closed
  //     with `CLOCK_ROLLBACK_DETECTED` and permanently latch `rollback_detected`!
  let svc_cli2 = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    t0 + 30L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  svc_cli2.close()
  match
    r3_issue_signed_lease(
      f.svc,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-clk-rb",
      "deliv-r4-clk",
      sha256_hex("pkt-r4-clk"),
      b'\x94',
      t0 + 25L, // < disk_hw (t0 + 30L)!
      f.now_mono + 25_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "CLOCK_ROLLBACK_DETECTED")
    }
    Ok(_) => abort("real clock rollback (now_s < disk_hw) MUST fail closed")
  }
  assert_true(f.svc.rollback_detected)
  // Subsequent request even at `t0 + 35L` stays latched (`HIGH_WATER_ROLLBACK_DETECTED`)!
  match
    r3_issue_signed_lease(
      f.svc,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-latched",
      "deliv-r4-lat",
      sha256_hex("pkt-r4-lat"),
      b'\x95',
      t0 + 35L,
      f.now_mono + 35_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_ROLLBACK_DETECTED")
    }
    Ok(_) => abort("latched rollback_detected MUST stay failed closed")
  }
  f.svc.close()

  // 4B. Real backward witness file rollback (`disk_hw < cached`):
  //     Open fresh daemon at `t0 + 30L`, then overwrite `hw_path` on disk with `t0` snapshot -> DENIED!
  let svc_d_back = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    t0 + 30L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  let cur_witness_bytes = fs_read_file(f.hw_path, 65_536).unwrap()
  assert_true(fs_atomic_write(f.hw_path, old_witness_bytes, 0o600) is Ok(_))
  match
    r3_issue_signed_lease(
      svc_d_back,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-back",
      "deliv-r4-back",
      sha256_hex("pkt-r4-back"),
      b'\x96',
      t0 + 31L,
      f.now_mono + 31_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_ROLLBACK_DETECTED")
    }
    Ok(_) => abort("backward on-disk witness restore MUST fail closed")
  }
  assert_true(svc_d_back.rollback_detected)
  svc_d_back.close()

  // Restore valid witness before Sub-case 4C
  assert_true(fs_atomic_write(f.hw_path, cur_witness_bytes, 0o600) is Ok(_))

  // 4C. Wrong `instance_id` witness file replaced while daemon is running -> DENIED (`HIGH_WATER_INSTANCE_MISMATCH`)!
  let svc_d_inst = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    t0 + 30L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  let wrong_hw = ProtectedHighWater::new(make_fixed_bytes(16, b'\xee'), t0 + 30L)
  assert_true(save_protected_high_water(f.hw_path, wrong_hw) is Ok(_))
  match
    r3_issue_signed_lease(
      svc_d_inst,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-inst",
      "deliv-r4-inst",
      sha256_hex("pkt-r4-inst"),
      b'\x97',
      t0 + 32L,
      f.now_mono + 32_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_INSTANCE_MISMATCH")
    }
    Ok(_) => abort("wrong-instance witness MUST fail closed")
  }
  assert_true(svc_d_inst.rollback_detected)
  svc_d_inst.close()

  // Restore valid witness before Sub-case 4D
  assert_true(fs_atomic_write(f.hw_path, cur_witness_bytes, 0o600) is Ok(_))

  // 4D. Deleted witness file while daemon is running -> DENIED (`HIGH_WATER_MISSING`) and latched!
  let svc_d_del = DreamscapeService::open(
    f.db_path,
    f.hw_path,
    f.instance_id,
    f.boot_id,
    f.policy_digest,
    t0 + 30L,
    DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  fs_unlink(f.hw_path)
  match
    r3_issue_signed_lease(
      svc_d_del,
      f.instance_id,
      f.peer,
      f.codex_cert,
      f.codex_kp.seed,
      "pfm",
      "pfm",
      "conn-r4-del",
      "deliv-r4-del",
      sha256_hex("pkt-r4-del"),
      b'\x98',
      t0 + 33L,
      f.now_mono + 33_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_MISSING")
    }
    Ok(_) => abort("deleted witness file while daemon runs MUST fail closed")
  }
  assert_true(svc_d_del.rollback_detected)
  svc_d_del.close()
  cleanup_test_files(f.db_path, f.hw_path)
}
