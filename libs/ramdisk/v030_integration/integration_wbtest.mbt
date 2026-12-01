///|
/// Integrated cross-capability acceptance tests for Selûne v0.3.0 (`RB-04`, `RB-05`, `RB-06`):
/// - RB-04: Strict target-scoped PKI projection (no widening parameters, `flush:delete` != `flush:write`,
///   no cross-workspace rule union, chain enrollment via `@service.DreamscapeService::enroll_verified_cert_chain`)
/// - Task 6.1 (RB-05): Real `@pki` X.509 chains + REAL pending `@custody` opaque-key/fail-closed-journal
///   reservation + REAL pending `@sessions` FROST/Ed25519 threshold round -> certified holder transfer `0 -> 1`
///   fences old publish (`@proofs.current_at_publish` non-trivial with `not_revoked=true`), preserves both
///   provider reservations across transfer, rejects mismatched reservation/intent recovery, requires fresh
///   epoch-1 signed recall lease, and reconciles both providers cleanly.
/// - Task 6.2 (RB-06): Real `@pki.verify_certificate_chain` verified X.509 chains projected via
///   `tenant_caller_from_verified_pki` (canonical 32-hex `instance_id` & `tenant:<t>/<w>` namespace) ->
///   `@tenant_store` leased/holder-enforced `kg_ingest_hydrate`, physical tmpfs deletion on disk with
///   5 Gen-1 pinned readers + 5 Gen-2 SSD fallback readers (zero mixed generations), cross-tenant denial,
///   and REAL on-disk `@migration.execute_filesystem_shadow_cutover` + `admit_mutation_on_disk`.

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
fn integ_digest32(tag : String) -> @crypto_types.Digest32 {
  @crypto_types.Digest32::from_bytes(@pki.sha256(@utf8.encode(tag))).unwrap()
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
    @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_FLUSH_DELETE |
    @pki.PKI_CAP_MOUNT_REGISTER |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_CERT_REVOKE |
    @pki.PKI_CAP_PLAN_APPROVE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP |
    @pki.PKI_CAP_PROVIDER_RECOVER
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
    Err(e) =>
      abort(
        "build_dreamscape_tbs failed: exit=" +
        e.denial_code().exit_code().to_string(),
      )
  }
  let sig = match vault.sign(caller, issuer_handle, purpose, tbs) {
    Ok(s) => s
    Err(e) =>
      abort("vault.sign failed: exit=" + e.denial_code().exit_code().to_string())
  }
  match @pki.assemble_dreamscape_cert(tbs, sig) {
    Ok(c) => c
    Err(e) =>
      abort(
        "assemble_dreamscape_cert failed: exit=" +
        e.denial_code().exit_code().to_string(),
      )
  }
}

///|
fn integ_canonical_args(tag : String) -> Bytes {
  @service.cbor_encode(
    @service.CborValue::CArray([@service.CborValue::CText(tag)]),
  ).unwrap()
}

///|
fn integ_canonical_pair_args(a : String, b : String) -> Bytes {
  @service.cbor_encode(
    @service.CborValue::CArray([
      @service.CborValue::CText(a),
      @service.CborValue::CText(b),
    ]),
  ).unwrap()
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
/// Issue a real PoP-signed freshness lease via `@service.DreamscapeService::issue_signed_recall_lease`.
fn integ_issue_signed_recall_lease(
  svc : @service.DreamscapeService,
  inst_id : Bytes,
  boot_id : String,
  peer : @service.PeerCredentials,
  conn_id : String,
  launch_id : String,
  cert_der : Bytes,
  sid : Bytes,
  seed : Bytes,
  tenant : String,
  workspace : String,
  req_tag : Int,
  delivery_id : String,
  packet_digest_hex : String,
  now_s : Int64,
  now_mono : Int64,
) -> @service.FreshnessLeaseRecord {
  let args = integ_canonical_pair_args(delivery_id, packet_digest_hex)
  let ch = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      conn_id,
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s,
      now_mono,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: @pki.sha256(cert_der),
      session_id: sid,
      connection_challenge: ch,
      request_id: integ_bytes16(req_tag),
      operation: { capability_bit: 0, command_verb: "context:recall" },
      target: {
        tenant,
        workspace: Some(workspace),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(args),
      expires_utc_s: now_s + 60L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    seed,
  )
  match
    svc.issue_signed_recall_lease(
      {
        connection_id: conn_id,
        peer,
        profile_id: @service.WIRE_PROFILE_NATIVE_V2,
        launch_id,
        envelope: env,
        args_cbor: args,
        approval_envelope: None,
        now_utc_s: now_s,
        now_mono_ms: now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 0,
        token_cost: 0L,
        fault: @service.WriteBoundaryFault::NoFault,
      },
      delivery_id,
      packet_digest_hex,
    ) {
    Ok(l) => l
    Err(e) =>
      abort(
        "issue_signed_recall_lease failed: " +
        e.error_code +
        " " +
        e.redacted_message,
      )
  }
}

///|
/// Creates a unique temporary directory under `/mnt/ai-scratch/ramdisk-wbtest-...`
/// (falling back to `/tmp/selune-v030-integ/...` only when `/mnt/ai-scratch` is absent)
/// for real POSIX `@custody.FileJournalSink` tests. Cleaned up via `defer integ_rm_rf(...)`.
fn integ_mk_custody_sink_dir(tag : String) -> String {
  let nonce = @ramdisk.getpid().to_string() +
    "_" +
    @ramdisk.clock_monotonic_ns().to_string()
  let primary = "/mnt/ai-scratch/ramdisk-wbtest-" + tag + "_" + nonce
  if @ramdisk.is_dir("/mnt/ai-scratch") {
    match @ramdisk.mkdir_p(primary, mode=0o700) {
      Ok(_) => return primary
      Err(_) => ()
    }
  }
  let fallback = "/tmp/selune-v030-integ/ramdisk-wbtest-" + tag + "_" + nonce
  ignore(@ramdisk.mkdir_p(fallback, mode=0o700))
  fallback
}

///|
fn integ_find_session_pkg(
  pkgs : Array[@sessions.AuthenticatedPackage],
  signer_id : String,
) -> @sessions.AuthenticatedPackage {
  for p in pkgs {
    if p.context.signer_id == signer_id {
      return p
    }
  }
  abort("missing authenticated package for signer " + signer_id)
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
        source_rev: @pki.sha256_hex(
          @utf8.encode("e:" + label + ":" + i.to_string()),
        ),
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
fn integ_issue_tenant_lease(
  broker : @tenant_store.TenantLeaseBroker,
  writer : @tenant_store.CallerIdentity,
  workspace_id : String,
  uid : Int,
  tenant_limits : @contracts.TenantLimits,
  authority_rev : Int64,
  now_ms : Int64,
  expected_holder_epoch : Int64,
  observed_turns : Int64,
  observed_tokens : Int64,
) -> @tenant_store.WriteLeaseContext {
  let dlv = broker
    .begin_recall_delivery(
      writer,
      workspace_id,
      Some(uid),
      @pki.sha256_hex(
        @utf8.encode("recall:" + workspace_id + ":" + now_ms.to_string()),
      ),
      authority_rev,
      now_ms,
    )
    .unwrap()
  let rec = broker
    .complete_recall_and_issue_lease(
      writer,
      dlv.delivery_id,
      tenant_limits,
      Some(uid),
      now_ms + 10L,
      observed_turns,
      observed_tokens,
    )
    .unwrap()
  {
    broker,
    lease_id: rec.lease_id,
    expected_holder_epoch,
    observed_turns,
    observed_tokens,
  }
}

///|
fn integ_populate_legacy_v020_on_disk(state_dir : String) -> Unit {
  ignore(@ramdisk.mkdir_p(state_dir + "/workspaces/pfm", mode=0o700))
  ignore(
    @ramdisk.mkdir_p(state_dir + "/workspaces/ws-selune-crypto", mode=0o700),
  )
  ignore(
    @ramdisk.mkdir_p(state_dir + "/workspaces/ws-jenevelle-v2", mode=0o700),
  )
  ignore(
    @ramdisk.mkdir_p(
      state_dir + "/workspaces/ws-selunecraft-jenevelle",
      mode=0o700,
    ),
  )
  ignore(@ramdisk.mkdir_p(state_dir + "/staged", mode=0o700))
  ignore(@ramdisk.mkdir_p(state_dir + "/owner_auth", mode=0o700))
  ignore(@ramdisk.mkdir_p(state_dir + "/broker", mode=0o700))

  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/authority.sqlite",
    @utf8.encode("V020_PFM_AUTHORITY_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/kg.sqlite",
    @utf8.encode("V020_PFM_KG_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/k15_events.json",
    @utf8.encode("{\"workspace\":\"pfm\",\"epoch\":0}"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selune-crypto/authority.sqlite",
    @utf8.encode("V020_CRYPTO_AUTHORITY_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selune-crypto/kg.sqlite",
    @utf8.encode("V020_CRYPTO_KG_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/staged/ws-selune-crypto.reg",
    @utf8.encode("origin=/home/hoskinson/selune-crypto\n"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-jenevelle-v2/authority.sqlite",
    @utf8.encode("V020_JENEVELLE_AUTHORITY_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-jenevelle-v2/kg.sqlite",
    @utf8.encode("V020_JENEVELLE_KG_BYTES"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selunecraft-jenevelle/kg.sqlite",
    @utf8.encode("V020_SELUNECRAFT_KG_BYTES"),
    mode=0o600,
  ).unwrap()

  // Legacy secrets & live leases that MUST be excluded during v0.3.0 cutover
  @ramdisk.write_file_bytes_sync(
    state_dir + "/owner_auth/signing.key",
    @utf8.encode("LEGACY_HMAC_KEY_DO_NOT_MIGRATE"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/owner_auth/consumed_nonces.json",
    @utf8.encode("[\"legacy-nonce-1\"]"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/broker/broker.key",
    @utf8.encode("LEGACY_BROKER_KEY_DO_NOT_MIGRATE"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/broker/state.json",
    @utf8.encode("{\"leases\":[\"legacy-lease-1\"]}"),
    mode=0o600,
  ).unwrap()
}

///|
test "RB-04 integrated: strict target-scoped PKI projection prevents flush:delete->flush:write escalation and cross-workspace rule union" {
  let owner = @pki.CallerIdentity::Owner("uid:1000:owner")
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "integ-rb04-vault",
    integ_bytes32(500),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(501)).unwrap()
  let policy : @pki.OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = integ_bytes16(51)
  let inst_hex = @pki.bytes_to_hex(inst_id)
  let t0 = 1_796_000_000L
  let now_s = t0 + 30L
  let trust_store = @pki.TrustStore::new()
  let anchor = trust_store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      integ_bytes16(52),
      integ_bytes16(53),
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

  let tenant_h = vault
    .create_or_resume(owner, "tenant-pfm-rb04", @pki.KeyRole::Coordinator)
    .unwrap()
  let tenant_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_FLUSH_DELETE |
    @pki.PKI_CAP_CERT_REVOKE
  let tenant_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(54),
      subject_id: integ_bytes16(55),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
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
            mask: tenant_mask,
          },
        ],
      },
      permitted_uri_hosts: [@pki.format_uri_host(inst_hex, Some("pfm"))],
    },
  )
  let tenant_cert = @pki.parse_dreamscape_cert(tenant_ca_der).unwrap()

  // 1) flush:delete-only leaf (NO PKI_CAP_FLUSH_WRITE!)
  let del_seed = integ_bytes32(510)
  let del_pk = @pki.ed25519_public_key_from_seed(del_seed).unwrap()
  let del_sid = integ_bytes16(511)
  let del_only_der = integ_mint_cert(
    owner,
    vault,
    tenant_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(512),
      subject_id: del_sid,
      issuer_cn: tenant_cert.subject_cn,
      issuer_ski: tenant_cert.ski,
      subject_public_key: del_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-a"),
        session_id: Some(del_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: Some("ws-a"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PKI_CAP_CONTEXT_RECALL | @pki.PKI_CAP_FLUSH_DELETE,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  // 2) Split-rule leaf: recall ONLY on ws-a, checkpoint ONLY on ws-b
  let split_seed = integ_bytes32(520)
  let split_pk = @pki.ed25519_public_key_from_seed(split_seed).unwrap()
  let split_sid = integ_bytes16(521)
  let split_rules = @pki.sort_cap_rules_canonical([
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
      mask: @pki.PKI_CAP_CHECKPOINT_WRITE,
    },
  ]).unwrap()
  let split_der = integ_mint_cert(
    owner,
    vault,
    tenant_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(522),
      subject_id: split_sid,
      issuer_cn: tenant_cert.subject_cn,
      issuer_ski: tenant_cert.ski,
      subject_public_key: split_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: Some(split_sid),
        quotas: integ_seat_quotas(),
        rules: split_rules,
      },
      permitted_uri_hosts: [],
    },
  )

  vault.lock()
  let verifier = trust_store.to_verifier_context().unwrap()
  let del_v = @pki.verify_certificate_chain(
    [del_only_der, tenant_ca_der, anchor.anchor_der],
    verifier.pinned_anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let split_v = @pki.verify_certificate_chain(
    [split_der, tenant_ca_der, anchor.anchor_der],
    verifier.pinned_anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()

  // Projection assertions via verified_scope_for_target (ZERO widening!)
  let del_scope = verified_scope_for_target(
    del_v,
    "pfm",
    Some("ws-a"),
    @pki.ResourceKind::Workspace,
  )
  assert_true((del_scope.capability_mask & @contracts.CAP_FLUSH_DELETE) != 0UL)
  assert_eq(del_scope.capability_mask & @contracts.CAP_FLUSH, 0UL)

  let split_scope_a = verified_scope_for_target(
    split_v,
    "pfm",
    Some("ws-a"),
    @pki.ResourceKind::Workspace,
  )
  assert_true(
    (split_scope_a.capability_mask & @contracts.CAP_CONTEXT_RECALL) != 0UL,
  )
  assert_eq(split_scope_a.capability_mask & @contracts.CAP_CHECKPOINT, 0UL)

  let split_scope_b = verified_scope_for_target(
    split_v,
    "pfm",
    Some("ws-b"),
    @pki.ResourceKind::Workspace,
  )
  assert_true(
    (split_scope_b.capability_mask & @contracts.CAP_CHECKPOINT) != 0UL,
  )
  assert_eq(split_scope_b.capability_mask & @contracts.CAP_CONTEXT_RECALL, 0UL)

  // Live service enforcement via enroll_verified_chain_in_service (ZERO caller-built EnrolledCert!)
  let tmp_dir = integ_mk_tmp_dir("rb04")
  defer integ_rm_rf(tmp_dir)
  let peer = @service.os_current_peer()
  let boot_id = @service.os_boot_id()
  let now_mono = 200_000L
  let svc = @service.DreamscapeService::open(
    tmp_dir + "/svc.sqlite",
    tmp_dir + "/svc.hwm",
    inst_id,
    boot_id,
    @pki.sha256_hex(@utf8.encode("policy-rb04")),
    now_s,
    @service.DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  defer svc.close()

  let _ = enroll_verified_chain_in_service(
    svc,
    [anchor.anchor_der],
    verifier,
    peer,
    "launch-master",
    now_s,
  ).unwrap()
  let _ = enroll_verified_chain_in_service(
    svc,
    [tenant_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-tenant",
    now_s,
    is_coordinator=true,
  ).unwrap()
  let del_enrolled = enroll_verified_chain_in_service(
    svc,
    [del_only_der, tenant_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-del-only",
    now_s,
  ).unwrap()
  let split_enrolled = enroll_verified_chain_in_service(
    svc,
    [split_der, tenant_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-split",
    now_s,
  ).unwrap()

  assert_eq(del_enrolled.scope.capability_mask & @contracts.CAP_FLUSH, 0UL)
  assert_true(
    svc.register_workspace({
      tenant_id: "pfm",
      workspace_id: "ws-a",
      active_holder_id: "holder-wsa",
      holder_epoch: 0L,
      k15_head_sha256_hex: @pki.sha256_hex(@utf8.encode("k15-wsa")),
      active_writer_cert_hex: del_enrolled.cert_sha256_hex,
      active_writer_spki_hex: del_enrolled.spki_sha256_hex,
      signing_delegation_active: true,
      generation: 1L,
      target_revision_hex: @pki.sha256_hex(@utf8.encode("rev-wsa")),
      live_plan_hex: @pki.sha256_hex(@utf8.encode("plan-wsa")),
      used_bytes: 0L,
      used_inodes: 0L,
      effect_count: 0L,
    })
    is Ok(_),
  )

  let del_lease = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-del",
    "launch-del-only",
    del_only_der,
    del_sid,
    del_seed,
    "pfm",
    "ws-a",
    530,
    "dlv-del",
    @pki.sha256_hex(@utf8.encode("pkt-del")),
    now_s,
    now_mono,
  )
  let del_lease_b = @pki.hex_to_bytes(del_lease.lease_id_hex).unwrap()
  let fw_args = integ_canonical_args("attempt-flush-write-from-del-only")
  let ch_fw = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-del",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 1L,
      now_mono + 1000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let fw_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: @pki.sha256(del_only_der),
      session_id: del_sid,
      connection_challenge: ch_fw,
      request_id: integ_bytes16(531),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-a"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(fw_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(del_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    del_seed,
  )
  match
    svc.execute_request({
      connection_id: "conn-del",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-del-only",
      envelope: fw_env,
      args_cbor: fw_args,
      approval_envelope: None,
      now_utc_s: now_s + 1L,
      now_mono_ms: now_mono + 1000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 3)
    Ok(_) => abort("RB-04 failed: flush:delete-only cert executed flush:write!")
  }

  // Split leaf obtains signed recall on ws-a, then MUST be DENIED checkpoint:write on ws-a!
  let split_lease_a = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-split",
    "launch-split",
    split_der,
    split_sid,
    split_seed,
    "pfm",
    "ws-a",
    532,
    "dlv-split-a",
    @pki.sha256_hex(@utf8.encode("pkt-split-a")),
    now_s + 1L,
    now_mono + 1000L,
  )
  let split_lease_b = @pki.hex_to_bytes(split_lease_a.lease_id_hex).unwrap()
  let ck_args = integ_canonical_args("attempt-checkpoint-on-wsa")
  let ch_ck = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-split",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 2L,
      now_mono + 2000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let ck_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: @pki.sha256(split_der),
      session_id: split_sid,
      connection_challenge: ch_ck,
      request_id: integ_bytes16(533),
      operation: { capability_bit: 5, command_verb: "checkpoint:write" },
      target: {
        tenant: "pfm",
        workspace: Some("ws-a"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(ck_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(split_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    split_seed,
  )
  match
    svc.execute_request({
      connection_id: "conn-split",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-split",
      envelope: ck_env,
      args_cbor: ck_args,
      approval_envelope: None,
      now_utc_s: now_s + 2L,
      now_mono_ms: now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 3)
    Ok(_) =>
      abort("RB-04 failed: split-rule leaf ran checkpoint:write on ws-a!")
  }
  assert_false(split_enrolled.is_revoker)
}

///|
test "Task 6.1 integrated (RB-04/RB-05): real PKI chains + real @custody/@sessions pending signing -> holder transfer 0->1 fences old publish & binds sign:recover to exact reservation + fresh epoch-1 signed recall" {
  // 1. Bootstrap real Master CA + Tenant/Coordinator CA (pathLen=0) via @pki.VaultSigner
  let owner = @pki.CallerIdentity::Owner("uid:1000:owner")
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "integ-v030-vault",
    integ_bytes32(100),
    owner_principal=Some("uid:1000:owner"),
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

  // Mint Coordinator/Tenant CA (CA=TRUE, pathLen=0, tenant:pfm/*) with REAL PKI_CAP_PROVIDER_RECOVER!
  let coord_h = vault
    .create_or_resume(owner, "coord-pfm-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let writer_pki_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_PROVIDER_RECOVER |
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

  // Mint real X.509 v3 Ed25519 writer leaves for Codex & Muse (ZERO injected caps; PKI_CAP_PROVIDER_RECOVER in cert!)
  let leaf_writer_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_PROVIDER_RECOVER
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
            mask: leaf_writer_mask,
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
            mask: leaf_writer_mask,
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

  // Lock vault; enroll Master -> Coordinator CA -> Codex, Muse, M1 strictly via enroll_verified_cert_chain!
  vault.lock()
  let now_s = t0 + 30L
  let tmp_dir = integ_mk_tmp_dir("task61")
  defer integ_rm_rf(tmp_dir)
  let peer = @service.os_current_peer()
  let boot_id = @service.os_boot_id()
  let now_mono = 500_000L
  let svc = @service.DreamscapeService::open(
    tmp_dir + "/service.sqlite",
    tmp_dir + "/service.hwm",
    inst_id,
    boot_id,
    @pki.sha256_hex(@utf8.encode("policy-v030")),
    now_s,
    @service.DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  ).unwrap()
  defer svc.close()

  let _ = enroll_verified_chain_in_service(
    svc,
    [anchor.anchor_der],
    verifier,
    peer,
    "launch-master-0",
    now_s,
  ).unwrap()
  let _ = enroll_verified_chain_in_service(
    svc,
    [coord_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-coord-ca",
    now_s,
    is_coordinator=true,
  ).unwrap()
  let codex_enrolled = enroll_verified_chain_in_service(
    svc,
    [codex_der, coord_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-codex-0",
    now_s,
  ).unwrap()
  let muse_enrolled = enroll_verified_chain_in_service(
    svc,
    [muse_der, coord_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-muse-1",
    now_s,
  ).unwrap()
  let m1_sid = seat_inputs[0].session_id
  let m1_enrolled = enroll_verified_chain_in_service(
    svc,
    [seat_bundles[0].cert_der, coord_ca_der, anchor.anchor_der],
    verifier,
    peer,
    "launch-seat-m1",
    now_s,
  ).unwrap()

  // Confirm certificate-derived caps include CAP_PROVIDER_RECOVER with ZERO injected bits!
  assert_true(
    (codex_enrolled.scope.capability_mask & @contracts.CAP_PROVIDER_RECOVER) !=
    0UL,
  )
  assert_true(
    (muse_enrolled.scope.capability_mask & @contracts.CAP_PROVIDER_RECOVER) !=
    0UL,
  )
  assert_eq(
    m1_enrolled.scope.capability_mask & @contracts.CAP_PROVIDER_RECOVER,
    0UL,
  )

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

  // Issue epoch-0 leases via real PoP-signed `issue_signed_recall_lease`
  let codex_lease = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-codex",
    "launch-codex-0",
    codex_der,
    codex_sid,
    codex_seed,
    "pfm",
    "pfm",
    380,
    "dlv-codex-e0",
    @pki.sha256_hex(@utf8.encode("pkt-codex-e0")),
    now_s,
    now_mono,
  )
  let muse_pre_lease = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-muse",
    "launch-muse-1",
    muse_der,
    muse_sid,
    muse_seed,
    "pfm",
    "pfm",
    381,
    "dlv-muse-pre",
    @pki.sha256_hex(@utf8.encode("pkt-muse-pre")),
    now_s,
    now_mono,
  )
  let m1_lease = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-m1",
    "launch-seat-m1",
    seat_bundles[0].cert_der,
    m1_sid,
    seat_seeds[0],
    "pfm",
    "pfm",
    382,
    "dlv-m1-e0",
    @pki.sha256_hex(@utf8.encode("pkt-m1")),
    now_s,
    now_mono,
  )

  // 2. Drive a REAL signing intent + pending/unresolved journal lifecycle through @custody
  //    backed by sealed persistent POSIX `@custody.FileJournalSink` instances (`F-01`, `RB-17`).
  let raw_custody_key = @utf8.encode("PFM_V030_CUSTODY_KEY_MATERIAL32B")
  let sim_tok = @custody.SimulatedTokenProfile::default_eddsa_sim(
    0, "pfm-sim-tok",
  )
  let custody_auth_seed = @utf8.encode("PFM_V030_CUSTODY_AUTH_SEED_32BYT")
  let custody_prov_dir = integ_mk_custody_sink_dir("custody-prov-61")
  defer integ_rm_rf(custody_prov_dir)
  let custody_prov_sink1 = @custody.FileJournalSink::open(custody_prov_dir)
  defer custody_prov_sink1.close()
  assert_true(custody_prov_sink1.is_persistent_storage())
  let custody_prov1 = @custody.KeyProvider::new_simulated_token(
    "pfm-custody-sim",
    "pfm-node-1",
    sim_tok,
    custody_prov_sink1,
    auth_seed=Some(custody_auth_seed),
  )
  custody_prov1.token_login(true)
  let custody_sched1 = @custody.IsolatedCapacityScheduler::new(2, 4, 2, 2)
  let custody_auth = @custody.ProviderImportAuthority::issue(
    "pfm-custody-sim", "bootstrap-61",
  )
  let custody_pol : @custody.KeyCustodyPolicy = {
    policy: {
      key_id: "pfm-tx-signer",
      suite: @crypto_types.Ed25519Pure,
      key_epoch: 1L,
      exportable: false,
      revoked: false,
      allowed_ops: [@crypto_types.Sign, @crypto_types.Verify],
    },
    purpose: @custody.NodeIdentitySign,
    key_version: 1,
    required_capability: @custody.AnyAuthorized,
    recovery_policy: @custody.RequireFreshRecallAfterFencing,
    exclusive_share_epoch: false,
  }
  let custody_h1 = custody_prov1.import_key_material(
    custody_auth,
    @custody.KeyImportEnvelope::seal_for_import(custody_pol, raw_custody_key),
  )
  let custody_phys_hex = custody_prov1.physical_key_id(custody_h1)
  let custody_payload = @utf8.encode("pfm-epoch0-threshold-release-payload")
  let custody_nonce : @crypto_types.NonceIdentity = {
    key_id: "pfm-tx-signer",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let custody_req : @crypto_types.RequestIdentity = {
    request_id: "custody-req-61",
    intent_digest: @custody.compute_operation_intent_digest(
      @crypto_types.Sign,
      "pfm-tx-signer",
      1L,
      Some(custody_nonce),
      custody_payload,
    ),
    key_id: "pfm-tx-signer",
    key_epoch: 1L,
  }
  // Persist the spent nonce durably on `custody_prov1` via POSIX `FileJournalSink`,
  // then close the sink to verify fail-closed refusal before reopening & restarting `custody_prov2`.
  let prov1_out = custody_prov1.execute_operation(
    custody_h1,
    custody_req,
    @crypto_types.Sign,
    custody_payload,
    @custody.SoftwareKeyUse,
    nonce=Some(custody_nonce),
    holder_epoch=0L,
    scheduler=Some(custody_sched1),
  )
  assert_true(prov1_out.payload.length() > 0)
  custody_prov_sink1.close()
  let mut custody_closed_sink_refused = false
  let closed_sink_nonce : @crypto_types.NonceIdentity = {
    key_id: "pfm-tx-signer",
    key_epoch: 1L,
    nonce_hex: "11223344556677889900aabb",
  }
  try {
    let _ = custody_prov1.execute_operation(
      custody_h1,
      {
        request_id: "custody-req-61-closed-sink",
        intent_digest: @custody.compute_operation_intent_digest(
          @crypto_types.Sign,
          "pfm-tx-signer",
          1L,
          Some(closed_sink_nonce),
          b"closed-sink-check",
        ),
        key_id: "pfm-tx-signer",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"closed-sink-check",
      @custody.SoftwareKeyUse,
      nonce=Some(closed_sink_nonce),
      holder_epoch=0L,
      scheduler=Some(custody_sched1),
    )
  } catch {
    err =>
      custody_closed_sink_refused = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(custody_closed_sink_refused)

  // Drive a real pre-dispatch Pending flush followed by a closed-sink post-dispatch failure
  // on a second POSIX `FileJournalSink`, leaving `Pending` on disk for restart promotion to `Unresolved`.
  let custody_journal_dir = integ_mk_custody_sink_dir("custody-journal-61")
  defer integ_rm_rf(custody_journal_dir)
  let custody_journal_sink1 = @custody.FileJournalSink::open(
    custody_journal_dir,
  )
  defer custody_journal_sink1.close()
  assert_true(custody_journal_sink1.is_persistent_storage())
  let custody_journal1 = @custody.CustodyJournal::new_with_seed(
    custody_auth_seed,
  )
  custody_journal1.upsert_key_meta("pfm-tx-signer", custody_phys_hex, 1L, false)
  custody_journal1.flush_to_sink(custody_journal_sink1, key_id="pfm-tx-signer")
  custody_sched1.reserve_secret_slot(custody_req.request_id)
  custody_journal1.record_pending(
    custody_req,
    @crypto_types.Sign,
    Some(custody_nonce),
    custody_phys_hex,
    0L,
    "pfm-custody-sim",
  )
  custody_journal1.flush_to_sink(
    custody_journal_sink1,
    key_id="pfm-tx-signer",
    request_id=custody_req.request_id,
  )
  // Close POSIX sink before post-dispatch outcome flush -> fail-closed Unresolved + held secret slot!
  custody_journal_sink1.close()
  let _ = custody_journal1.mark_resolved(
    custody_req.request_id,
    integ_digest32("custody-req-61-post-dispatch-out"),
  )
  let mut custody_unresolved_caught = false
  try {
    custody_journal1.flush_to_sink(
      custody_journal_sink1,
      key_id="pfm-tx-signer",
      request_id=custody_req.request_id,
    )
  } catch {
    err => {
      custody_unresolved_caught = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
      let _ = custody_journal1.mark_unresolved(
        custody_req.request_id,
        "post_outcome_persist_failed",
      )
      custody_sched1.hold_unresolved_secret_slot(custody_req.request_id)
    }
  }
  assert_true(custody_unresolved_caught)
  assert_eq(custody_journal1.unresolved_count(), 1)
  assert_eq(custody_sched1.metrics().secret_held_unresolved, 1)

  // Reopen BOTH real POSIX `FileJournalSink` instances & restart provider + journal ->
  // persisted on-disk `Pending` entry is promoted to `Unresolved` and synced to `custody_sched2`!
  let custody_prov_sink2 = @custody.FileJournalSink::open(custody_prov_dir)
  defer custody_prov_sink2.close()
  let custody_prov2 = @custody.KeyProvider::import_journal_snapshot(
    "pfm-custody-sim",
    "pfm-node-1",
    @custody.SimulatedTokenBackend(sim_tok),
    custody_prov_sink2.latest_snapshot().unwrap(),
    custody_prov_sink2,
    auth_seed=Some(custody_auth_seed),
  )
  assert_eq(
    custody_prov2.current_anchor(),
    custody_prov_sink2.read_anchor().unwrap(),
  )
  custody_prov2.token_login(true)
  let custody_journal_sink2 = @custody.FileJournalSink::open(
    custody_journal_dir,
  )
  defer custody_journal_sink2.close()
  let custody_journal2 = @custody.CustodyJournal::restore_from_sink(
    custody_journal_sink2, custody_auth_seed,
  )
  let custody_sched2 = @custody.IsolatedCapacityScheduler::new(2, 4, 2, 2)
  custody_sched2.sync_unresolved_from_journal(custody_journal2)
  assert_eq(custody_journal2.unresolved_count(), 1)
  assert_eq(custody_sched2.metrics().secret_held_unresolved, 1)
  let custody_h2 = custody_prov2.import_key_material(
    custody_auth,
    @custody.KeyImportEnvelope::seal_for_import(custody_pol, raw_custody_key),
  )

  // 3. Drive a REAL pending FROST/Ed25519 threshold session round through @sessions
  let sess_ceiling = @crypto_types.ResourceCeiling::default_v030()
  let frost_profile = @sessions.ThresholdProfile::frost_ed25519(
    "pfm-frost-2of3",
    2,
    3,
    @sessions.AllowThresholdSubset,
    sess_ceiling,
  )
  let dealt = @sessions.deal_threshold_keys(
    integ_bytes32(601),
    2,
    "pfm-coord",
    ["alice", "bob", "carol"],
    1L,
  )
  let coord_creds = dealt.coordinator_credentials()
  let sess_msg_digest = integ_digest32("pfm-session-61-msg")
  let frost_coord = @sessions.CoordinatorSession::new(
    coord_creds,
    frost_profile,
    "sess-pfm-61",
    1,
    sess_msg_digest,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let fail_next_wal_a : Ref[Bool] = { val: false }
  let store_a = @sessions.DurableJournalStore::with_sink(fn(
    _wire_bytes,
    _seq,
  ) raise @sessions.SessionError {
    if fail_next_wal_a.val {
      fail_next_wal_a.val = false
      raise @sessions.JournalPersistFailed(
        "simulated durable WAL sink failure for alice",
      )
    }
  })
  let store_b = @sessions.DurableJournalStore::new()
  let sess_nonce_a : @crypto_types.NonceIdentity = {
    key_id: creds_a.key_id(),
    key_epoch: 1L,
    nonce_hex: "aa11bb22cc33dd44ee55ff66",
  }
  let sess_nonce_b : @crypto_types.NonceIdentity = {
    key_id: creds_b.key_id(),
    key_epoch: 1L,
    nonce_hex: "11aa22bb33cc44dd55ee66ff",
  }
  let sess_prov_a = @sessions.SessionProvider::new(
    creds_a,
    [("a0", sess_nonce_a), ("a0-alias", sess_nonce_a)],
    [dealt.policy_for("alice")],
    sess_ceiling,
    store_a,
  )
  let sess_prov_b = @sessions.SessionProvider::new(
    creds_b,
    [("b0", sess_nonce_b)],
    [dealt.policy_for("bob")],
    sess_ceiling,
    store_b,
  )
  let ctx_a = frost_coord.signer_context("alice")
  let ctx_b = frost_coord.signer_context("bob")
  let signer_a = sess_prov_a.reserve("a0", ctx_a)
  let signer_b = sess_prov_b.reserve("b0", ctx_b)
  assert_eq(
    frost_coord.receive_commitment(signer_a.publish()),
    @sessions.Accepted,
  )
  assert_eq(
    frost_coord.receive_commitment(signer_b.publish()),
    @sessions.Accepted,
  )
  let r2_pkgs = frost_coord.begin_round2()
  let pkg_a = integ_find_session_pkg(r2_pkgs, "alice")
  let pkg_b = integ_find_session_pkg(r2_pkgs, "bob")
  let sess_req_a = signer_a.begin(pkg_a)
  assert_eq(signer_a.phase(), @sessions.Pending)
  // Fail WAL persistence BEFORE share disclosure -> remains Pending, ZERO share emitted!
  fail_next_wal_a.val = true
  let mut sess_wal_failed = false
  try {
    let _ = signer_a.complete(sess_req_a)
  } catch {
    @sessions.JournalPersistFailed(_) as e => {
      assert_eq(e.error_code(), @crypto_types.UnresolvedProviderOutcome)
      sess_wal_failed = true
    }
    _ => abort("expected JournalPersistFailed for alice WAL failure")
  }
  assert_true(sess_wal_failed)
  assert_eq(signer_a.phase(), @sessions.Pending)
  assert_eq(signer_a.read_share(pkg_a), None)

  // 4. Bind BOTH real @custody & @sessions pending intent digests into authenticated signed provider reservations!
  let codex_cert_b = @pki.sha256(codex_der)
  let muse_cert_b = @pki.sha256(muse_der)
  let m1_cert_b = @pki.sha256(seat_bundles[0].cert_der)
  let codex_lease_b = @pki.hex_to_bytes(codex_lease.lease_id_hex).unwrap()
  let muse_pre_lease_b = @pki.hex_to_bytes(muse_pre_lease.lease_id_hex).unwrap()
  let m1_lease_b = @pki.hex_to_bytes(m1_lease.lease_id_hex).unwrap()

  let combined_provider_intent_hex = @pki.sha256_hex(
    @utf8.encode(
      custody_req.intent_digest.to_hex() +
      "|" +
      @sessions.derive_intent_digest(pkg_a).to_hex(),
    ),
  )
  let res_create_args = integ_canonical_pair_args(
    "res-61-inflight", combined_provider_intent_hex,
  )
  let ch_res1 = svc.challenges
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
  let res1_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: codex_cert_b,
      session_id: codex_sid,
      connection_challenge: ch_res1,
      request_id: integ_bytes16(400),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(res_create_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    codex_seed,
  )
  let res_inflight = svc
    .create_signed_provider_reservation("res-61-inflight", 500L, {
      connection_id: "conn-codex",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: res1_env,
      args_cbor: res_create_args,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    })
    .unwrap()
  assert_eq(res_inflight.status, @service.ProviderReservationStatus::Reserved)
  assert_eq(res_inflight.cost_units, 500L)

  // Also create a second signed reservation `res-61-other` to test cross-reservation rejection
  let res_other_args = integ_canonical_pair_args(
    "res-61-other",
    @pki.sha256_hex(@utf8.encode("other-provider-intent")),
  )
  let ch_res2 = svc.challenges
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
  let res2_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: codex_cert_b,
      session_id: codex_sid,
      connection_challenge: ch_res2,
      request_id: integ_bytes16(402),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(res_other_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    codex_seed,
  )
  let _ = svc
    .create_signed_provider_reservation("res-61-other", 100L, {
      connection_id: "conn-codex",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: res2_env,
      args_cbor: res_other_args,
      approval_envelope: None,
      now_utc_s: now_s,
      now_mono_ms: now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    })
    .unwrap()

  // Stage Codex's in-flight write BEFORE transfer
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
  let staged_old = svc
    .admit_and_stage_request({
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
    })
    .unwrap()

  // 5. Commit certified cross-model holder transfer (epoch 0 -> 1)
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
  let ws_after_transfer = svc.load_workspace("pfm", "pfm").unwrap()
  let gen_after_transfer = ws_after_transfer.generation

  // (a) Old-holder staged write MUST be fenced with exit 3 and ZERO workspace mutation!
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

  // (b) Non-trivial SMT guard check using LIVE DreamscapeService epochs (ZERO hardcoded literals!):
  // LIVE not_revoked = true, ONLY checked_holder_epoch (ev.from_epoch=0) != live_holder_epoch (1)!
  let live_trust_epoch = svc.trust_epoch
  let live_holder_epoch = ws_after_transfer.holder_epoch
  let live_rev_epoch = svc.revocation_epoch
  let live_hw_rev_epoch = svc.high_water.revocation_epoch
  let live_fence_epoch = codex_lease.lifecycle_epoch
  assert_eq(live_holder_epoch, 1L)
  assert_false(
    @proofs.current_at_publish(
      live_trust_epoch,
      live_trust_epoch,
      ev.from_epoch,
      live_holder_epoch,
      live_rev_epoch,
      live_rev_epoch,
      live_hw_rev_epoch,
      live_fence_epoch,
      live_fence_epoch,
      gen_after_transfer,
      gen_after_transfer,
      true,
    ),
  )
  // Positive control: with checked_holder_epoch == live_holder_epoch and exact same LIVE values -> true!
  assert_true(
    @proofs.current_at_publish(
      live_trust_epoch,
      live_trust_epoch,
      live_holder_epoch,
      live_holder_epoch,
      live_rev_epoch,
      live_rev_epoch,
      live_hw_rev_epoch,
      live_fence_epoch,
      live_fence_epoch,
      gen_after_transfer,
      gen_after_transfer,
      true,
    ),
  )

  // (c) Real @service, @custody, AND @sessions nonce reservations remain pending/reserved after transfer!
  let res_after_transfer = svc
    .load_provider_reservation("res-61-inflight")
    .unwrap()
  assert_eq(
    res_after_transfer.status,
    @service.ProviderReservationStatus::Reserved,
  )
  assert_eq(res_after_transfer.cost_units, 500L)

  // @custody: automatic redispatch blocked, physical nonce reuse via reimport alias denied, stale epoch-0 reconcile fenced!
  let mut custody_redispatch_denied = false
  try {
    custody_journal2.record_pending(
      custody_req,
      @crypto_types.Sign,
      Some(custody_nonce),
      custody_phys_hex,
      0L,
      "pfm-custody-sim",
    )
  } catch {
    err =>
      custody_redispatch_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(custody_redispatch_denied)

  let alias_pol : @custody.KeyCustodyPolicy = {
    ..custody_pol,
    policy: { ..custody_pol.policy, key_id: "pfm-tx-signer-alias" },
  }
  let custody_h_alias = custody_prov2.import_key_material(
    custody_auth,
    @custody.KeyImportEnvelope::seal_for_import(alias_pol, raw_custody_key),
  )
  let upper_nonce_alias : @crypto_types.NonceIdentity = {
    key_id: "pfm-tx-signer-alias",
    key_epoch: 1L,
    nonce_hex: "AABBCCDD0011223344556677",
  }
  assert_true(
    custody_journal2.is_nonce_reserved(custody_phys_hex, upper_nonce_alias),
  )
  let mut physical_nonce_reuse_denied = false
  try {
    let _ = custody_prov2.execute_operation(
      custody_h_alias,
      {
        request_id: "custody-req-reuse-61",
        intent_digest: @custody.compute_operation_intent_digest(
          @crypto_types.Sign,
          "pfm-tx-signer-alias",
          1L,
          Some(upper_nonce_alias),
          b"reuse-attempt",
        ),
        key_id: "pfm-tx-signer-alias",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"reuse-attempt",
      @custody.SoftwareKeyUse,
      nonce=Some(upper_nonce_alias),
    )
  } catch {
    err =>
      physical_nonce_reuse_denied = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(physical_nonce_reuse_denied)

  // Unrecalled / non-positive holder-transfer epoch (0L / -1L) MUST fail closed — unforgeable ReconciliationAuthority cannot be minted without a positive holder transfer!
  let mut custody_stale_recall_fenced = false
  try {
    let unrecalled_cred = custody_journal2.issue_reconciliation_credential(
      "pfm-codex-unrecalled",
    )
    let unrecalled_transfer = custody_journal2.record_holder_transfer(-1L)
    let unrecalled_auth = unrecalled_cred.authorize_reconciliation(
      unrecalled_transfer,
      "unrecalled_attempt",
    )
    let _ = custody_journal2.reconcile_unresolved(
      custody_req.request_id,
      @custody.ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
      unrecalled_auth,
    )
  } catch {
    err =>
      custody_stale_recall_fenced = err.error_code() ==
        @crypto_types.InvalidEncoding ||
        err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(custody_stale_recall_fenced)

  // @sessions: alice's physical nonce remains Pending, re-reserving via alias fails closed, fresh provider rollback rejected!
  assert_eq(signer_a.phase(), @sessions.Pending)
  assert_eq(signer_a.read_share(pkg_a), None)
  let mut sess_alias_reuse_denied = false
  try {
    let _ = sess_prov_a.reserve("a0-alias", ctx_a)
  } catch {
    _ => sess_alias_reuse_denied = true
  }
  assert_true(sess_alias_reuse_denied)
  let mut sess_rollback_denied = false
  try {
    let _ = @sessions.SessionProvider::new(
      creds_a,
      [("a0", sess_nonce_a)],
      [dealt.policy_for("alice")],
      sess_ceiling,
      store_a,
    )
  } catch {
    @sessions.RollbackRejected(_) => sess_rollback_denied = true
    _ => abort("expected RollbackRejected on non-empty session store")
  }
  assert_true(sess_rollback_denied)

  // Independent PKI-minted reader seat M1 continues reading undisturbed after transfer!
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

  // (e) Incoming holder Muse CANNOT reconcile BEFORE obtaining a fresh epoch-1 signed recall lease (exit 5)!
  let rec_bound_args = integ_canonical_pair_args(
    "res-61-inflight",
    res_inflight.intent_digest_hex,
  )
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
      args_sha256: @pki.sha256(rec_bound_args),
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
      args_cbor: rec_bound_args,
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

  // (f) Incoming holder Muse obtains fresh epoch-1 SIGNED recall lease!
  let muse_fresh_lease = integ_issue_signed_recall_lease(
    svc,
    inst_id,
    boot_id,
    peer,
    "conn-muse",
    "launch-muse-1",
    muse_der,
    muse_sid,
    muse_seed,
    "pfm",
    "pfm",
    383,
    "dlv-muse-epoch1",
    @pki.sha256_hex(@utf8.encode("pkt-muse-epoch1")),
    now_s + 3L,
    now_mono + 3000L,
  )
  assert_eq(muse_fresh_lease.holder_epoch, 1L)
  let muse_fresh_b = @pki.hex_to_bytes(muse_fresh_lease.lease_id_hex).unwrap()

  // (d1) Trying to reconcile `res-61-other` using a request signed for `res-61-inflight` MUST BE REJECTED!
  let ch_m_wrong_id = svc.challenges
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
  let rec_wrong_id_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: muse_cert_b,
      session_id: muse_sid,
      connection_challenge: ch_m_wrong_id,
      request_id: integ_bytes16(415),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(rec_bound_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(muse_fresh_b),
      approval_sha256: None,
      share_sha256: None,
    },
    muse_seed,
  )
  match
    svc.recover_provider_reservation("res-61-other", {
      connection_id: "conn-muse",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_wrong_id_env,
      args_cbor: rec_bound_args,
      approval_envelope: None,
      now_utc_s: now_s + 3L,
      now_mono_ms: now_mono + 3000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_ID_MISMATCH")
    }
    Ok(_) => abort("RB-05 failed: signed res-A reconciled res-B!")
  }
  assert_eq(
    svc.load_provider_reservation("res-61-other").unwrap().status,
    @service.ProviderReservationStatus::Reserved,
  )

  // (d2) Trying to reconcile `res-61-inflight` with a mismatched intent_digest_hex MUST BE REJECTED!
  let rec_bad_intent_args = integ_canonical_pair_args(
    "res-61-inflight",
    @pki.sha256_hex(@utf8.encode("wrong-intent-digest")),
  )
  let ch_m_bad_intent = svc.challenges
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
  let rec_bad_intent_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: muse_cert_b,
      session_id: muse_sid,
      connection_challenge: ch_m_bad_intent,
      request_id: integ_bytes16(416),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(rec_bad_intent_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(muse_fresh_b),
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
      envelope: rec_bad_intent_env,
      args_cbor: rec_bad_intent_args,
      approval_envelope: None,
      now_utc_s: now_s + 3L,
      now_mono_ms: now_mono + 3000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RESERVATION_INTENT_MISMATCH")
    }
    Ok(_) => abort("RB-05 failed: wrong intent digest reconciled reservation!")
  }

  // (f) Exact signed reservation recovery succeeds in @service -> then resolves @custody & @sessions cleanly!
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
      args_sha256: @pki.sha256(rec_bound_args),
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
      args_cbor: rec_bound_args,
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

  // Replaying recovery of already-Reconciled reservation MUST fail closed (UPDATE ... WHERE status='reserved')!
  let ch_m_dup = svc.challenges
    .issue(
      peer,
      inst_id,
      boot_id,
      "conn-muse",
      @service.WIRE_PROFILE_NATIVE_V2,
      now_s + 4L,
      now_mono + 4000L,
      60L,
    )
    .unwrap()
    .challenge_bytes
  let rec_dup_env = integ_sign_req(
    {
      instance_id: inst_id,
      cert_der_sha256: muse_cert_b,
      session_id: muse_sid,
      connection_challenge: ch_m_dup,
      request_id: integ_bytes16(417),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: @service.TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: @pki.sha256(rec_bound_args),
      expires_utc_s: now_s + 60L,
      lease_id: Some(muse_fresh_b),
      approval_sha256: None,
      share_sha256: None,
    },
    muse_seed,
  )
  assert_true(
    svc.recover_provider_reservation("res-61-inflight", {
      connection_id: "conn-muse",
      peer,
      profile_id: @service.WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_dup_env,
      args_cbor: rec_bound_args,
      approval_envelope: None,
      now_utc_s: now_s + 4L,
      now_mono_ms: now_mono + 4000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: @service.WriteBoundaryFault::NoFault,
    })
    is Err(_),
  )

  // Reconcile @custody with fresh epoch-1 recall authority (persists to POSIX FileJournalSink,
  // frees secret slot, preserves spent nonce!)
  let custody_op_cred = custody_journal2.issue_reconciliation_credential(
    "pfm-muse",
  )
  let custody_transfer = custody_journal2.record_holder_transfer(
    muse_fresh_lease.holder_epoch,
  )
  let custody_rec_auth = custody_op_cred.authorize_reconciliation(
    custody_transfer,
    "reconciled_after_epoch1_signed_recall",
  )
  let custody_reconciled = custody_journal2.reconcile_unresolved(
    custody_req.request_id,
    @custody.ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
    custody_rec_auth,
  )
  custody_journal2.flush_to_sink(
    custody_journal_sink2,
    key_id="pfm-tx-signer",
    request_id=custody_req.request_id,
  )
  custody_sched2.release_unresolved_secret_slot(custody_req.request_id)
  assert_eq(
    custody_reconciled.outcome,
    @crypto_types.Rejected(@crypto_types.UnresolvedProviderOutcome),
  )
  assert_eq(custody_journal2.unresolved_count(), 0)
  assert_eq(custody_sched2.metrics().secret_held_unresolved, 0)
  assert_eq(custody_sched2.metrics().secret_available, 2)
  assert_true(custody_journal2.is_nonce_reserved(custody_phys_hex, custody_nonce))

  // After reconciliation, fresh nonce succeeds at holder_epoch=1 while spent custody_nonce stays permanently reserved!
  let custody_fresh_nonce : @crypto_types.NonceIdentity = {
    key_id: "pfm-tx-signer",
    key_epoch: 1L,
    nonce_hex: "ffeeddcc9988776655443322",
  }
  let custody_fresh_payload = @utf8.encode("pfm-epoch1-post-reconcile-payload")
  let custody_fresh_req : @crypto_types.RequestIdentity = {
    request_id: "custody-req-61-epoch1",
    intent_digest: @custody.compute_operation_intent_digest(
      @crypto_types.Sign,
      "pfm-tx-signer",
      1L,
      Some(custody_fresh_nonce),
      custody_fresh_payload,
    ),
    key_id: "pfm-tx-signer",
    key_epoch: 1L,
  }
  let post_rec_out = custody_prov2.execute_operation(
    custody_h2,
    custody_fresh_req,
    @crypto_types.Sign,
    custody_fresh_payload,
    @custody.SoftwareKeyUse,
    nonce=Some(custody_fresh_nonce),
    holder_epoch=1L,
    scheduler=Some(custody_sched2),
  )
  assert_true(post_rec_out.payload.length() > 0)
  let mut spent_nonce_still_blocked = false
  try {
    let _ = custody_prov2.execute_operation(
      custody_h2,
      {
        request_id: "custody-req-61-spent-retry",
        intent_digest: @custody.compute_operation_intent_digest(
          @crypto_types.Sign,
          "pfm-tx-signer",
          1L,
          Some(custody_nonce),
          b"spent-retry",
        ),
        key_id: "pfm-tx-signer",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"spent-retry",
      @custody.SoftwareKeyUse,
      nonce=Some(custody_nonce),
      holder_epoch=1L,
      scheduler=Some(custody_sched2),
    )
  } catch {
    err =>
      spent_nonce_still_blocked = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(spent_nonce_still_blocked)

  // Recover & finalize @sessions pending FROST/Ed25519 round from durable WAL store!
  let sess_prov_a_rec = @sessions.SessionProvider::restore_latest(
    creds_a, store_a,
  )
  let signer_a_rec = sess_prov_a_rec.recover_signer("a0-alias", ctx_a)
  match signer_a_rec.reconcile_after_crash() {
    @sessions.ResumePending(resumed_req) =>
      assert_eq(resumed_req.envelope().package_id, pkg_a.package_id)
    _ => abort("expected ResumePending for alice after WAL recovery")
  }
  let out_a = signer_a_rec.finish_or_recover_share()
  assert_false(out_a.idempotent_replay)
  assert_eq(signer_a_rec.phase(), @sessions.Spent)
  let req_b = signer_b.begin(pkg_b)
  let out_b = signer_b.complete(req_b)
  assert_eq(frost_coord.receive_share(out_a.receipt), @sessions.Accepted)
  assert_eq(frost_coord.receive_share(out_b.receipt), @sessions.Accepted)
  let final_sig = frost_coord.try_finalize()
  assert_eq(final_sig.participating_signers.length(), 2)
  @sessions.ed25519_verify_strict(
    dealt.group_keys().group_public_key(),
    sess_msg_digest.to_bytes(),
    final_sig.signature_bytes,
  )
}

///|
test "Task 6.2 integrated (RB-04/RB-06): real PKI verified chains -> TenantStore leased/holder writes, physical mount-loss SSD fallback, cross-tenant isolation & on-disk 4-workspace cutover" {
  // 1. Bootstrap real PKI hierarchy with canonical 16-byte (32-hex) instance_id!
  let owner = @pki.CallerIdentity::Owner("uid:1000:owner")
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "integ-task62-vault",
    integ_bytes32(700),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(701)).unwrap()
  let policy : @pki.OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = integ_bytes16(62)
  let inst_hex = @pki.bytes_to_hex(inst_id)
  assert_eq(inst_hex.length(), @contracts.INSTANCE_ID_HEX_LEN)
  let t0 = 1_796_000_000L
  let now_s = t0 + 30L
  let trust_store = @pki.TrustStore::new()
  let anchor = trust_store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      integ_bytes16(66),
      integ_bytes16(67),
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

  // Mint Tenant-Alpha CA, Tenant-Beta CA, and Default-Tenant CA (for on-disk cutover X.509 test)
  let tenant_all_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP
  let alpha_ca_h = vault
    .create_or_resume(owner, "tenant-alpha-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let alpha_ca_rules = @pki.sort_cap_rules_canonical([
    {
      tenant: Some("tenant-alpha"),
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: tenant_all_mask,
    },
    {
      tenant: Some("tenant-alpha"),
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: tenant_all_mask,
    },
  ]).unwrap()
  let alpha_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(710),
      subject_id: integ_bytes16(711),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: alpha_ca_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + @pki.MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("tenant-alpha"),
        namespace_str: Some("tenant:tenant-alpha/*"),
        session_id: None,
        quotas: integ_tenant_quotas(),
        rules: alpha_ca_rules,
      },
      permitted_uri_hosts: [
        @pki.format_uri_host(inst_hex, Some("tenant-alpha")),
      ],
    },
  )
  let alpha_ca_cert = @pki.parse_dreamscape_cert(alpha_ca_der).unwrap()

  let beta_ca_h = vault
    .create_or_resume(owner, "tenant-beta-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let beta_ca_rules = @pki.sort_cap_rules_canonical([
    {
      tenant: Some("tenant-beta"),
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: tenant_all_mask,
    },
    {
      tenant: Some("tenant-beta"),
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: tenant_all_mask,
    },
  ]).unwrap()
  let beta_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(712),
      subject_id: integ_bytes16(713),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: beta_ca_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + @pki.MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("tenant-beta"),
        namespace_str: Some("tenant:tenant-beta/*"),
        session_id: None,
        quotas: integ_tenant_quotas(),
        rules: beta_ca_rules,
      },
      permitted_uri_hosts: [@pki.format_uri_host(inst_hex, Some("tenant-beta"))],
    },
  )
  let beta_ca_cert = @pki.parse_dreamscape_cert(beta_ca_der).unwrap()

  let def_ca_h = vault
    .create_or_resume(owner, "tenant-default-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let def_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(714),
      subject_id: integ_bytes16(715),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: def_ca_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + @pki.MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some(@migration.DEFAULT_TENANT_ID),
        namespace_str: Some("tenant:default/*"),
        session_id: None,
        quotas: integ_tenant_quotas(),
        rules: [
          {
            tenant: Some(@migration.DEFAULT_TENANT_ID),
            workspace: None,
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: tenant_all_mask,
          },
        ],
      },
      permitted_uri_hosts: [
        @pki.format_uri_host(inst_hex, Some(@migration.DEFAULT_TENANT_ID)),
      ],
    },
  )
  let def_ca_cert = @pki.parse_dreamscape_cert(def_ca_der).unwrap()

  // Mint real X.509 session leaves: alpha_writer, alpha_non_holder, 10 alpha readers, beta_reader, default_pfm_leaf
  let writer_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
    @pki.PKI_CAP_FLUSH_WRITE
  let aw_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(720)).unwrap()
  let aw_sid = integ_bytes16(721)
  let aw_der = integ_mint_cert(
    owner,
    vault,
    alpha_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(722),
      subject_id: aw_sid,
      issuer_cn: alpha_ca_cert.subject_cn,
      issuer_ski: alpha_ca_cert.ski,
      subject_public_key: aw_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-alpha"),
        namespace_str: Some("tenant:tenant-alpha/ws-kg"),
        session_id: Some(aw_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-alpha"),
            workspace: Some("ws-kg"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: writer_mask,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let nh_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(723)).unwrap()
  let nh_sid = integ_bytes16(724)
  let nh_der = integ_mint_cert(
    owner,
    vault,
    alpha_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(725),
      subject_id: nh_sid,
      issuer_cn: alpha_ca_cert.subject_cn,
      issuer_ski: alpha_ca_cert.ski,
      subject_public_key: nh_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-alpha"),
        namespace_str: Some("tenant:tenant-alpha/ws-kg"),
        session_id: Some(nh_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-alpha"),
            workspace: Some("ws-kg"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: writer_mask,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let br_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(726)).unwrap()
  let br_sid = integ_bytes16(727)
  let br_der = integ_mint_cert(
    owner,
    vault,
    beta_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(728),
      subject_id: br_sid,
      issuer_cn: beta_ca_cert.subject_cn,
      issuer_ski: beta_ca_cert.ski,
      subject_public_key: br_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-beta"),
        namespace_str: Some("tenant:tenant-beta/ws-iso"),
        session_id: Some(br_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-beta"),
            workspace: Some("ws-iso"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let def_leaf_seed = integ_bytes32(729)
  let def_leaf_pk = @pki.ed25519_public_key_from_seed(def_leaf_seed).unwrap()
  let def_leaf_sid = integ_bytes16(730)
  let def_leaf_der = integ_mint_cert(
    owner,
    vault,
    def_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(731),
      subject_id: def_leaf_sid,
      issuer_cn: def_ca_cert.subject_cn,
      issuer_ski: def_ca_cert.ski,
      subject_public_key: def_leaf_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some(@migration.DEFAULT_TENANT_ID),
        namespace_str: Some("tenant:default/pfm"),
        session_id: Some(def_leaf_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some(@migration.DEFAULT_TENANT_ID),
            workspace: Some("pfm"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: writer_mask,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  // Mint 10 real X.509 reader leaves (5 for Gen-1, 5 for Gen-2 post-mount-loss)
  let reader_ders : Array[Bytes] = []
  let reader_sids : Array[Bytes] = []
  for i = 0; i < 10; i = i + 1 {
    let r_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(740 + i)).unwrap()
    let r_sid = integ_bytes16(760 + i)
    reader_sids.push(r_sid)
    let r_der = integ_mint_cert(
      owner,
      vault,
      alpha_ca_h,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      {
        serial: integ_bytes16(780 + i),
        subject_id: r_sid,
        issuer_cn: alpha_ca_cert.subject_cn,
        issuer_ski: alpha_ca_cert.ski,
        subject_public_key: r_pk,
        not_before_s: t0,
        not_after_s: t0 + 900L,
        capabilities: {
          role: @pki.PkiRole::Session,
          instance_id: inst_id,
          tenant: Some("tenant-alpha"),
          namespace_str: Some("tenant:tenant-alpha/ws-kg"),
          session_id: Some(r_sid),
          quotas: integ_seat_quotas(),
          rules: [
            {
              tenant: Some("tenant-alpha"),
              workspace: Some("ws-kg"),
              kind: @pki.ResourceKind::Workspace,
              resource_id: None,
              mask: @pki.PFM_READER_PROFILE_MASK,
            },
          ],
        },
        permitted_uri_hosts: [],
      },
    )
    reader_ders.push(r_der)
  }

  // Lock vault; verify ALL chains via `@pki.verify_certificate_chain` and project via `tenant_caller_from_verified_pki`!
  vault.lock()
  let verifier = trust_store.to_verifier_context().unwrap()
  let anchors = verifier.pinned_anchors
  let master_v = @pki.verify_certificate_chain(
    [anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Master),
  ).unwrap()
  let alpha_ca_v = @pki.verify_certificate_chain(
    [alpha_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Tenant),
  ).unwrap()
  let beta_ca_v = @pki.verify_certificate_chain(
    [beta_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Tenant),
  ).unwrap()
  let aw_v = @pki.verify_certificate_chain(
    [aw_der, alpha_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let nh_v = @pki.verify_certificate_chain(
    [nh_der, alpha_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let br_v = @pki.verify_certificate_chain(
    [br_der, beta_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()

  let master_mount_alpha = tenant_caller_from_verified_pki(
    master_v,
    "tenant-alpha",
    None,
    @pki.ResourceKind::Tenant,
    0,
    "launch-master-mount-alpha",
  ).unwrap()
  let master_mount_beta = tenant_caller_from_verified_pki(
    master_v,
    "tenant-beta",
    None,
    @pki.ResourceKind::Tenant,
    0,
    "launch-master-mount-beta",
  ).unwrap()
  let prov_alpha = tenant_caller_from_verified_pki(
    alpha_ca_v,
    "tenant-alpha",
    None,
    @pki.ResourceKind::Tenant,
    1001,
    "launch-prov-alpha",
  ).unwrap()
  let prov_beta = tenant_caller_from_verified_pki(
    beta_ca_v,
    "tenant-beta",
    None,
    @pki.ResourceKind::Tenant,
    1002,
    "launch-prov-beta",
  ).unwrap()
  let alpha_writer = tenant_caller_from_verified_pki(
    aw_v,
    "tenant-alpha",
    Some("ws-kg"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-alpha-writer",
  ).unwrap()
  let alpha_non_holder = tenant_caller_from_verified_pki(
    nh_v,
    "tenant-alpha",
    Some("ws-kg"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-alpha-non-holder",
  ).unwrap()
  let beta_reader = tenant_caller_from_verified_pki(
    br_v,
    "tenant-beta",
    Some("ws-iso"),
    @pki.ResourceKind::Workspace,
    1002,
    "launch-beta-reader",
  ).unwrap()

  // Confirm canonical 32-hex instance_id, canonical `tenant:<t>/<w>` namespace, and certified session_id (`N-2`)!
  assert_eq(alpha_writer.scope.instance_id_hex, inst_hex)
  assert_eq(alpha_writer.scope.namespace_prefix, "tenant:tenant-alpha/ws-kg")
  assert_eq(alpha_writer.session_id, @pki.bytes_to_hex(aw_sid))
  assert_eq(alpha_non_holder.session_id, @pki.bytes_to_hex(nh_sid))
  assert_eq(beta_reader.session_id, @pki.bytes_to_hex(br_sid))
  assert_eq(prov_alpha.scope.namespace_prefix, "tenant:tenant-alpha/*")
  assert_eq(prov_alpha.session_id, "ca:" + alpha_ca_v.leaf.der_sha256_hex)

  // 2. Open TenantStore with canonical 32-hex `inst_hex` and register provisioned mount (`RB-15`)
  let base = integ_mk_tmp_dir("task62")
  defer integ_rm_rf(base)
  let state_dir = @ramdisk.path_join(base, "ssd_state")
  let mount_alpha_dir = @ramdisk.path_join(base, "mounts/tenant-alpha")
  let mount_beta_dir = @ramdisk.path_join(base, "mounts/tenant-beta")
  ignore(@ramdisk.mkdir_p(state_dir, mode=0o700))
  ignore(@ramdisk.mkdir_p(mount_alpha_dir, mode=0o700))
  ignore(@ramdisk.mkdir_p(mount_beta_dir, mode=0o700))

  let store = @tenant_store.TenantStore::open(state_dir, inst_hex).unwrap()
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
    max_bytes: prov_alpha.scope.limits.max_bytes,
    max_inodes: prov_alpha.scope.limits.max_inodes,
  }
  let shared_dev_slot_beta : @tenant_store.TenantMountRegistration = {
    tenant_id: "tenant-beta",
    mount_path: mount_beta_dir,
    expected_dev_id: stat_beta.dev_id,
    expected_mnt_id: mnt_id_beta,
    expected_fs_magic: stat_beta.fs_magic,
    require_noswap: false,
    require_tmpfs: false,
    registered_uid: 1002,
    max_bytes: prov_beta.scope.limits.max_bytes,
    max_inodes: prov_beta.scope.limits.max_inodes,
  }
  let healthy_probe_alpha : @tenant_store.MountTelemetryProbe = {
    stat_override: Some({
      total_bytes: prov_alpha.scope.limits.max_bytes,
      free_bytes: prov_alpha.scope.limits.max_bytes - 7_108_864L,
      used_bytes: 7_108_864L,
      total_inodes: prov_alpha.scope.limits.max_inodes,
      free_inodes: prov_alpha.scope.limits.max_inodes - 196L,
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
      total_bytes: prov_beta.scope.limits.max_bytes,
      free_bytes: prov_beta.scope.limits.max_bytes - 7_108_864L,
      used_bytes: 7_108_864L,
      total_inodes: prov_beta.scope.limits.max_inodes,
      free_inodes: prov_beta.scope.limits.max_inodes - 196L,
      used_inodes: 196L,
      fs_magic: stat_beta.fs_magic,
      dev_id: stat_beta.dev_id,
      is_tmpfs: true,
    }),
    mnt_id_override: Some(mnt_id_beta),
    noswap_override: Some(true),
    force_missing: false,
  }

  // Register tenant-alpha's disjoint provisioned mount with MasterCa (`CAP_MOUNT_REGISTER`, `RB-15`)!
  let _ = match
    store.register_provisioned_mount(
      master_mount_alpha,
      slot_alpha,
      now_s,
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(reg) => reg
    Err(e) =>
      abort("register_provisioned_mount alpha failed: " + e.code + " " + e.message)
  }

  // Cross-tenant mount exclusivity (`RB-15`): registering tenant-beta on tenant-alpha's (dev_id, mnt_id) MUST fail!
  match
    store.register_provisioned_mount(
      master_mount_beta,
      shared_dev_slot_beta,
      now_s,
      mount_probe=healthy_probe_beta,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_DEV_MNT_ALREADY_BOUND")
    }
    Ok(_) =>
      abort("RB-15 failed: tenant-beta registered tenant-alpha mount device!")
  }

  let bs_alpha = match
    store.bootstrap_tenant_workspace(
      prov_alpha,
      {
        intent_id: "bs-alpha-62",
        tenant_id: "tenant-alpha",
        workspace_id: "ws-kg",
        registered_uid: 1001,
        initial_holder_id: "coord-alpha",
        initial_holder_spki_sha256: alpha_writer.spki_sha256,
        tenant_limits: prov_alpha.scope.limits,
        mount_slot: Some(slot_alpha),
        ssd_only: false,
        origin_dir: None,
        now_utc_s: now_s,
      },
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(r) => r
    Err(e) => abort("bootstrap alpha failed: " + e.code + " " + e.message)
  }

  // Open canonical TenantLeaseBroker strictly at `store.canonical_broker_db_path("tenant-alpha")` (`N-1`)!
  let alpha_broker_path = store.canonical_broker_db_path("tenant-alpha").unwrap()
  let alpha_broker = @tenant_store.TenantLeaseBroker::open(
    alpha_broker_path,
    inst_hex,
    "tenant-alpha",
    @service.os_boot_id(),
  ).unwrap()
  defer alpha_broker.close()

  // Cross-tenant bootstrap on unprovisioned/shared-dev mount slot MUST fail!
  match
    store.bootstrap_tenant_workspace(
      prov_beta,
      {
        intent_id: "bs-beta-shared-dev-denied",
        tenant_id: "tenant-beta",
        workspace_id: "ws-iso",
        registered_uid: 1002,
        initial_holder_id: "coord-beta",
        initial_holder_spki_sha256: beta_reader.spki_sha256,
        tenant_limits: prov_beta.scope.limits,
        mount_slot: Some(shared_dev_slot_beta),
        ssd_only: false,
        origin_dir: None,
        now_utc_s: now_s,
      },
      mount_probe=healthy_probe_beta,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("RB-15 failed: tenant-beta shared tenant-alpha mount device!")
  }

  // Bootstrap tenant-beta in isolated SSD-only mode with its own verified PKI Tenant CA
  match
    store.bootstrap_tenant_workspace(
      prov_beta,
      {
        intent_id: "bs-beta-62",
        tenant_id: "tenant-beta",
        workspace_id: "ws-iso",
        registered_uid: 1002,
        initial_holder_id: "coord-beta",
        initial_holder_spki_sha256: beta_reader.spki_sha256,
        tenant_limits: prov_beta.scope.limits,
        mount_slot: None,
        ssd_only: true,
        origin_dir: None,
        now_utc_s: now_s,
      },
    ) {
    Ok(_) => ()
    Err(e) => abort("bootstrap beta failed: " + e.code + " " + e.message)
  }

  // 3. RB-06 write guards: unleased writer DENIED (exit 5), non-holder writer DENIED (exit 3), wrong epoch DENIED (exit 3)!
  match
    store.kg_ingest_hydrate(
      alpha_writer,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 40, "gen1-unleased"),
      alpha_writer.session_id,
      now_s + 1L,
      {
        broker: alpha_broker,
        lease_id: "nonexistent-lease",
        expected_holder_epoch: 0L,
        observed_turns: 0L,
        observed_tokens: 0L,
      },
      mount_probe=healthy_probe_alpha,
    ) {
    Err(e) => assert_eq(e.exit_code(), 5)
    Ok(_) => abort("RB-06 failed: unleased writer ingested KG!")
  }

  let nh_lease_ctx = integ_issue_tenant_lease(
    alpha_broker,
    alpha_non_holder,
    "ws-kg",
    1001,
    prov_alpha.scope.limits,
    bs_alpha.authority_generation,
    (now_s + 1L) * 1000L,
    0L,
    0L,
    0L,
  )
  match
    store.kg_ingest_hydrate(
      alpha_non_holder,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 40, "gen1-nonholder"),
      alpha_non_holder.session_id,
      now_s + 2L,
      nh_lease_ctx,
      mount_probe=healthy_probe_alpha,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("RB-06 failed: non-holder writer ingested KG!")
  }

  let writer_lease_ctx = integ_issue_tenant_lease(
    alpha_broker,
    alpha_writer,
    "ws-kg",
    1001,
    prov_alpha.scope.limits,
    bs_alpha.authority_generation,
    (now_s + 2L) * 1000L,
    0L,
    0L,
    0L,
  )
  match
    store.kg_ingest_hydrate(
      alpha_writer,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 40, "gen1-wrongepoch"),
      alpha_writer.session_id,
      now_s + 3L,
      { ..writer_lease_ctx, expected_holder_epoch: 1L },
      mount_probe=healthy_probe_alpha,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("RB-06 failed: wrong holder_epoch ingested KG!")
  }

  // 4. Publish Gen 1 (40 nodes) with REAL verified leaf lease & holder epoch 0!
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
      alpha_writer.session_id,
      now_s + 4L,
      writer_lease_ctx,
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(r) => r
    Err(e) => abort("ing1 failed: " + e.code + " " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_eq(ing1.storage_origin, @ramdisk.StorageOrigin::RamTmpfsProjection)

  // 5. Pin 5 concurrent real PKI-verified readers on Gen 1 BEFORE publishing Gen 2
  let gen1_readers : Array[@tenant_store.PinnedKgReader] = []
  for i = 0; i < 5; i = i + 1 {
    let rv = @pki.verify_certificate_chain(
      [reader_ders[i], alpha_ca_der, anchor.anchor_der],
      anchors,
      now_s + 5L,
      t0 + 10L,
      expected_target_role=Some(@pki.PkiRole::Session),
    ).unwrap()
    let r_caller = tenant_caller_from_verified_pki(
      rv,
      "tenant-alpha",
      Some("ws-kg"),
      @pki.ResourceKind::Workspace,
      1001,
      "launch-alpha-r1-" + i.to_string(),
    ).unwrap()
    assert_eq(r_caller.session_id, @pki.bytes_to_hex(reader_sids[i]))
    let r = store
      .pin_kg_reader(
        r_caller,
        "tenant-alpha",
        "ws-kg",
        r_caller.session_id,
        (now_s + 5L) * 1000L,
        mount_probe=healthy_probe_alpha,
      )
      .unwrap()
    assert_eq(r.generation(), 1L)
    assert_eq(r.graph_digest(), ing1.graph_digest)
    gen1_readers.push(r)
  }
  assert_eq(store.pinned_reader_count_for("tenant-alpha", "ws-kg", 1L), 5)

  // 6. Concurrently publish Gen 2 (80 nodes) while all 5 Gen 1 readers stay pinned!
  let (pub2_ok, pub2_gen) = @proofs.publish_generation(
    1L, 2L, true, true, true, true, true,
  )
  assert_true(pub2_ok)
  assert_eq(pub2_gen, 2L)
  let h_after_ing1 = store
    .query_handoff(alpha_writer, "tenant-alpha", "ws-kg", (now_s + 5L) * 1000L)
    .unwrap()
  let writer_lease_gen2 = integ_issue_tenant_lease(
    alpha_broker,
    alpha_writer,
    "ws-kg",
    1001,
    prov_alpha.scope.limits,
    h_after_ing1.authority_generation,
    (now_s + 5L) * 1000L,
    0L,
    1L,
    100L,
  )
  let ing2 = match
    store.kg_ingest_hydrate(
      alpha_writer,
      "tenant-alpha",
      "ws-kg",
      integ_build_kg_fixture("ws-kg", 80, "gen2"),
      alpha_writer.session_id,
      now_s + 6L,
      writer_lease_gen2,
      mount_probe=healthy_probe_alpha,
    ) {
    Ok(r) => r
    Err(e) => abort("ing2 failed: " + e.code + " " + e.message)
  }
  assert_eq(ing2.generation, 2L)
  assert_true(ing2.graph_digest != ing1.graph_digest)

  // 7. REAL physical mount loss: verify hydrated tmpfs files exist, then DELETE mount_alpha_dir on disk!
  match ing2.ram_rel_path {
    Some(rel) =>
      assert_true(
        @ramdisk.path_exists(@ramdisk.path_join(mount_alpha_dir, rel)),
      )
    None => abort("expected hydrated Gen-2 tmpfs projection file on disk")
  }
  assert_true(@ramdisk.path_exists(mount_alpha_dir))
  integ_rm_rf(mount_alpha_dir)
  assert_false(@ramdisk.path_exists(mount_alpha_dir))

  let gen2_ssd_readers : Array[@tenant_store.PinnedKgReader] = []
  for i = 5; i < 10; i = i + 1 {
    let rv = @pki.verify_certificate_chain(
      [reader_ders[i], alpha_ca_der, anchor.anchor_der],
      anchors,
      now_s + 7L,
      t0 + 10L,
      expected_target_role=Some(@pki.PkiRole::Session),
    ).unwrap()
    let r_caller = tenant_caller_from_verified_pki(
      rv,
      "tenant-alpha",
      Some("ws-kg"),
      @pki.ResourceKind::Workspace,
      1001,
      "launch-alpha-r2-" + i.to_string(),
    ).unwrap()
    assert_eq(r_caller.session_id, @pki.bytes_to_hex(reader_sids[i]))
    let r = store
      .pin_kg_reader(
        r_caller,
        "tenant-alpha",
        "ws-kg",
        r_caller.session_id,
        (now_s + 7L) * 1000L,
        mount_probe=lost_mount_probe,
      )
      .unwrap()
    assert_eq(r.generation(), 2L)
    assert_eq(r.graph_digest(), ing2.graph_digest)
    assert_eq(
      r.storage_origin(),
      @ramdisk.StorageOrigin::SsdAuthoritativeFallback,
    )
    gen2_ssd_readers.push(r)
  }

  // Verify ZERO mixed generations across ALL 10 concurrent readers after physical tmpfs deletion!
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

  // Cross-tenant isolation: verified PKI tenant-beta reader DENIED reading tenant-alpha (exit 3)!
  match
    store.pin_kg_reader(
      beta_reader,
      "tenant-alpha",
      "ws-kg",
      beta_reader.session_id,
      (now_s + 8L) * 1000L,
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

  // 8. REAL on-disk `@migration.execute_filesystem_shadow_cutover` + reopen persistence + legacy refusal!
  let legacy_dir = @ramdisk.path_join(base, "legacy_v020")
  integ_populate_legacy_v020_on_disk(legacy_dir)
  assert_eq(
    @migration.read_active_format_mode_from_disk(legacy_dir),
    @migration.AuthorityFormatMode::V020Active,
  )

  let fs_receipt = @migration.execute_filesystem_shadow_cutover(
    legacy_dir,
    inst_hex,
    "uid:1000:owner",
    [],
    fault_point=@migration.MigrationFaultPoint::NoFault,
  ).unwrap()
  assert_eq(fs_receipt.active_mode, @migration.AuthorityFormatMode::V030Active)
  assert_eq(fs_receipt.workspaces.length(), 4)
  assert_eq(fs_receipt.excluded_legacy_secret_files_detected.length(), 4)

  // Verify on-disk persistence across reopen & SHA-256 parity & exclusion of legacy secrets!
  assert_eq(
    @migration.read_active_format_mode_from_disk(legacy_dir),
    @migration.AuthorityFormatMode::V030Active,
  )
  assert_eq(
    @migration.read_active_format_mode_from_disk_strict(legacy_dir).unwrap(),
    @migration.AuthorityFormatMode::V030Active,
  )
  let rec_disk = @migration.recover_filesystem_cutover(legacy_dir).unwrap()
  assert_eq(rec_disk.active_mode, @migration.AuthorityFormatMode::V030Active)
  assert_true(rec_disk.cutover_complete)
  assert_eq(rec_disk.verified_workspace_count, 4)
  assert_eq(
    @ramdisk.sha256_file_hex(
      legacy_dir + "/tenants/default/workspaces/pfm/authority.sqlite",
    ).unwrap(),
    @ramdisk.sha256_file_hex(legacy_dir + "/workspaces/pfm/authority.sqlite").unwrap(),
  )
  assert_false(@ramdisk.path_exists(legacy_dir + "/tenants/default/signing.key"))
  assert_false(@ramdisk.path_exists(legacy_dir + "/tenants/default/broker.key"))

  // Post-cutover on-disk gate refuses legacy HMAC (exit 3) and legacy lease (exit 5),
  // while admitting a REAL verified X.509 session leaf with PureEdDSA PoP!
  let empty_rev : Map[String, Bool] = Map([])
  match
    @migration.admit_mutation_on_disk(
      legacy_dir,
      verifier,
      empty_rev,
      @migration.MutationCredential::LegacyHmacOwnerAck(
        "nonce-legacy-62",
        @migration.sha256_hex("legacy-hmac-deadbeef"),
        "context_pin",
      ),
      @migration.DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      (now_s + 9L) * 1000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("on-disk legacy HMAC MUST be refused post-cutover!")
  }
  match
    @migration.admit_mutation_on_disk(
      legacy_dir,
      verifier,
      empty_rev,
      @migration.MutationCredential::LegacyV02Lease(
        "legacy-lease-62",
        "pfm",
        "seat-m1",
      ),
      @migration.DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      (now_s + 9L) * 1000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 5)
    Ok(_) => abort("on-disk legacy lease MUST be refused post-cutover!")
  }

  let (pop_payload, pop_sig) = @migration.sign_mutation_pop_with_seed(
    def_leaf_seed,
    @migration.DEFAULT_TENANT_ID,
    "pfm",
    "flush",
    "disk-integ-req-62",
  ).unwrap()
  let admitted_v = @migration.admit_mutation_on_disk(
    legacy_dir,
    verifier,
    empty_rev,
    @migration.MutationCredential::X509VerifiedLeaf(
      [def_leaf_der, def_ca_der, anchor.anchor_der],
      pop_payload,
      pop_sig,
      None,
    ),
    @migration.DEFAULT_TENANT_ID,
    "pfm",
    "flush",
    @contracts.CAP_FLUSH,
    (now_s + 9L) * 1000L,
  ).unwrap()
  assert_eq(admitted_v.leaf.der_sha256_hex, @pki.sha256_hex(def_leaf_der))
}

///|
test "N-2 integrated: certified X.509 session_id prevents session-string forgery from bypassing per-session pinned generation ceiling" {
  // 1. Bootstrap real Master CA + Tenant CA (`tenant-n2`) + writer + 2 distinct reader leaves
  let owner = @pki.CallerIdentity::Owner("uid:1000:owner")
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "integ-n2-vault",
    integ_bytes32(900),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(901)).unwrap()
  let policy : @pki.OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = integ_bytes16(91)
  let inst_hex = @pki.bytes_to_hex(inst_id)
  let t0 = 1_796_000_000L
  let now_s = t0 + 30L
  let trust_store = @pki.TrustStore::new()
  let anchor = trust_store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      integ_bytes16(92),
      integ_bytes16(93),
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

  let tenant_mask = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP
  let n2_ca_h = vault
    .create_or_resume(owner, "tenant-n2-ca", @pki.KeyRole::Coordinator)
    .unwrap()
  let n2_ca_rules = @pki.sort_cap_rules_canonical([
    {
      tenant: Some("tenant-n2"),
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: tenant_mask,
    },
    {
      tenant: Some("tenant-n2"),
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: tenant_mask,
    },
  ]).unwrap()
  let n2_ca_der = integ_mint_cert(
    owner,
    vault,
    master_h,
    @pki.SignerPurpose::MasterIssueSubCa,
    {
      serial: integ_bytes16(910),
      subject_id: integ_bytes16(911),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: n2_ca_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + @pki.MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("tenant-n2"),
        namespace_str: Some("tenant:tenant-n2/*"),
        session_id: None,
        quotas: integ_tenant_quotas(),
        rules: n2_ca_rules,
      },
      permitted_uri_hosts: [@pki.format_uri_host(inst_hex, Some("tenant-n2"))],
    },
  )
  let n2_ca_cert = @pki.parse_dreamscape_cert(n2_ca_der).unwrap()

  let writer_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(920)).unwrap()
  let writer_sid = integ_bytes16(921)
  let writer_der = integ_mint_cert(
    owner,
    vault,
    n2_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(922),
      subject_id: writer_sid,
      issuer_cn: n2_ca_cert.subject_cn,
      issuer_ski: n2_ca_cert.ski,
      subject_public_key: writer_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-n2"),
        namespace_str: Some("tenant:tenant-n2/ws-n2"),
        session_id: Some(writer_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-n2"),
            workspace: Some("ws-n2"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK |
              @pki.COORDINATOR_LEAF_MASK |
              @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
              @pki.PKI_CAP_FLUSH_WRITE,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let r1_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(930)).unwrap()
  let r1_sid = integ_bytes16(931)
  let r1_der = integ_mint_cert(
    owner,
    vault,
    n2_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(932),
      subject_id: r1_sid,
      issuer_cn: n2_ca_cert.subject_cn,
      issuer_ski: n2_ca_cert.ski,
      subject_public_key: r1_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-n2"),
        namespace_str: Some("tenant:tenant-n2/ws-n2"),
        session_id: Some(r1_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-n2"),
            workspace: Some("ws-n2"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  let r2_pk = @pki.ed25519_public_key_from_seed(integ_bytes32(940)).unwrap()
  let r2_sid = integ_bytes16(941)
  let r2_der = integ_mint_cert(
    owner,
    vault,
    n2_ca_h,
    @pki.SignerPurpose::CoordinatorIssueSeat,
    {
      serial: integ_bytes16(942),
      subject_id: r2_sid,
      issuer_cn: n2_ca_cert.subject_cn,
      issuer_ski: n2_ca_cert.ski,
      subject_public_key: r2_pk,
      not_before_s: t0,
      not_after_s: t0 + 900L,
      capabilities: {
        role: @pki.PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("tenant-n2"),
        namespace_str: Some("tenant:tenant-n2/ws-n2"),
        session_id: Some(r2_sid),
        quotas: integ_seat_quotas(),
        rules: [
          {
            tenant: Some("tenant-n2"),
            workspace: Some("ws-n2"),
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: @pki.PFM_READER_PROFILE_MASK,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  )

  vault.lock()
  let verifier = trust_store.to_verifier_context().unwrap()
  let anchors = verifier.pinned_anchors
  let master_v = @pki.verify_certificate_chain(
    [anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Master),
  ).unwrap()
  let n2_ca_v = @pki.verify_certificate_chain(
    [n2_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Tenant),
  ).unwrap()
  let writer_v = @pki.verify_certificate_chain(
    [writer_der, n2_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let r1_v = @pki.verify_certificate_chain(
    [r1_der, n2_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()
  let r2_v = @pki.verify_certificate_chain(
    [r2_der, n2_ca_der, anchor.anchor_der],
    anchors,
    now_s,
    t0 + 10L,
    expected_target_role=Some(@pki.PkiRole::Session),
  ).unwrap()

  let master_caller = tenant_caller_from_verified_pki(
    master_v,
    "tenant-n2",
    None,
    @pki.ResourceKind::Tenant,
    0,
    "launch-n2-master",
  ).unwrap()
  let prov_n2 = tenant_caller_from_verified_pki(
    n2_ca_v,
    "tenant-n2",
    None,
    @pki.ResourceKind::Tenant,
    1001,
    "launch-n2-prov",
  ).unwrap()
  let writer_caller = tenant_caller_from_verified_pki(
    writer_v,
    "tenant-n2",
    Some("ws-n2"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-n2-writer",
  ).unwrap()
  let r1_caller_a = tenant_caller_from_verified_pki(
    r1_v,
    "tenant-n2",
    Some("ws-n2"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-n2-r1-a",
  ).unwrap()
  // Re-projecting the same verified chain under another launch_id MUST yield the exact same certified session_id!
  let r1_caller_b = tenant_caller_from_verified_pki(
    r1_v,
    "tenant-n2",
    Some("ws-n2"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-n2-r1-b",
  ).unwrap()
  let r2_caller = tenant_caller_from_verified_pki(
    r2_v,
    "tenant-n2",
    Some("ws-n2"),
    @pki.ResourceKind::Workspace,
    1001,
    "launch-n2-r2",
  ).unwrap()
  assert_eq(r1_caller_a.session_id, @pki.bytes_to_hex(r1_sid))
  assert_eq(r1_caller_b.session_id, r1_caller_a.session_id)
  assert_eq(r2_caller.session_id, @pki.bytes_to_hex(r2_sid))
  assert_true(r1_caller_a.session_id != r2_caller.session_id)

  // 2. Open TenantStore, register disjoint provisioned mount, bootstrap, open canonical broker, ingest Gen 1 & Gen 2
  let base = integ_mk_tmp_dir("n2")
  defer integ_rm_rf(base)
  let state_dir = @ramdisk.path_join(base, "ssd_state")
  let mount_dir = @ramdisk.path_join(base, "mounts/tenant-n2")
  ignore(@ramdisk.mkdir_p(state_dir, mode=0o700))
  ignore(@ramdisk.mkdir_p(mount_dir, mode=0o700))

  let store = @tenant_store.TenantStore::open(state_dir, inst_hex).unwrap()
  defer store.close()

  let st_mnt = @ramdisk.stat_mount(mount_dir).unwrap()
  let mnt_id = @ramdisk.stat_mount_id(mount_dir).unwrap()
  let slot_n2 : @tenant_store.TenantMountRegistration = {
    tenant_id: "tenant-n2",
    mount_path: mount_dir,
    expected_dev_id: st_mnt.dev_id,
    expected_mnt_id: mnt_id,
    expected_fs_magic: st_mnt.fs_magic,
    require_noswap: false,
    require_tmpfs: false,
    registered_uid: 1001,
    max_bytes: prov_n2.scope.limits.max_bytes,
    max_inodes: prov_n2.scope.limits.max_inodes,
  }
  let probe_n2 : @tenant_store.MountTelemetryProbe = {
    stat_override: Some({
      total_bytes: prov_n2.scope.limits.max_bytes,
      free_bytes: prov_n2.scope.limits.max_bytes - 4_096_000L,
      used_bytes: 4_096_000L,
      total_inodes: prov_n2.scope.limits.max_inodes,
      free_inodes: prov_n2.scope.limits.max_inodes - 100L,
      used_inodes: 100L,
      fs_magic: st_mnt.fs_magic,
      dev_id: st_mnt.dev_id,
      is_tmpfs: true,
    }),
    mnt_id_override: Some(mnt_id),
    noswap_override: Some(true),
    force_missing: false,
  }
  let _ = store
    .register_provisioned_mount(
      master_caller,
      slot_n2,
      now_s,
      mount_probe=probe_n2,
    )
    .unwrap()

  // Tenant ceiling permits up to 10 pinned generations across distinct certified sessions
  let tenant_lim = prov_n2.scope.limits
  let bs_n2 = store
    .bootstrap_tenant_workspace(
      prov_n2,
      {
        intent_id: "bs-n2-1",
        tenant_id: "tenant-n2",
        workspace_id: "ws-n2",
        registered_uid: 1001,
        initial_holder_id: "coord-n2",
        initial_holder_spki_sha256: writer_caller.spki_sha256,
        tenant_limits: tenant_lim,
        mount_slot: Some(slot_n2),
        ssd_only: false,
        origin_dir: None,
        now_utc_s: now_s,
      },
      mount_probe=probe_n2,
    )
    .unwrap()

  let broker_path = store.canonical_broker_db_path("tenant-n2").unwrap()
  let broker = @tenant_store.TenantLeaseBroker::open(
    broker_path,
    inst_hex,
    "tenant-n2",
    @service.os_boot_id(),
  ).unwrap()
  defer broker.close()

  let w_lease1 = integ_issue_tenant_lease(
    broker,
    writer_caller,
    "ws-n2",
    1001,
    tenant_lim,
    bs_n2.authority_generation,
    (now_s + 1L) * 1000L,
    0L,
    0L,
    0L,
  )
  let _ = store
    .kg_ingest_hydrate(
      writer_caller,
      "tenant-n2",
      "ws-n2",
      integ_build_kg_fixture("ws-n2", 10, "n2-gen1"),
      writer_caller.session_id,
      now_s + 2L,
      w_lease1,
      mount_probe=probe_n2,
    )
    .unwrap()

  // 3. Enforce per-session ceiling `max_pinned_generations = 1` on reader leaf r1's certified session_id!
  let r1_cap1_limits : @contracts.TenantLimits = {
    ..r1_caller_a.scope.limits,
    max_pinned_generations: 1,
  }
  assert_true(
    store
      .quota_ledger()
      .ensure_session_limits("tenant-n2", r1_caller_a.session_id, r1_cap1_limits)
    is Ok(_),
  )

  // First pin by reader leaf r1 succeeds (pinned_generations == 1)
  let pin1 = store
    .pin_kg_reader(
      r1_caller_a,
      "tenant-n2",
      "ws-n2",
      r1_caller_a.session_id,
      (now_s + 3L) * 1000L,
      mount_probe=probe_n2,
    )
    .unwrap()
  assert_eq(pin1.generation(), 1L)

  // Publish Gen 2 so a second distinct generation is available to pin
  let h_n2 = store
    .query_handoff(writer_caller, "tenant-n2", "ws-n2", (now_s + 4L) * 1000L)
    .unwrap()
  let w_lease2 = integ_issue_tenant_lease(
    broker,
    writer_caller,
    "ws-n2",
    1001,
    tenant_lim,
    h_n2.authority_generation,
    (now_s + 4L) * 1000L,
    0L,
    1L,
    100L,
  )
  let _ = store
    .kg_ingest_hydrate(
      writer_caller,
      "tenant-n2",
      "ws-n2",
      integ_build_kg_fixture("ws-n2", 12, "n2-gen2"),
      writer_caller.session_id,
      now_s + 5L,
      w_lease2,
      mount_probe=probe_n2,
    )
    .unwrap()

  // N-2 Negative Check A: Forging a different session string on pin_kg_reader MUST be rejected (SESSION_ID_MISMATCH, exit 3)!
  match
    store.pin_kg_reader(
      r1_caller_a,
      "tenant-n2",
      "ws-n2",
      "forged-session-B",
      (now_s + 6L) * 1000L,
      mount_probe=probe_n2,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "SESSION_ID_MISMATCH")
    }
    Ok(_) => abort("N-2 failed: forged session string bypassed certified session_id!")
  }

  // N-2 Negative Check B: Re-projected r1_caller_b carries the SAME certified session_id -> 2nd pin MUST fail with QuotaExceeded (exit 4)!
  match
    store.pin_kg_reader(
      r1_caller_b,
      "tenant-n2",
      "ws-n2",
      r1_caller_b.session_id,
      (now_s + 6L) * 1000L,
      mount_probe=probe_n2,
    ) {
    Err(e) => assert_eq(e.exit_code(), 4)
    Ok(_) =>
      abort("N-2 failed: 1-pin reader leaf held 2 pinned generations!")
  }

  // Positive control: distinct certified reader leaf r2 CAN pin Gen 2 under its own certified session_id!
  let pin2 = store
    .pin_kg_reader(
      r2_caller,
      "tenant-n2",
      "ws-n2",
      r2_caller.session_id,
      (now_s + 6L) * 1000L,
      mount_probe=probe_n2,
    )
    .unwrap()
  assert_eq(pin2.generation(), 2L)
  assert_eq(store.pinned_reader_count_for("tenant-n2", "ws-n2", 1L), 1)
  assert_eq(store.pinned_reader_count_for("tenant-n2", "ws-n2", 2L), 1)

  store.release_kg_reader(pin1, mount_probe=probe_n2)
  store.release_kg_reader(pin2, mount_probe=probe_n2)
}
