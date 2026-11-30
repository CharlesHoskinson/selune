///|
/// Integrated cross-capability acceptance tests for Selûne v0.3.0 Tasks `6.1` and `6.2`.
/// Exercises real `@pki` X.509 v3 Ed25519 chains, `@service` SQLite WAL daemon with
/// holder transfer & provider reservations, `@tenant_store` pinned KG generations with
/// concurrent publication & mount-loss SSD fallback, `@migration` 4-workspace cutover,
/// and `@proofs` SMT-verified guard predicates in one end-to-end suite.

///|
fn integ_bytes16(tag : Int) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  arr[0] = b'\x11'
  arr[14] = ((tag >> 8) & 0xFF).to_byte()
  arr[15] = (tag & 0xFF).to_byte()
  Bytes::from_array(arr)
}

///|
fn integ_bytes32(tag : Int) -> Bytes {
  @pki.sha256(@utf8.encode("selune-v030-integ-vec-" + tag.to_string()))
}

///|
fn integ_master_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 1_073_741_824L,
    tmpfs_inodes: 65_536L,
    ssd_bytes: 4_294_967_296L,
    kg_nodes: 100_000L,
    rag_nodes: 100_000L,
    lease_ms: 3_600_000L,
  }
}

///|
fn integ_tenant_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 268_435_456L,
    tmpfs_inodes: 8_192L,
    ssd_bytes: 1_073_741_824L,
    kg_nodes: 20_000L,
    rag_nodes: 20_000L,
    lease_ms: 900_000L,
  }
}

///|
fn integ_seat_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 67_108_864L,
    tmpfs_inodes: 2_048L,
    ssd_bytes: 268_435_456L,
    kg_nodes: 5_000L,
    rag_nodes: 5_000L,
    lease_ms: 300_000L,
  }
}

///|
fn integ_master_rules() -> Array[@pki.CapRule] {
  let all_caps = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_CERT_REVOKE |
    @pki.PKI_CAP_PLAN_APPROVE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP
  @pki.sort_cap_rules_canonical([
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: all_caps,
    },
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: all_caps,
    },
  ]).unwrap()
}

///|
fn[V : @pki.VaultSigner] integ_mint_cert(
  caller : @pki.CallerIdentity,
  vault : V,
  issuer_handle : @pki.OpaqueKeyHandle,
  purpose : @pki.SignerPurpose,
  tpl : @pki.CertTemplate,
) -> Bytes {
  let tbs = match @pki.build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => abort("build_dreamscape_tbs failed: exit=" + e.denial_code().exit_code().to_string())
  }
  let sig = match vault.sign(caller, issuer_handle, purpose, tbs) {
    Ok(s) => s
    Err(e) => abort("vault.sign failed: exit=" + e.denial_code().exit_code().to_string())
  }
  match @pki.assemble_dreamscape_cert(tbs, sig) {
    Ok(c) => c
    Err(e) => abort("assemble_dreamscape_cert failed: exit=" + e.denial_code().exit_code().to_string())
  }
}

///|
fn integ_canonical_args(tag : String) -> Bytes {
  @service.cbor_encode(@service.CborValue::CArray([@service.CborValue::CText(tag)])).unwrap()
}

///|
fn integ_sign_req(
  body : @service.RequestBody,
  seed : Bytes,
) -> @service.SignedEnvelope {
  let raw = @service.encode_request_body(body).unwrap()
  @service.sign_canonical_envelope(@service.DOMAIN_REQUEST_V1, raw, seed).unwrap()
}

///|
fn integ_build_kg_fixture(
  workspace_id : String,
  node_count : Int,
  label : String,
) -> @ramdisk.KgSnapshotImport {
  let classes : Array[@ramdisk.OntClassInput] = [
    {
      class_id: "Entity",
      parent_class_id: None,
      extra_parents: [],
      rank_cert: Some(2L),
    },
    {
      class_id: "Requirement",
      parent_class_id: Some("Entity"),
      extra_parents: [],
      rank_cert: Some(1L),
    },
    {
      class_id: "Capability",
      parent_class_id: Some("Entity"),
      extra_parents: [],
      rank_cert: Some(1L),
    },
  ]
  let relations : Array[@ramdisk.OntRelationInput] = [
    {
      rel_name: "depends_on",
      domain_class: "Entity",
      range_class: "Entity",
      min_card: 0,
      max_card: 1000,
    },
  ]
  let nodes : Array[@ramdisk.KgNodeInput] = []
  let edges : Array[@ramdisk.KgEdgeInput] = []
  let entity_types : Array[@ramdisk.OntEntityTypeInput] = []
  for i = 0; i < node_count; i = i + 1 {
    let nid = "node:" + label + ":" + i.to_string()
    let kind = if i % 2 == 0 { "Requirement" } else { "Capability" }
    nodes.push({
      node_id: nid,
      kind,
      label: "Entity-" + label + "-" + i.to_string(),
      community_id: Some("comm-" + (i % 3).to_string()),
      god_rank: Some(1.0 / (i + 1).to_double()),
      source_id: "selune://v030/" + workspace_id + "/" + label + "/" + i.to_string(),
      source_rev: @pki.sha256_hex(@utf8.encode(label + ":" + i.to_string())),
      trust_class: @ramdisk.VerifiedReceipt,
    })
    entity_types.push({ entity_id: nid, class_id: kind })
    if i > 0 {
      edges.push({
        src_id: "node:" + label + ":" + (i - 1).to_string(),
        rel: "depends_on",
        dst_id: nid,
        source_id: "selune://v030/" + workspace_id + "/edge/" + label + "/" + i.to_string(),
        source_rev: @pki.sha256_hex(@utf8.encode("e:" + label + ":" + i.to_string())),
        trust_class: @ramdisk.VerifiedReceipt,
      })
    }
  }
  {
    workspace_id,
    schema_version: @ramdisk.KG_SCHEMA_VERSION,
    expected_source_digest: None,
    ontology_version: 1L,
    ranking_profile: "v030-integ",
    nodes,
    edges,
    classes,
    disjoint: [],
    relations,
    properties: [],
    entity_types,
    entity_props: [],
  }
}

///|
fn integ_mk_tmp_dir(tag : String) -> String {
  let nonce = @ramdisk.getpid().to_string() +
    "_" +
    @ramdisk.clock_monotonic_ns().to_string()
  let dir = "/tmp/selune-v030-integ/" + tag + "_" + nonce
  ignore(@ramdisk.mkdir_p(dir, mode=0o700))
  dir
}

///|
fn integ_rm_rf(path : String) -> Unit {
  if path.length() > 16 {
    ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", path]))
  }
}

///|
test "Task 6.1 integrated: real PKI X.509 chains -> Service holder transfer 0->1 fences old publish while retaining unresolved provider reservation until incoming recall + sign:recover" {
  // 1. Bootstrap real Master CA + Tenant/Coordinator CA (pathLen=0) via @pki.VaultSigner
  let owner = @pki.CallerIdentity::Owner("uid:1000:owner")
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "integ-v030-vault",
    integ_bytes32(100),
  )
  let admin_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(101)).unwrap()
  let policy : @pki.OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = integ_bytes16(61)
  let inst_hex = @pki.bytes_to_hex(inst_id)
  let t0 = 1_796_000_000L
  let trust_store = @pki.TrustStore::new()
  let anchor = trust_store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      integ_bytes16(62),
      integ_bytes16(63),
      t0,
      t0 + @pki.MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      integ_master_quotas(),
      integ_master_rules(),
    )
    .unwrap()
  let master_cert = @pki.parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(
      owner,
      "dreamscape-master-" + inst_hex,
      @pki.KeyRole::Master,
    )
    .unwrap()

  // Mint Coordinator/Tenant CA (CA=TRUE, pathLen=0, tenant:pfm/*)
  let coord_h = vault
    .create_or_resume(owner, "coord-pfm-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let writer_pki_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_CERT_REVOKE
  let coord_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(64),
      subject_id: integ_bytes16(65),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: coord_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + @pki.MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: integ_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: writer_pki_mask,
          },
        ],
      },
      permitted_uri_hosts: [@pki.format_uri_host(inst_hex, Some("pfm"))],
    },
  )
  let coord_cert = @pki.parse_dreamscape_cert(coord_ca_der).unwrap()
  let coord_ca_sha256_hex = @pki.sha256_hex(coord_ca_der)

  // Mint real X.509 v3 Ed25519 leaf certs for outgoing holder (Codex) and incoming holder (Muse)
  let codex_seed = integ_bytes32(201)
  let codex_pk = @pki.ed25519_public_key_from_seed(codex_seed).unwrap()
  let codex_sid = integ_bytes16(211)
  let codex_der = integ_mint_cert(
    owner,
    vault,
    coord_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(221),
      subject_id: codex_sid,
      issuer_cn: coord_cert.subject_cn,
      issuer_ski: coord_cert.ski,
      subject_public_key: codex_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/pfm"),
        session_id: Some(codex_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: Some("pfm"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK |
              @pki.COORDINATOR_LEAF_MASK |
              @pki.PKI_CAP_FLUSH_WRITE |
              @pki.PKI_CAP_HOLDER_TRANSFER,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let muse_seed = integ_bytes32(202)
  let muse_pk = @pki.ed25519_public_key_from_seed(muse_seed).unwrap()
  let muse_sid = integ_bytes16(212)
  let muse_der = integ_mint_cert(
    owner,
    vault,
    coord_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(222),
      subject_id: muse_sid,
      issuer_cn: coord_cert.subject_cn,
      issuer_ski: coord_cert.ski,
      subject_public_key: muse_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/pfm"),
        session_id: Some(muse_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: Some("pfm"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK |
              @pki.COORDINATOR_LEAF_MASK |
              @pki.PKI_CAP_FLUSH_WRITE |
              @pki.PKI_CAP_HOLDER_TRANSFER,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  // Issue 6 independent PFM-MUSE reader seats (M1..M6) via Coordinator CA with ZERO Master sign calls
  let verifier = trust_store.to_verifier_context().unwrap()
  let registry = @pki.EnrollmentRegistry::new()
  let coord_ctx : @pki.CoordinatorCaContext = {
    tenant_id: "pfm",
    workspace_id: Some("pfm"),
    coordinator_chain_ders: [coord_ca_der, anchor.anchor_der],
    coordinator_handle: coord_h,
    live_holder_id: "pfm-codex",
    live_holder_epoch: 0L,
    launch_id: "pfm-batch-61",
  }
  let shared_recall = @utf8.encode("{\"ws\":\"pfm\",\"gen\":1}")
  let seat_seeds : Array[Bytes] = []
  let seat_inputs : Array[@pki.SeatLaunchInput] = []
  let seat_names = ["M1", "M2", "M3", "M4", "M5", "M6"]
  for i = 0; i < 6; i = i + 1 {
    let s_seed = integ_bytes32(300 + i)
    seat_seeds.push(s_seed)
    let s_pk = @pki.ed25519_public_key_from_seed(s_seed).unwrap()
    let sid = integ_bytes16(310 + i)
    let tid = integ_bytes32(320 + i)
    let chal = integ_bytes32(330 + i)
    let seat_cap = @pki.build_pfm_reader_seat_cap(
      inst_id,
      "pfm",
      Some("pfm"),
      sid,
      integ_seat_quotas(),
    ).unwrap()
    let eb : @pki.EnrollmentBody = {
      instance_id: inst_id,
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_spki_der: @pki.build_ed25519_spki_der(s_pk).unwrap(),
      requested_scope_sha256: @pki.sha256(
        @pki.encode_cap_payload_cbor(seat_cap).unwrap(),
      ),
      expires_utc_s: t0 + 80L,
    }
    let sig = @pki.sign_enrollment_proof_with_seed(s_seed, eb).unwrap()
    seat_inputs.push({
      seat_id: seat_names[i],
      peer_principal: "uid:1000:seat-" + seat_names[i],
      session_id: sid,
      serial: integ_bytes16(340 + i),
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_public_key: s_pk,
      enrollment_signature: sig,
      initial_recall_payload: shared_recall,
    })
  }
  let master_signs_before = vault.sign_count_for_role(@pki.KeyRole::Master)
  let seat_bundles = @pki.issue_coordinator_seat_batch(
    coord_ctx,
    registry,
    vault,
    verifier,
    "pfm-codex",
    0L,
    integ_seat_quotas(),
    seat_inputs,
    t0 + 20L,
    900L,
  ).unwrap()
  assert_eq(
    vault.sign_count_for_role(@pki.KeyRole::Master),
    master_signs_before,
  )
  assert_eq(seat_bundles.length(), 6)

  // Lock the vault and cryptographically verify ALL real X.509 chains offline against the pinned Master anchor!
  vault.lock()
  let anchors = verifier.pinned_anchors
  let now_s = t0 + 30L
  let codex_verified = @pki.verify_certificate_chain(
    [codex_der, coord_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let muse_verified = @pki.verify_certificate_chain(
    [muse_der, coord_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let m1_verified = @pki.verify_certificate_chain(
    [seat_bundles[0].cert_der, coord_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()

  // 2. Open live SQLite3 WAL @service.DreamscapeService and enroll the verified PKI chains
  let tmp_dir = integ_mk_tmp_dir("task61")
  defer integ_rm_rf(tmp_dir)
  let db_path = tmp_dir + "/service.sqlite"
  let hw_path = tmp_dir + "/service.hwm"
  let peer = @service.os_current_peer()
  let boot_id = @service.os_boot_id()
  let now_mono = 500_000L
  let svc = @service.DreamscapeService::open(
    db_path,
    hw_path,
    inst_id,
    boot_id,
    @pki.sha256_hex(@utf8.encode("policy-v030")),
    now_s,
    @service.DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  defer svc.close()

  let extra_writer_svc_caps = @contracts.CAP_HOLDER_TRANSFER |
    @contracts.CAP_REVOKE |
    @service.CAP_PROVIDER_RECOVER
  let codex_enrolled = enrolled_cert_from_verified_pki(
    codex_verified,
    coord_ca_sha256_hex,
    peer,
    "launch-codex-0",
    @pki.bytes_to_hex(codex_sid),
    extra_service_caps=extra_writer_svc_caps,
    is_revoker=true,
  ).unwrap()
  let muse_enrolled = enrolled_cert_from_verified_pki(
    muse_verified,
    coord_ca_sha256_hex,
    peer,
    "launch-muse-1",
    @pki.bytes_to_hex(muse_sid),
    extra_service_caps=extra_writer_svc_caps,
  ).unwrap()
  let m1_sid = seat_inputs[0].session_id
  let m1_enrolled = enrolled_cert_from_verified_pki(
    m1_verified,
    coord_ca_sha256_hex,
    peer,
    "launch-seat-m1",
    @pki.bytes_to_hex(m1_sid),
  ).unwrap()

  assert_true(svc.enroll_cert(codex_enrolled) is Ok(_))
  assert_true(svc.enroll_cert(muse_enrolled) is Ok(_))
  assert_true(svc.enroll_cert(m1_enrolled) is Ok(_))

  let init_k15_head = @pki.sha256(@utf8.encode("k15-genesis-pfm-61"))
  assert_true(
    svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "pfm",
      active_holder_id: "pfm-codex",
      holder_epoch: 0L,
      k15_head_sha256_hex: @pki.bytes_to_hex(init_k15_head),
      active_writer_cert_hex: codex_enrolled.cert_sha256_hex,
      active_writer_spki_hex: codex_enrolled.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: @pki.sha256_hex(@utf8.encode("rev-1")),
      live_plan_hex: @pki.sha256_hex(@utf8.encode("plan-1")),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )

  // Issue leases for Codex (epoch 0), Muse (pre-transfer epoch 0), and Reader M1
  let codex_lease = svc
    .issue_recall_lease(
      codex_enrolled.cert_sha256_hex,
      peer,
      "launch-codex-0",
      "pfm",
      @pki.sha256_hex(@utf8.encode("pkt-codex-e0")),
      now_s,
      now_mono,
    )
    .unwrap()
  let muse_pre_lease = svc
    .issue_recall_lease(
      muse_enrolled.cert_sha256_hex,
      peer,
      "launch-muse-1",
      "pfm",
      @pki.sha256_hex(@utf8.encode("pkt-muse-pre")),
      now_s,
      now_mono,
    )
    .unwrap()
  let m1_lease = svc
    .issue_recall_lease(
      m1_enrolled.cert_sha256_hex,
      peer,
      "launch-seat-m1",
      "pfm",
      @pki.sha256_hex(@utf8.encode("pkt-m1")),
      now_s,
      now_mono,
    )
    .unwrap()

  // 3. Codex stages an in-flight write AND creates an unresolved provider signing reservation
  let codex_cert_b = @pki.sha256(codex_der)
  let muse_cert_b = @pki.sha256(muse_der)
  let m1_cert_b = @pki.sha256(seat_bundles[0].cert_der)
  let codex_lease_b = @pki.hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let muse_pre_lease_b = @pki.hex_to_bytes(muse_pre_lease.lease_id_hex).unwrap()
  let m1_lease_b = @pki.hex_to_bytes(m1_lease.lease_id_hex).unwrap()

  let old_args = integ_canonical_args("codex-inflight-61")
  let ch_c1 = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-codex",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s,
      now_mono,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let old_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: codex_cert_b,
      session_id: codex_sid,
      connection_challenge: ch_c1,
      request_id: integ_bytes16(401),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(old_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    codex_seed,
  )
  let staged_old = match
    svc.admit_and_stage_request({
      connection_id: "conn-codex",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: old_env,
      args_cbor: old_args,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Ok(s) => s
    Err(e) => abort("admit_and_stage_request failed: " + e.error_code + " " + e.redacted_message)
  }

  assert_true(
    svc.create_provider_reservation({
      reservation_id: "res-61-inflight",
      tenant_id: "pfm",
      workspace_id: "pfm",
      intent_digest_hex: staged_old.intent_digest_hex,
      owner_holder_epoch: 0L,
      owner_cert_hex: codex_enrolled.cert_sha256_hex,
      status: @service.ProviderReservationStatus::Reserved,
      cost_units: 500L,
      recovered_by_cert_hex: "",
    })
    is Ok(_),
  )

  // 4. Commit certified cross-model holder transfer (epoch 0 -> 1) and verify agreement with @proofs!
  let (advanced, next_ep) = @proofs.epoch_advance(0L, 0L, 100L)
  assert_true(advanced)
  assert_eq(next_ep, 1L)

  let inc_ch = integ_bytes32(410)
  let muse_spki_b = @pki.hex_to_bytes(muse_enrolled.spki_sha256_hex).unwrap()
  let transfer_body = @service.encode_holder_transfer_body({
    instance_id: inst_id,
    tenant: "pfm",
    workspace: "pfm",
    transfer_id: integ_bytes16(411),
    expected_epoch: 0L,
    next_epoch: 1L,
    expected_k15_head_sha256: init_k15_head,
    outgoing_writer_cert_sha256: codex_cert_b,
    incoming_writer_cert_sha256: muse_cert_b,
    incoming_spki_sha256: muse_spki_b,
    authorizing_cert_sha256: codex_cert_b,
    expires_utc_s: now_s + 120L,
  }).unwrap()
  let t_env = @service.sign_canonical_envelope(
    @service.DOMAIN_HOLDER_TRANSFER_V1,
    transfer_body,
    codex_seed,
  ).unwrap()
  let accept_body = @service.encode_holder_accept_body({
    instance_id: inst_id,
    transfer_body_sha256: @pki.sha256(transfer_body),
    incoming_challenge: inc_ch,
  }).unwrap()
  let a_env = @service.sign_canonical_envelope(
    @service.DOMAIN_HOLDER_ACCEPT_V1,
    accept_body,
    muse_seed,
  ).unwrap()

  let ev = svc
    .commit_holder_transfer(t_env, a_env, inc_ch, "pfm-muse", now_s + 1L)
    .unwrap()
  assert_eq(ev.from_epoch, 0L)
  assert_eq(ev.to_epoch, 1L)
  let gen_after_transfer = svc.load_workspace("pfm", "pfm").unwrap().generation

  // SMT-proved fencing guard agrees: epoch 0 staged work is NO LONGER current at epoch 1!
  assert_false(
    @proofs.current_at_publish(
      0L, 0L, 0L, 1L, 0L, 1L, 1L, 0L, 0L, 1L, 1L, false,
    ),
  )

  // 5. Old-holder staged write MUST be fenced with exit 3 and ZERO workspace mutation!
  match
    svc.commit_staged_publication(
      staged_old,
      now_s + 1L,
      now_mono + 1000L,
      @service.WriteBoundaryFault::NoFault,
    ) {
    Err(d) => assert_eq(d.exit_code(), 3)
    Ok(_) => abort("Task 6.1 failed: old holder published after transfer!")
  }
  assert_eq(
    svc.load_workspace("pfm", "pfm").unwrap().generation,
    gen_after_transfer,
  )

  // 6. In-flight provider reservation MUST remain Reserved (still charged 500 units)!
  let res_after_transfer = svc
    .load_provider_reservation("res-61-inflight")
    .unwrap()
  assert_eq(
    res_after_transfer.status,
    @service.ProviderReservationStatus::Reserved,
  )
  assert_eq(res_after_transfer.cost_units, 500L)

  // 7. Independent PKI-minted reader seat M1 continues reading undisturbed!
  let q_args = integ_canonical_args("m1-read-after-transfer")
  let ch_m1 = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-m1",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 2L,
      now_mono + 2000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let m1_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: m1_cert_b,
      session_id: m1_sid,
      connection_challenge: ch_m1,
      request_id: integ_bytes16(412),
      operation: { capability_bit: 3, command_verb: "kg:query" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(q_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(m1_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    seat_seeds[0],
  )
  assert_true(
    svc.execute_request({
      connection_id: "conn-m1",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-seat-m1",
      envelope: m1_env,
      args_cbor: q_args,
      approval_envelope: None,
      now_utc_s: now_s + 2L,
      now_mono_ms: now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    })
    is Ok(_),
  )

  // 8. Incoming holder Muse CANNOT reconcile reservation BEFORE obtaining a fresh epoch-1 recall lease!
  let rec_args = integ_canonical_args("recover-61")
  let ch_m_pre = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-muse",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 2L,
      now_mono + 2000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let rec_pre_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: muse_cert_b,
      session_id: muse_sid,
      connection_challenge: ch_m_pre,
      request_id: integ_bytes16(413),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(rec_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(muse_pre_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    muse_seed,
  )
  match
    svc.recover_provider_reservation("res-61-inflight", {
      connection_id: "conn-muse",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_pre_env,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: now_s + 2L,
      now_mono_ms: now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 5)
    Ok(_) => abort("Task 6.1 failed: recovery succeeded without fresh recall!")
  }
  assert_eq(
    svc.load_provider_reservation("res-61-inflight").unwrap().status,
    @service.ProviderReservationStatus::Reserved,
  )

  // 9. Incoming holder obtains fresh epoch-1 recall lease -> reconciles reservation cleanly!
  let muse_fresh_lease = svc
    .issue_recall_lease(
      muse_enrolled.cert_sha256_hex,
      peer,
      "launch-muse-1",
      "pfm",
      @pki.sha256_hex(@utf8.encode("pkt-muse-epoch1")),
      now_s + 3L,
      now_mono + 3000L,
    )
    .unwrap()
  assert_eq(muse_fresh_lease.holder_epoch, 1L)
  let muse_fresh_b = @pki.hex_to_bytes(muse_fresh_lease.lease_id_hex).unwrap()
  let ch_m_ok = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-muse",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 3L,
      now_mono + 3000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let rec_ok_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: muse_cert_b,
      session_id: muse_sid,
      connection_challenge: ch_m_ok,
      request_id: integ_bytes16(414),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(rec_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(muse_fresh_b),
      approval_sha256: None,
      share_sha256: None,
    },
    muse_seed,
  )
  let recovered = svc
    .recover_provider_reservation("res-61-inflight", {
      connection_id: "conn-muse",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_ok_env,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: now_s + 3L,
      now_mono_ms: now_mono + 3000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    })
    .unwrap()
  assert_eq(recovered.status, @service.ProviderReservationStatus::Reconciled)
  assert_eq(recovered.recovered_by_cert_hex, muse_enrolled.cert_sha256_hex)
}

///|
test "Task 6.2 integrated: PKI-scoped TenantStore single-generation reads under concurrent publication + mount loss, cross-tenant isolation & 4-workspace migration cutover" {
  // 1. Bootstrap TenantStore with real SSD state & simulated tmpfs mount slots under /tmp
  let base = integ_mk_tmp_dir("task62")
  defer integ_rm_rf(base)
  let state_dir = @ramdisk.path_join(base, "ssd_state")
  let mount_alpha_dir = @ramdisk.path_join(base, "mounts/tenant-alpha")
  let mount_beta_dir = @ramdisk.path_join(base, "mounts/tenant-beta")
  ignore(@ramdisk.mkdir_p(state_dir, mode=0o700))
  ignore(@ramdisk.mkdir_p(mount_alpha_dir, mode=0o700))
  ignore(@ramdisk.mkdir_p(mount_beta_dir, mode=0o700))

  let inst_hex = @pki.sha256_hex(@utf8.encode("selune-v030-inst-62"))
  let mig_inst_hex = "0123456789abcdef0123456789abcdef"
  let store = match @tenant_store.TenantStore::open(state_dir, inst_hex) {
    Ok(s) => s
    Err(e) => abort("TenantStore::open failed: " + e.code + " " + e.message)
  }
  defer store.close()

  let stat_alpha = @ramdisk.stat_mount(mount_alpha_dir).unwrap()
  let stat_beta = @ramdisk.stat_mount(mount_beta_dir).unwrap()
  let mnt_id_alpha = @ramdisk.stat_mount_id(mount_alpha_dir).unwrap()
  let mnt_id_beta = @ramdisk.stat_mount_id(mount_beta_dir).unwrap()
  let slot_alpha : @tenant_store.TenantMountRegistration = {
    tenant_id: "tenant-alpha",
    mount_path: mount_alpha_dir,
    expected_dev_id: stat_alpha.dev_id,
    expected_mnt_id: mnt_id_alpha,
    expected_fs_magic: stat_alpha.fs_magic,
    require_noswap: false,
    require_tmpfs: false,
    registered_uid: 1001,
    max_bytes: 67_108_864L,
    max_inodes: 4_096L,
  }
  let slot_beta : @tenant_store.TenantMountRegistration = {
    tenant_id: "tenant-beta",
    mount_path: mount_beta_dir,
    expected_dev_id: stat_beta.dev_id,
    expected_mnt_id: mnt_id_beta,
    expected_fs_magic: stat_beta.fs_magic,
    require_noswap: false,
    require_tmpfs: false,
    registered_uid: 1002,
    max_bytes: 67_108_864L,
    max_inodes: 4_096L,
  }
  let healthy_probe_alpha : @tenant_store.MountTelemetryProbe = {
    stat_override: Some({
      total_bytes: 67_108_864L,
      free_bytes: 60_000_000L,
      used_bytes: 7_108_864L,
      total_inodes: 4_096L,
      free_inodes: 3_900L,
      used_inodes: 196L,
      fs_magic: stat_alpha.fs_magic,
      dev_id: stat_alpha.dev_id,
      is_tmpfs: true,
    }),
    mnt_id_override: Some(mnt_id_alpha),
    noswap_override: Some(true),
    force_missing: false,
  }
  let lost_mount_probe : @tenant_store.MountTelemetryProbe = {
    stat_override: None,
    mnt_id_override: None,
    noswap_override: None,
    force_missing: true,
  }
  let healthy_probe_beta : @tenant_store.MountTelemetryProbe = {
    stat_override: Some({
      total_bytes: 67_108_864L,
      free_bytes: 60_000_000L,
      used_bytes: 7_108_864L,
      total_inodes: 4_096L,
      free_inodes: 3_900L,
      used_inodes: 196L,
      fs_magic: stat_beta.fs_magic,
      dev_id: stat_beta.dev_id,
      is_tmpfs: true,
    }),
    mnt_id_override: Some(mnt_id_beta),
    noswap_override: Some(true),
    force_missing: false,
  }

  let all_caps = @contracts.CAP_CONTEXT_RECALL |
    @contracts.CAP_CONTEXT_HYDRATE_READ |
    @contracts.CAP_CONTEXT_HYDRATE_PUBLISH |
    @contracts.CAP_KG_QUERY |
    @contracts.CAP_KG_INGEST |
    @contracts.CAP_CHECKPOINT |
    @contracts.CAP_FENCE |
    @contracts.CAP_HANDOFF |
    @contracts.CAP_FLUSH |
    @contracts.CAP_TENANT_BOOTSTRAP
  let limits : @contracts.TenantLimits = {
    max_bytes: 67_108_864L,
    max_inodes: 4_096L,
    max_pinned_generations: 16,
    max_lease_turns: 20,
    max_lease_tokens: 100_000L,
    max_lease_ttl_ms: 900_000L,
  }
  let make_caller = fn(
    tenant_id : String,
    ns : String,
    uid : Int,
    role : @contracts.CertRole,
    caps : UInt64,
    tag : String,
  ) -> @tenant_store.CallerIdentity {
    {
      principal_uid: uid,
      scope: {
        instance_id_hex: inst_hex,
        tenant_id,
        namespace_prefix: ns,
        role,
        path_len: 0,
        capability_mask: caps,
        limits,
        not_before_ms: 1_000_000L,
        not_after_ms: 9_999_999_000L,
      },
      cert_der_sha256: @pki.sha256_hex(@utf8.encode("cert-" + tag)),
      spki_sha256: @pki.sha256_hex(@utf8.encode("spki-" + tag)),
      session_id: "sess-" + tag,
      launch_id: "launch-" + tag,
    }
  }

  let prov_alpha = make_caller(
    "tenant-alpha",
    "tenant-alpha",
    1001,
    @contracts.CertRole::MasterCa,
    all_caps,
    "prov-alpha",
  )
  let prov_beta = make_caller(
    "tenant-beta",
    "tenant-beta",
    1002,
    @contracts.CertRole::MasterCa,
    all_caps,
    "prov-beta",
  )
  match
    store.bootstrap_tenant_workspace(
      prov_alpha,
      {
        intent_id: "bs-alpha-62",
        tenant_id: "tenant-alpha",
        workspace_id: "ws-kg",
        registered_uid: 1001,
        initial_holder_id: "coord-alpha",
        initial_holder_spki_sha256: @pki.sha256_hex(@utf8.encode("coord-alpha")),
        tenant_limits: limits,
        mount_slot: Some(slot_alpha),
        ssd_only: false,
        origin_dir: None,
        now_utc_s: 5_000L,
      },
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(_) => ()
    Err(e) => abort("bootstrap alpha failed: " + e.code + " " + e.message)
  }
  match
    store.bootstrap_tenant_workspace(
      prov_beta,
      {
        intent_id: "bs-beta-62",
        tenant_id: "tenant-beta",
        workspace_id: "ws-iso",
        registered_uid: 1002,
        initial_holder_id: "coord-beta",
        initial_holder_spki_sha256: @pki.sha256_hex(@utf8.encode("coord-beta")),
        tenant_limits: limits,
        mount_slot: Some(slot_beta),
        ssd_only: false,
        origin_dir: None,
        now_utc_s: 5_000L,
      },
      mount_probe=healthy_probe_beta,
    ) {
    Ok(_) => ()
    Err(e) => abort("bootstrap beta failed: " + e.code + " " + e.message)
  }

  let alpha_writer = make_caller(
    "tenant-alpha",
    "tenant-alpha/ws-kg",
    1001,
    @contracts.CertRole::SessionLeaf,
    all_caps,
    "alpha-writer",
  )
  let beta_reader = make_caller(
    "tenant-beta",
    "tenant-beta/ws-iso",
    1002,
    @contracts.CertRole::SessionLeaf,
    @contracts.CAP_KG_QUERY,
    "beta-reader",
  )

  // 2. Publish Gen 1 into RAM projection and verify agreement with @proofs.publish_generation
  let (pub1_ok, pub1_gen) = @proofs.publish_generation(
    0L, 1L, true, true, true, true, true,
  )
  assert_true(pub1_ok)
  assert_eq(pub1_gen, 1L)
  let ing1 = match
    store.kg_ingest_hydrate(
      alpha_writer,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 40, "gen1"),
      "sess-alpha-writer",
      5_001L,
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(r) => r
    Err(e) => abort("kg_ingest_hydrate gen1 failed: " + e.code + " " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_eq(ing1.storage_origin, @ramdisk.StorageOrigin::RamTmpfsProjection)

  // 3. Pin 5 concurrent readers on Gen 1 BEFORE publishing Gen 2
  let gen1_readers : Array[@tenant_store.PinnedKgReader] = []
  for i = 0; i < 5; i = i + 1 {
    let r_caller = make_caller(
      "tenant-alpha",
      "tenant-alpha/ws-kg",
      1001,
      @contracts.CertRole::SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "alpha-r1-" + i.to_string(),
    )
    let r = store
      .pin_kg_reader(
        r_caller,
        "tenant-alpha",
        "ws-kg",
        "sess-alpha-r1-" + i.to_string(),
        5_002_000L,
        mount_probe=healthy_probe_alpha,
      )
      .unwrap()
    assert_eq(r.generation(), 1L)
    assert_eq(r.graph_digest(), ing1.graph_digest)
    gen1_readers.push(r)
  }
  assert_eq(store.pinned_reader_count_for("tenant-alpha", "ws-kg", 1L), 5)

  // 4. Concurrently publish Gen 2 (80 nodes) while all 5 Gen 1 readers stay pinned!
  let (pub2_ok, pub2_gen) = @proofs.publish_generation(
    1L, 2L, true, true, true, true, true,
  )
  assert_true(pub2_ok)
  assert_eq(pub2_gen, 2L)
  let ing2 = store
    .kg_ingest_hydrate(
      alpha_writer,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 80, "gen2"),
      "sess-alpha-writer",
      5_003L,
      mount_probe=healthy_probe_alpha,
    )
    .unwrap()
  assert_eq(ing2.generation, 2L)
  assert_true(ing2.graph_digest != ing1.graph_digest)

  // 5. Simulate sudden tmpfs mount loss! Open 5 MORE readers -> MUST fall back to verified SSD on Gen 2!
  let gen2_ssd_readers : Array[@tenant_store.PinnedKgReader] = []
  for i = 0; i < 5; i = i + 1 {
    let r_caller = make_caller(
      "tenant-alpha",
      "tenant-alpha/ws-kg",
      1001,
      @contracts.CertRole::SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "alpha-r2-" + i.to_string(),
    )
    let r = store
      .pin_kg_reader(
        r_caller,
        "tenant-alpha",
        "ws-kg",
        "sess-alpha-r2-" + i.to_string(),
        5_004_000L,
        mount_probe=lost_mount_probe,
      )
      .unwrap()
    assert_eq(r.generation(), 2L)
    assert_eq(r.graph_digest(), ing2.graph_digest)
    assert_eq(r.storage_origin(), @ramdisk.StorageOrigin::SsdAuthoritativeFallback)
    gen2_ssd_readers.push(r)
  }

  // 6. Verify ZERO mixed generations across ALL 10 concurrent readers (5 on Gen 1 + 5 on Gen 2 SSD)!
  for r in gen1_readers {
    let (n, e) = r.count_nodes_and_edges().unwrap()
    assert_eq(n, 40L)
    assert_eq(e, 39L)
    assert_eq(r.generation(), 1L)
    assert_eq(r.graph_digest(), ing1.graph_digest)
  }
  for r in gen2_ssd_readers {
    let (n, e) = r.count_nodes_and_edges().unwrap()
    assert_eq(n, 80L)
    assert_eq(e, 79L)
    assert_eq(r.generation(), 2L)
    assert_eq(r.graph_digest(), ing2.graph_digest)
  }

  // 7. Cross-tenant isolation: tenant-beta is DENIED reading tenant-alpha without a ReadGrant!
  match
    store.pin_kg_reader(
      beta_reader,
      "tenant-alpha",
      "ws-kg",
      "sess-beta-intrude",
      5_005_000L,
      mount_probe=lost_mount_probe,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("Task 6.2 failed: cross-tenant read without grant succeeded!")
  }

  for r in gen1_readers {
    store.release_kg_reader(r, mount_probe=lost_mount_probe)
  }
  for r in gen2_ssd_readers {
    store.release_kg_reader(r, mount_probe=lost_mount_probe)
  }

  // 8. Exercise @migration 4-workspace shadow migration + atomic cutover + post-cutover legacy refusal
  let snapshot = @migration.build_canonical_four_workspace_fixture()
  let engine = @migration.MigrationEngine::new(
    mig_inst_hex,
    "vh-default-tenant-issuer-62",
    @migration.sha256_hex("default-tenant-issuer-pub-62"),
  ).unwrap()
  let approval : @migration.OwnerSnapshotApproval = {
    owner_principal: "owner:charles",
    source_state_dir: snapshot.state_dir,
    snapshot_digest_hex: @migration.compute_legacy_snapshot_digest(snapshot),
    instance_id_hex: mig_inst_hex,
    approved_at_ms: 1_796_000_000_000L,
  }
  let mig = engine
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      @migration.MigrationFaultPoint::NoFault,
    )
    .unwrap()
  assert_eq(mig.active_mode, @migration.AuthorityFormatMode::V030Active)
  assert_eq(mig.imported_workspace_count, 4)
  assert_true(engine.audit_zero_legacy_secrets_in_v030() is Ok(_))

  // Post-cutover legacy HMAC & legacy lease MUST be refused!
  match
    engine.admit_mutation(
      @migration.MutationCredential::LegacyHmacOwnerAck(
        "nonce-legacy-62",
        @migration.sha256_hex("legacy-hmac-deadbeef"),
        "context_pin",
      ),
      @migration.DEFAULT_TENANT_ID,
      "pfm",
      "context.pin",
      @contracts.CAP_CHECKPOINT,
      true,
      1_796_000_100_000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("legacy HMAC mutation MUST be refused post-cutover!")
  }
  match
    engine.admit_mutation(
      @migration.MutationCredential::LegacyV02Lease(
        "legacy-lease-62",
        "pfm",
        "seat-m1",
      ),
      @migration.DEFAULT_TENANT_ID,
      "pfm",
      "flush.write",
      @contracts.CAP_FLUSH,
      true,
      1_796_000_100_000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 5)
    Ok(_) => abort("legacy lease mutation MUST be refused post-cutover!")
  }
}
