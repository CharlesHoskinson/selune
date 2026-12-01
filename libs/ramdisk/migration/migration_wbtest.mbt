///|
/// Comprehensive whitebox test suite for `hoskinson/agentic_ramdisk/migration`
/// verifying `DMT-021`, `DMT-022`, `DMT-029`, `DMT-030`, `SOL-V030-01`, `RB-02`,
/// and `RB-03`:
/// - FIPS 180-4 SHA-256 vectors & strict identifier/secret-hygiene checks
/// - Real PureEdDSA & X.509 v3 DER `NativeCliWorkflow` (`@pki.InMemoryVaultAdapter`,
///   `@pki.TrustStore`, `@pki.EnrollmentRegistry`, 6-seat PFM-MUSE batch with 0
///   Master sign calls, certified holder transfer 0->1 & CA-override 1->2, real
///   attenuated renewal, locked-vault denial, forged signature cryptographic
///   rejection, and real TrustStore/EnrollmentRegistry disk persistence/reload)
/// - Real POSIX on-disk filesystem shadow cutover under `/tmp/selune-v030-mig-fs-*`
///   (`execute_filesystem_shadow_cutover`, `read_active_format_mode_from_disk`,
///   `is_v030_cutover_active_on_disk`, `recover_filesystem_cutover`,
///   `enforce_post_cutover_legacy_guard_on_disk`, `admit_mutation_on_disk`)
/// - Deterministic 4-workspace fixture model (`pfm`, `ws-selune-crypto`,
///   `ws-jenevelle-v2`, `ws-selunecraft-jenevelle`), multi-boundary crash
///   recovery, post-cutover legacy HMAC/lease refusal, read-only v0.2.0
///   inspection, and DirectCli hostile-tenant refusal.

///|
let test_instance_id : String = "0123456789abcdef0123456789abcdef"

///|
let test_utc_s : Int64 = 1_796_000_000L

///|
fn test_seed32(tag : String) -> Bytes {
  @pki.sha256(str_to_utf8("test-ed25519-seed|" + tag))
}

///|
fn test_bytes32(tag : String) -> Bytes {
  @pki.sha256(str_to_utf8("test-b32|" + tag))
}

///|
fn test_bytes16(tag : String) -> Bytes {
  let h = @pki.sha256(str_to_utf8("test-b16|" + tag))
  Bytes::makei(16, fn(i) {
    if i == 0 {
      ((h[0].to_int() & 0x7F) | 0x01).to_byte()
    } else {
      h[i]
    }
  })
}

///|
fn test_flip_byte(bs : Bytes, idx : Int) -> Bytes {
  Bytes::makei(bs.length(), fn(i) {
    if i == idx {
      (bs[i].to_int() ^ 0xFF).to_byte()
    } else {
      bs[i]
    }
  })
}

///|
fn test_build_real_pki_default_leaf(
  tenant_id : String,
  workspace_id : String,
  seed_tag : String,
) -> (NativeCliWorkflow, @pki.VerifierTrustContext, IssuedLeafCertificate, Bytes) {
  let vault = create_native_vault_adapter(
    VaultProviderConfig::OwnerVaultCli("test-mig-vault"),
    "owner:charles",
    test_seed32("vault-salt-" + seed_tag),
    false,
  ).unwrap()
  let cli = NativeCliWorkflow::new(vault)
  let admin_pk = @pki.ed25519_public_key_from_seed(test_seed32("admin")).unwrap()
  let _ = cli
    .run_init_ca(
      "owner:charles",
      test_instance_id,
      admin_pk,
      test_utc_s,
      InitCaFault::NoInitFault,
    )
    .unwrap()
  let leaf_seed = test_seed32("leaf-" + seed_tag)
  let leaf_pk = @pki.ed25519_public_key_from_seed(leaf_seed).unwrap()
  let (_, _, leaf) = cli
    .run_tenant_bootstrap(
      tenant_id,
      workspace_id,
      "holder-" + seed_tag,
      leaf_pk,
      None,
      default_cli_tenant_quotas(),
      test_utc_s,
    )
    .unwrap()
  let vctx = cli.verifier_context().unwrap()
  (cli, vctx, leaf, leaf_seed)
}

///|
fn make_test_engine() -> MigrationEngine {
  let pub_hex = sha256_hex("default-tenant-issuer-pub-v030")
  match
    MigrationEngine::new(
      test_instance_id,
      "vh-default-tenant-issuer-01",
      pub_hex,
    ) {
    Ok(e) => e
    Err(_) => abort("test engine init failed")
  }
}

///|
fn make_owner_approval(snapshot : LegacyV02StateTree) -> OwnerSnapshotApproval {
  {
    owner_principal: "owner:charles",
    source_state_dir: snapshot.state_dir,
    snapshot_digest_hex: compute_legacy_snapshot_digest(snapshot),
    instance_id_hex: test_instance_id,
    approved_at_ms: test_utc_s * 1000L,
  }
}

///|
fn make_seat_request(
  instance_id : Bytes,
  tenant_id : String,
  workspace_id : String,
  seat_id : String,
  launch_id : String,
  seat_seed : Bytes,
  requested_scope : @pki.CapPayload,
  trusted_utc_s : Int64,
  launch_revoked? : Bool = false,
) -> SeatEnrollmentRequest {
  let candidate_pk = @pki.ed25519_public_key_from_seed(seat_seed).unwrap()
  let spki = @pki.build_ed25519_spki_der(candidate_pk).unwrap()
  let ticket_id = test_bytes32("tkt|" + tenant_id + "|" + seat_id)
  let challenge = test_bytes32("chal|" + tenant_id + "|" + seat_id)
  let scope_cbor = @pki.encode_cap_payload_cbor(requested_scope).unwrap()
  let scope_sha = @pki.sha256(scope_cbor)
  let enroll_body : @pki.EnrollmentBody = {
    instance_id,
    ticket_id,
    enrollment_challenge: challenge,
    candidate_spki_der: spki,
    requested_scope_sha256: scope_sha,
    expires_utc_s: trusted_utc_s + 120L,
  }
  let enroll_sig = @pki.sign_enrollment_proof_with_seed(seat_seed, enroll_body).unwrap()
  let sid = match requested_scope.session_id {
    Some(s) => s
    None => test_bytes16("sid|" + seat_id)
  }
  {
    ticket_id,
    launch_id,
    peer_principal: "uid:2001:seat:" + seat_id,
    seat_id,
    session_id: sid,
    enrollment_challenge: challenge,
    candidate_public_key: candidate_pk,
    enroll_body,
    enroll_signature: enroll_sig,
    requested_scope,
    initial_recall_payload: str_to_utf8("recall-packet-v030|" + workspace_id),
    ticket_expires_utc_s: trusted_utc_s + 120L,
    launch_revoked,
  }
}

///|
test "sha256 NIST vectors, identifier rules, and secret hygiene detectors" {
  assert_eq(
    sha256_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_true(is_valid_tenant_label("default"))
  assert_true(is_valid_tenant_label("pfm-prod-1"))
  assert_false(is_valid_tenant_label(""))
  assert_false(is_valid_tenant_label("Default"))
  assert_false(is_valid_tenant_label("-bad"))
  assert_false(is_valid_tenant_label("bad-"))
  assert_false(is_valid_tenant_label("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"))

  assert_true(is_valid_workspace_id("pfm"))
  assert_true(is_valid_workspace_id("ws-selune-crypto"))
  assert_true(is_valid_workspace_id("ws-jenevelle-v2"))
  assert_true(is_valid_workspace_id("ws-selunecraft-jenevelle"))
  assert_false(is_valid_workspace_id(".hidden"))
  assert_false(is_valid_workspace_id("bad/path"))
  assert_false(is_valid_workspace_id(""))

  assert_true(is_valid_abs_path("/mnt/ai-scratch"))
  assert_false(is_valid_abs_path("/mnt/../etc"))
  assert_false(is_valid_abs_path("relative/path"))
  assert_false(is_valid_abs_path("/mnt//double"))

  assert_true(contains_prohibited_secret_material("-----BEGIN PRIVATE KEY-----"))
  assert_true(contains_prohibited_secret_material("owner_auth/signing.key"))
  assert_true(contains_prohibited_secret_material("broker/broker.key"))
  assert_true(contains_prohibited_secret_material("consumed_nonces.json"))
  assert_true(contains_prohibited_secret_material("dreamscape-init.py"))
  assert_false(contains_prohibited_secret_material("vh-opaque-handle-1234"))
}

///|
test "DMT-029: 4-workspace fixture migration into tenant:default with full digest parity and secret exclusion" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)
  let engine = make_test_engine()

  assert_eq(engine.active_mode(), AuthorityFormatMode::V020Active)

  let res = match
    engine.migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(r) => r
    Err(e) => abort("unexpected migration failure: " + e.code + " " + e.message)
  }

  assert_eq(res.active_mode, AuthorityFormatMode::V030Active)
  assert_eq(engine.active_mode(), AuthorityFormatMode::V030Active)
  assert_eq(res.imported_workspace_count, 4)
  assert_false(res.resumed_from_shadow)

  assert_true(res.excluded.owner_hmac_key_excluded)
  assert_eq(res.excluded.consumed_nonces_excluded, 3)
  assert_true(res.excluded.legacy_broker_key_excluded)
  assert_eq(res.excluded.legacy_leases_excluded, 2)
  assert_eq(res.excluded.legacy_projections_rebuilt_from_ssd, 4)

  match engine.audit_zero_legacy_secrets_in_v030() {
    Ok(checked) => assert_true(checked >= 10)
    Err(e) => abort("secret audit failed: " + e.message)
  }

  let def_t = match engine.tenant(DEFAULT_TENANT_ID) {
    Some(t) => t
    None => abort("tenant:default missing after cutover")
  }
  assert_eq(def_t.broker.active_lease_ids.length(), 0)
  assert_eq(def_t.workspaces.length(), 4)

  for orig_ws in snapshot.workspaces {
    let migrated = match def_t.workspaces.get(orig_ws.workspace_id) {
      Some(w) => w
      None => abort("missing migrated workspace: " + orig_ws.workspace_id)
    }
    assert_eq(migrated.tenant_id, DEFAULT_TENANT_ID)
    assert_eq(migrated.workspace_id, orig_ws.workspace_id)
    match orig_ws.authority_db {
      Some(a) => {
        assert_true(migrated.parity.authority_present)
        assert_eq(migrated.parity.authority_digest_hex, a.sha256_hex)
        assert_eq(migrated.parity.authority_generation, a.generation)
        let durable_auth = engine.store
          .read_durable(
            "tenants/default/workspaces/" +
            orig_ws.workspace_id +
            "/authority.sqlite",
          )
          .unwrap()
        assert_eq(sha256_hex(durable_auth), a.sha256_hex)
      }
      None => assert_false(migrated.parity.authority_present)
    }
    match orig_ws.kg_db {
      Some(k) => {
        assert_true(migrated.parity.kg_present)
        assert_eq(migrated.parity.kg_digest_hex, k.sha256_hex)
        assert_eq(migrated.parity.kg_graph_digest_hex, k.graph_digest_hex)
        assert_eq(migrated.parity.kg_node_count, k.node_count)
        assert_eq(migrated.parity.kg_edge_count, k.edge_count)
        let durable_kg = engine.store
          .read_durable(
            "tenants/default/workspaces/" + orig_ws.workspace_id + "/kg.sqlite",
          )
          .unwrap()
        assert_eq(sha256_hex(durable_kg), k.sha256_hex)
      }
      None => assert_false(migrated.parity.kg_present)
    }
    match orig_ws.k15_head {
      Some(h) => {
        assert_eq(
          migrated.parity.k15_origin,
          K15MigrationOrigin::PreservedLegacyHead,
        )
        assert_eq(migrated.parity.k15_head_hash, h.durable_anchor_head_hash)
        assert_eq(migrated.parity.k15_holder_id, h.holder_id)
        assert_eq(migrated.parity.k15_holder_epoch, h.holder_epoch)
      }
      None => {
        assert_eq(
          migrated.parity.k15_origin,
          K15MigrationOrigin::AnchoredGenesis,
        )
        assert_true(is_valid_sha256_hex(migrated.parity.k15_head_hash))
        assert_eq(migrated.parity.k15_holder_epoch, 0L)
      }
    }
    assert_eq(migrated.parity.checkpoint_count, orig_ws.checkpoints.length())
    assert_eq(migrated.projection.storage_origin, "ram_tmpfs_projection")
    assert_eq(migrated.projection.mode_octal, 0o400)
    assert_true(migrated.projection.tier0_stripped)
    assert_eq(
      migrated.projection.projection_path,
      "/mnt/ai-scratch/tenants/default/context/" + orig_ws.workspace_id,
    )
  }

  match
    engine.migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("re-migration after cutover must fail")
    Err(e) => {
      assert_eq(e.code, "CUTOVER_ALREADY_ACTIVE")
      assert_eq(e.exit_code(), 3)
    }
  }
}

///|
test "DMT-029: bootstrap two named tenants without rebinding default workspaces and enforce explicit compat lookup" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)
  let engine = make_test_engine()
  let _ = engine
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()

  match engine.resolve_workspace_scope(None, "pfm", false) {
    Ok(_) => abort("unqualified ID must fail without compat mode")
    Err(e) => {
      assert_eq(e.code, "UNQUALIFIED_ID_REQUIRES_COMPAT_MODE")
      assert_eq(e.exit_code(), 2)
    }
  }
  match engine.resolve_workspace_scope(None, "pfm", true) {
    Ok((tid, ws)) => {
      assert_eq(tid, DEFAULT_TENANT_ID)
      assert_eq(ws.workspace_id, "pfm")
    }
    Err(e) => abort("explicit compat lookup failed: " + e.message)
  }

  let pfm_before = engine
    .resolve_workspace_scope(Some(DEFAULT_TENANT_ID), "pfm", false)
    .unwrap().1.parity

  let limits = default_tenant_limits()
  let req1 : NamedTenantBootstrapRequest = {
    tenant_id: "pfm-prod",
    workspace_id: "pfm-next",
    holder_id: "pfm-coord-v3",
    mount_path: "/mnt/ai-scratch/tenants/pfm-prod",
    mount_dev_id: 101L,
    mount_is_tmpfs: true,
    mount_noswap: true,
    mount_is_private: true,
    mount_symlink_free: true,
    origin_dir: Some("/home/hoskinson/pfm-v3"),
    issuer_vault_handle_id: "vh-pfm-prod-ca",
    issuer_public_key_hex: sha256_hex("pub-pfm-prod-ca"),
    limits,
  }
  let ws1 = engine.bootstrap_named_tenant(req1).unwrap()
  assert_eq(ws1.tenant_id, "pfm-prod")
  assert_eq(ws1.parity.kg_node_count, 0)
  assert_eq(ws1.parity.kg_edge_count, 0)
  assert_eq(ws1.parity.k15_holder_epoch, 0L)
  assert_true(is_valid_sha256_hex(ws1.parity.k15_head_hash))

  let ws1_retry = engine.bootstrap_named_tenant(req1).unwrap()
  assert_eq(ws1_retry.parity.k15_head_hash, ws1.parity.k15_head_hash)
  match
    engine.bootstrap_named_tenant({
      ..req1,
      origin_dir: Some("/home/hoskinson/other-origin"),
    }) {
    Ok(_) => abort("changed origin must be refused")
    Err(e) => {
      assert_eq(e.code, "BOOTSTRAP_IMMUTABLE_INPUT_DRIFT")
      assert_eq(e.exit_code(), 2)
    }
  }

  let req2 : NamedTenantBootstrapRequest = {
    tenant_id: "crypto-prod",
    workspace_id: "crypto-next",
    holder_id: "crypto-coord-v3",
    mount_path: "/mnt/ai-scratch/tenants/crypto-prod",
    mount_dev_id: 102L,
    mount_is_tmpfs: true,
    mount_noswap: true,
    mount_is_private: true,
    mount_symlink_free: true,
    origin_dir: None,
    issuer_vault_handle_id: "vh-crypto-prod-ca",
    issuer_public_key_hex: sha256_hex("pub-crypto-prod-ca"),
    limits,
  }
  let ws2 = engine.bootstrap_named_tenant(req2).unwrap()
  assert_eq(ws2.tenant_id, "crypto-prod")
  assert_false(ws2.parity.stage_enabled)
  assert_eq(engine.tenant_count(), 3)

  let def_t = engine.tenant(DEFAULT_TENANT_ID).unwrap()
  assert_eq(def_t.workspaces.length(), 4)
  assert_eq(def_t.workspaces.get("pfm").unwrap().parity, pfm_before)

  match
    engine.migrate_default_workspace_to_named_tenant("pfm", "pfm-prod", None) {
    Ok(_) => abort("cross-tenant move without approval must fail")
    Err(e) => {
      assert_eq(e.code, "CROSS_TENANT_REBIND_DENIED")
      assert_eq(e.exit_code(), 3)
    }
  }
  let pfm_move_digest = sha256_hex(
    pfm_before.authority_digest_hex +
    "|" +
    pfm_before.kg_digest_hex +
    "|" +
    pfm_before.k15_head_hash,
  )
  let moved = engine
    .migrate_default_workspace_to_named_tenant(
      "pfm",
      "pfm-prod",
      Some({
        owner_principal: "owner:charles",
        source_tenant_id: DEFAULT_TENANT_ID,
        target_tenant_id: "pfm-prod",
        workspace_id: "pfm",
        workspace_digest_hex: pfm_move_digest,
        approved_at_ms: test_utc_s * 1000L + 10_000L,
      }),
    )
    .unwrap()
  assert_eq(moved.tenant_id, "pfm-prod")
  assert_eq(moved.parity.authority_digest_hex, pfm_before.authority_digest_hex)
  assert_eq(engine.tenant(DEFAULT_TENANT_ID).unwrap().workspaces.length(), 3)
}

///|
test "DMT-021: interrupted-import crash recovery, input-drift guard, and clean resume" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)
  let engine = make_test_engine()

  match
    engine.migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::FailDuringWorkspaceImport(1),
    ) {
    Ok(_) => abort("expected injected crash during workspace import")
    Err(e) => {
      assert_eq(e.code, "CRASH_INJECTED_DURING_IMPORT")
      assert_eq(e.exit_code(), 1)
    }
  }
  assert_eq(engine.active_mode(), AuthorityFormatMode::V020Active)
  assert_true(engine.tenant(DEFAULT_TENANT_ID) is None)

  let rec = engine.recover_after_crash().unwrap()
  assert_eq(rec.active_mode, AuthorityFormatMode::V020Active)
  assert_false(rec.cutover_complete)
  assert_true(rec.shadow_resumable)

  let drifted : LegacyV02StateTree = {
    ..snapshot,
    state_dir: "/home/hoskinson/.local/share/dreamscape-other",
  }
  match
    engine.migrate_shadow_and_cutover(
      drifted,
      make_owner_approval(drifted),
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("resuming with drifted snapshot must fail")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_INPUT_DRIFT")
      assert_eq(e.exit_code(), 2)
    }
  }

  let resumed = engine
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()
  assert_true(resumed.resumed_from_shadow)
  assert_eq(resumed.active_mode, AuthorityFormatMode::V030Active)
  assert_eq(resumed.imported_workspace_count, 4)

  let engine2 = make_test_engine()
  let _ = engine2.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailBeforeShadowManifestFsync,
  )
  assert_eq(
    engine2.recover_after_crash().unwrap().active_mode,
    AuthorityFormatMode::V020Active,
  )
  let _ = engine2.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailDuringProjectionRebuild(2),
  )
  assert_eq(
    engine2.recover_after_crash().unwrap().active_mode,
    AuthorityFormatMode::V020Active,
  )
  let done2 = engine2
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()
  assert_true(done2.resumed_from_shadow)
  assert_eq(done2.active_mode, AuthorityFormatMode::V030Active)
}

///|
test "DMT-021: interrupted-activation crash recovery before and after atomic marker rename plus tamper detection" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)

  let engine_a = make_test_engine()
  match
    engine_a.migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::FailAfterMarkerTempWriteBeforeAtomicRename,
    ) {
    Ok(_) => abort("expected injected crash before atomic rename")
    Err(e) => assert_eq(e.code, "CRASH_INJECTED_BEFORE_ATOMIC_RENAME")
  }
  assert_true(engine_a.store.has_temp_marker())
  assert_eq(engine_a.active_mode(), AuthorityFormatMode::V020Active)

  let rec_a = engine_a.recover_after_crash().unwrap()
  assert_eq(rec_a.active_mode, AuthorityFormatMode::V020Active)
  assert_false(rec_a.cutover_complete)
  assert_true(rec_a.orphan_temp_marker_cleaned)
  assert_false(engine_a.store.has_temp_marker())
  assert_true(rec_a.shadow_resumable)

  let done_a = engine_a
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()
  assert_eq(done_a.active_mode, AuthorityFormatMode::V030Active)
  assert_eq(done_a.imported_workspace_count, 4)

  let engine_b = make_test_engine()
  match
    engine_b.migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::FailAfterAtomicRenameBeforeCleanup,
    ) {
    Ok(_) => abort("expected injected crash after atomic rename")
    Err(e) => assert_eq(e.code, "CRASH_INJECTED_AFTER_ATOMIC_RENAME")
  }
  let rec_b = engine_b.recover_after_crash().unwrap()
  assert_eq(rec_b.active_mode, AuthorityFormatMode::V030Active)
  assert_true(rec_b.cutover_complete)
  assert_eq(rec_b.verified_workspace_count, 4)
  assert_true(is_valid_sha256_hex(rec_b.marker_digest_hex))

  engine_b.store.inject_tamper_for_test(
    "tenants/default/workspaces/pfm/authority.sqlite",
    "CORRUPTED_AUTHORITY_BYTES",
  )
  match engine_b.recover_after_crash() {
    Ok(_) => abort("tampered artifact must fail closed on recovery")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }
}

///|
test "DMT-021 & RB-02: post-cutover legacy HMAC/lease refusal vs REAL X.509 chain + PureEdDSA PoP admission and rollback gates" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)
  let engine = make_test_engine()

  // Build real X.509 v3 DER chain & real Ed25519 leaf seed for tenant:default/pfm!
  let (_, vctx, real_leaf, leaf_seed) = test_build_real_pki_default_leaf(
    DEFAULT_TENANT_ID, "pfm", "post-cutover-adm",
  )
  engine.attach_verifier_context(vctx)

  // Test clean pre-cutover rollback after interrupted import.
  let _ = engine.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailDuringWorkspaceImport(0),
  )
  let cleaned = engine.rollback_pre_cutover("owner:charles").unwrap()
  assert_true(cleaned > 0)
  assert_eq(engine.active_mode(), AuthorityFormatMode::V020Active)

  let _ = engine
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()

  let now_ms = test_utc_s * 1000L + 10_000L

  // 1. Legacy HMAC --owner-ack is rejected post-cutover (exit 3, zero writes).
  match
    engine.admit_mutation(
      MutationCredential::LegacyHmacOwnerAck(
        "nonce-legacy-99",
        sha256_hex("hmac-sig"),
        "context_pin",
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "context.pin",
      @contracts.CAP_CHECKPOINT,
      true,
      now_ms,
    ) {
    Ok(_) => abort("legacy HMAC must be rejected post-cutover")
    Err(e) => {
      assert_eq(e.code, "LEGACY_HMAC_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 3)
    }
  }
  assert_eq(engine.post_cutover_writes(), 0L)

  // 2. Legacy v0.2.0 --lease is rejected post-cutover (exit 5, zero writes).
  match
    engine.admit_mutation(
      MutationCredential::LegacyV02Lease(
        "lease-v020-pfm-m1",
        "pfm",
        sha256_hex("legacy-lease-mac-pfm-m1"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    ) {
    Ok(_) => abort("legacy lease must be rejected post-cutover")
    Err(e) => {
      assert_eq(e.code, "LEGACY_LEASE_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 5)
    }
  }
  assert_eq(engine.post_cutover_writes(), 0L)

  // 3. Combined legacy HMAC + legacy lease returns exit 3 (DMT-018 precedence).
  match
    engine.admit_mutation(
      MutationCredential::LegacyHmacAndLease(
        "nonce-legacy-100",
        sha256_hex("hmac-sig"),
        "lease-v020-pfm-m1",
        sha256_hex("legacy-lease-mac-pfm-m1"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "purge",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    ) {
    Ok(_) => abort("legacy combined credential must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_HMAC_AND_LEASE_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 3)
    }
  }

  // 4. Forged PureEdDSA PoP signature on a real X.509 leaf is cryptographically REJECTED (exit 3)!
  let (pop_payload, pop_sig) = sign_mutation_pop_with_seed(
    leaf_seed, DEFAULT_TENANT_ID, "pfm", "flush", "req-001",
  ).unwrap()
  let forged_sig = test_flip_byte(pop_sig, 0)
  match
    engine.admit_mutation(
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        forged_sig,
        None,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      false,
      now_ms,
    ) {
    Ok(_) => abort("forged PureEdDSA PoP must be rejected")
    Err(e) => {
      assert_eq(e.code, "X509_ADMISSION_DENIED")
      assert_eq(e.exit_code(), 3)
    }
  }

  // 5. Real X.509 leaf + real PoP WITHOUT registered server-side bound lease fails exit 5!
  match
    engine.admit_mutation(
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        pop_sig,
        Some("unregistered-lease"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    ) {
    Ok(_) => abort("unregistered lease must fail exit 5")
    Err(e) => {
      assert_eq(e.code, "V030_LEASE_FRESHNESS_DENIED")
      assert_eq(e.exit_code(), 5)
    }
  }

  // 6. Register server-side certificate-bound v0.3.0 lease -> real X.509 + PureEdDSA PoP succeeds!
  engine
    .register_v030_lease_bound(
      DEFAULT_TENANT_ID,
      "pfm",
      real_leaf.cert_der_sha256_hex,
      "lease-v030-pfm-01",
      now_ms + 300_000L,
      5,
    )
    .unwrap()
  let rcpt = engine
    .admit_mutation(
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        pop_sig,
        Some("lease-v030-pfm-01"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    )
    .unwrap()
  assert_eq(rcpt.outcome_code, 0)
  assert_eq(engine.post_cutover_writes(), 1L)

  // 7. Fencing lease server-side rejects next use (exit 5); revoking cert rejects with exit 3!
  engine.fence_v030_lease("lease-v030-pfm-01")
  match
    engine.admit_mutation(
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        pop_sig,
        Some("lease-v030-pfm-01"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    ) {
    Ok(_) => abort("fenced lease must fail exit 5")
    Err(e) => assert_eq(e.exit_code(), 5)
  }
  engine.revoke_cert(real_leaf.cert_der_sha256_hex)
  match
    engine.admit_mutation(
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        pop_sig,
        Some("lease-v030-pfm-01"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      now_ms,
    ) {
    Ok(_) => abort("revoked cert must fail exit 3 even with fenced lease")
    Err(e) => assert_eq(e.exit_code(), 3)
  }

  // 8. Post-cutover direct rollback refused; verified export/restore succeeds.
  match engine.rollback_pre_cutover("owner:charles") {
    Ok(_) => abort("direct rollback post-cutover must be refused")
    Err(e) => {
      assert_eq(e.code, "POST_CUTOVER_ROLLBACK_REQUIRES_EXPORT")
      assert_eq(e.exit_code(), 3)
    }
  }
  let live_digest = engine.current_v030_state_digest()
  let restore_rcpt = engine
    .rollback_post_cutover_with_export({
      owner_principal: "owner:charles",
      export_digest_hex: sha256_hex("reviewed-v030-export-bundle"),
      current_v030_state_digest_hex: live_digest,
      restore_target_snapshot_digest_hex: approval.snapshot_digest_hex,
      approval_receipt_id: "appr-restore-001",
      approved_at_ms: now_ms + 100_000L,
    })
    .unwrap()
  assert_eq(restore_rcpt.outcome_code, 0)
  assert_eq(engine.active_mode(), AuthorityFormatMode::V020Active)
}

///|
test "DMT-021: read-only v0.2.0 inspection mode, quiesce guard, tamper checks, and SSD fallback" {
  let snapshot = build_canonical_four_workspace_fixture()

  match inspect_v020_readonly(snapshot, false, true) {
    Ok(_) => abort("implicit v0.2.0 inspection must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_COMPAT_MODE_REQUIRED")
      assert_eq(e.exit_code(), 3)
    }
  }
  let view = inspect_v020_readonly(snapshot, true, true).unwrap()
  assert_eq(view.format_version, FORMAT_VERSION_V020)
  assert_true(view.read_only)
  assert_eq(view.workspaces.length(), 4)
  assert_eq(view.excluded_secret_artifact_count, 7)

  let list_json = execute_v020_readonly_op(
    snapshot,
    true,
    true,
    V020InspectOp::ListWorkspaces,
  ).unwrap()
  assert_true(str_contains_substr(list_json, "ws-selunecraft-jenevelle"))
  assert_true(str_contains_substr(list_json, "\"read_only\":true"))

  match
    execute_v020_readonly_op(
      snapshot,
      true,
      true,
      V020InspectOp::AttemptWrite("pfm"),
    ) {
    Ok(_) => abort("write in read-only v0.2.0 mode must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_INSPECTION_READ_ONLY")
      assert_eq(e.exit_code(), 3)
    }
  }

  let unquiesced : LegacyV02StateTree = { ..snapshot, quiesced: false }
  let eng1 = make_test_engine()
  match
    eng1.migrate_shadow_and_cutover(
      unquiesced,
      make_owner_approval(unquiesced),
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("unquiesced migration must fail")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_SOURCE_NOT_QUIESCED")
      assert_eq(e.exit_code(), 3)
    }
  }

  let bad_mount : LegacyV02StateTree = {
    ..snapshot,
    mount_registry: Some({
      mount_path: "/mnt/ai-scratch",
      dev_id: 94L,
      is_tmpfs: true,
      noswap: false,
      is_private: true,
      symlink_free: true,
      block_occupancy_pct: 10,
      inode_occupancy_pct: 5,
    }),
  }
  let eng2 = make_test_engine()
  match
    eng2.migrate_shadow_and_cutover(
      bad_mount,
      make_owner_approval(bad_mount),
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("non-noswap mount must fail when fallback disabled")
    Err(e) => {
      assert_eq(e.code, "MOUNT_REVALIDATION_FAILED")
      assert_eq(e.exit_code(), 1)
    }
  }
  let fallback_res = eng2
    .migrate_shadow_and_cutover(
      bad_mount,
      make_owner_approval(bad_mount),
      true,
      true,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()
  assert_eq(
    fallback_res.projections[0].storage_origin,
    "ssd_authoritative_fallback",
  )
}

///|
test "DMT-022: DirectCli same-UID boundary disclosure, hostile-tenant refusal, and IsolatedDaemon/Fleet separation" {
  let hostile_direct : DeploymentProfileConfig = {
    mode: @contracts.DeploymentMode::DirectCli,
    trust_profile: TenantTrustProfile::MultiTenantHostile,
    service_uid: 1000,
    tenants: [
      {
        tenant_id: "pfm",
        uid: 1000,
        has_isolated_tmpfs: false,
        signer_isolated: false,
      },
      {
        tenant_id: "crypto",
        uid: 1000,
        has_isolated_tmpfs: false,
        signer_isolated: false,
      },
    ],
    master_anchor_owner_protected: true,
    socket_peercred_enabled: false,
    state_dir_outside_client_access: false,
    instance_id_hex: test_instance_id,
    host_id: "muninn",
    control_plane_enrolled: false,
  }
  match validate_deployment_profile(hostile_direct) {
    Ok(_) => abort("DirectCli must refuse MultiTenantHostile")
    Err((e, report)) => {
      assert_eq(e.code, "DIRECT_CLI_HOSTILE_TENANT_REFUSED")
      assert_eq(e.exit_code(), 3)
      assert_false(report.admitted)
      assert_false(report.hostile_tenant_isolation)
      assert_true(report.same_uid_boundary)
      assert_eq(
        report.same_uid_boundary_notice,
        DIRECT_CLI_SAME_UID_BOUNDARY_NOTICE,
      )
      let status_json = render_deployment_status_json(report)
      assert_true(str_contains_substr(status_json, "\"same_uid_boundary\":true"))
      assert_true(
        str_contains_substr(status_json, "DIRECT_CLI_HOSTILE_TENANT_REFUSED"),
      )
    }
  }

  let local_direct : DeploymentProfileConfig = {
    ..hostile_direct,
    trust_profile: TenantTrustProfile::SingleOwnerTrustedLocal,
    tenants: [
      {
        tenant_id: "default",
        uid: 1000,
        has_isolated_tmpfs: false,
        signer_isolated: true,
      },
    ],
  }
  let ok_direct = match validate_deployment_profile(local_direct) {
    Ok(r) => r
    Err((e, _)) => abort("trusted local DirectCli failed: " + e.message)
  }
  assert_true(ok_direct.admitted)
  assert_false(ok_direct.hostile_tenant_isolation)
  assert_true(ok_direct.same_uid_boundary)
  assert_eq(ok_direct.exit_code, 0)

  let bad_daemon_uid : DeploymentProfileConfig = {
    mode: @contracts.DeploymentMode::IsolatedDaemon,
    trust_profile: TenantTrustProfile::MultiTenantHostile,
    service_uid: 990,
    tenants: [
      {
        tenant_id: "pfm",
        uid: 990,
        has_isolated_tmpfs: true,
        signer_isolated: true,
      },
      {
        tenant_id: "crypto",
        uid: 2002,
        has_isolated_tmpfs: true,
        signer_isolated: true,
      },
    ],
    master_anchor_owner_protected: true,
    socket_peercred_enabled: true,
    state_dir_outside_client_access: true,
    instance_id_hex: test_instance_id,
    host_id: "muninn",
    control_plane_enrolled: false,
  }
  match validate_deployment_profile(bad_daemon_uid) {
    Ok(_) => abort("service/tenant UID collision must be refused")
    Err((e, _)) => {
      assert_eq(e.code, "DAEMON_SERVICE_TENANT_UID_COLLISION")
      assert_eq(e.exit_code(), 3)
    }
  }

  let good_daemon : DeploymentProfileConfig = {
    ..bad_daemon_uid,
    tenants: [
      {
        tenant_id: "pfm",
        uid: 2001,
        has_isolated_tmpfs: true,
        signer_isolated: true,
      },
      {
        tenant_id: "crypto",
        uid: 2002,
        has_isolated_tmpfs: true,
        signer_isolated: true,
      },
    ],
  }
  let ok_daemon = match validate_deployment_profile(good_daemon) {
    Ok(r) => r
    Err((e, _)) => abort("isolated daemon failed: " + e.message)
  }
  assert_true(ok_daemon.admitted)
  assert_true(ok_daemon.hostile_tenant_isolation)
  assert_false(ok_daemon.same_uid_boundary)

  let unenrolled_fleet : DeploymentProfileConfig = {
    ..good_daemon,
    mode: @contracts.DeploymentMode::Fleet,
    trust_profile: TenantTrustProfile::FleetMultiHost,
    control_plane_enrolled: false,
  }
  match validate_deployment_profile(unenrolled_fleet) {
    Ok(_) => abort("unenrolled fleet must be refused")
    Err((e, _)) => {
      assert_eq(e.code, "FLEET_CONTROL_PLANE_UNENROLLED")
      assert_eq(e.exit_code(), 3)
    }
  }
  let ok_fleet = match
    validate_deployment_profile({
      ..unenrolled_fleet,
      control_plane_enrolled: true,
    }) {
    Ok(r) => r
    Err((e, _)) => abort("enrolled fleet failed: " + e.message)
  }
  assert_true(ok_fleet.admitted)
}

///|
test "DMT-030 & RB-03: representative vault provider adapters and WebAuthn/prehash/permission rejections" {
  let salt = test_seed32("provider-salt")
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::OwnerVaultCli("dreamscape-signer"),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::OsKeyring("dreamscape-ca"),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::YubiKeyPivPkcs11("9a", true),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::AwsKms(
        "arn:aws:kms:us-east-1:123456789012:key/ed25519",
        "v1",
        "ED25519_SHA_512:RAW",
      ),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::GcpKms(
        "projects/p/locations/g/keyRings/r/cryptoKeys/k/cryptoKeyVersions/1",
        "EC_SIGN_ED25519",
      ),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )
  assert_true(
    create_native_vault_adapter(
      VaultProviderConfig::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o400,
        false,
        0,
        990,
      ),
      "owner:charles",
      salt,
      false,
    )
    is Ok(_),
  )

  match
    create_native_vault_adapter(
      VaultProviderConfig::WebAuthnFido2Only,
      "owner:charles",
      salt,
      false,
    ) {
    Ok(_) => abort("WebAuthn must not be accepted as X.509 TBS signer")
    Err(e) => {
      assert_eq(e.code, "WEBAUTHN_CANNOT_SIGN_X509_TBS")
      assert_eq(e.exit_code(), 3)
    }
  }
  match
    create_native_vault_adapter(
      VaultProviderConfig::YubiKeyPivPkcs11("9a", false),
      "owner:charles",
      salt,
      false,
    ) {
    Ok(_) => abort("non-raw PIV must fail")
    Err(e) => assert_eq(e.code, "VAULT_RAW_ED25519_UNSUPPORTED")
  }
  match
    create_native_vault_adapter(
      VaultProviderConfig::AwsKms("arn:aws:kms:k", "v1", "ED25519_PREHASH"),
      "owner:charles",
      salt,
      false,
    ) {
    Ok(_) => abort("prehashed AWS KMS must fail")
    Err(e) => assert_eq(e.code, "VAULT_RAW_ED25519_UNSUPPORTED")
  }
  match
    create_native_vault_adapter(
      VaultProviderConfig::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o644,
        false,
        0,
        990,
      ),
      "owner:charles",
      salt,
      false,
    ) {
    Ok(_) => abort("0644 signer file must fail")
    Err(e) => assert_eq(e.code, "SIGNER_KEY_FILE_PERMISSIONS_INVALID")
  }
  match
    create_native_vault_adapter(
      VaultProviderConfig::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o400,
        true,
        0,
        990,
      ),
      "owner:charles",
      salt,
      false,
    ) {
    Ok(_) => abort("symlink signer file must fail")
    Err(e) => assert_eq(e.code, "SIGNER_KEY_FILE_SYMLINK_REFUSED")
  }
}

///|
test "DMT-030 & RB-03: real PureEdDSA + X.509 DER CLI workflow (init, locked vault, bootstrap, 6-seat batch, transfer, renewal, forgery rejection, disk reload)" {
  let vault = create_native_vault_adapter(
    VaultProviderConfig::OwnerVaultCli("dreamscape-master"),
    "owner:charles",
    test_seed32("real-pki-workflow-salt"),
    true, // start LOCKED!
  ).unwrap()
  let cli = NativeCliWorkflow::new(vault)
  let admin_pk = @pki.ed25519_public_key_from_seed(test_seed32("wf-admin")).unwrap()
  let inst_bytes = @pki.hex_to_bytes(test_instance_id).unwrap()

  // 1. Locked vault blocks init-ca with zero pinned X.509 anchor!
  match
    cli.run_init_ca(
      "owner:charles",
      test_instance_id,
      admin_pk,
      test_utc_s,
      InitCaFault::NoInitFault,
    ) {
    Ok(_) => abort("locked vault must block init-ca")
    Err(e) => {
      assert_eq(e.code, "VAULT_LOCKED")
      assert_eq(e.exit_code(), 1)
    }
  }
  assert_true(cli.pinned_master() is None)

  // Unlock vault, simulate crash before anchor pin, then resume idempotently!
  cli.vault.unlock()
  match
    cli.run_init_ca(
      "owner:charles",
      test_instance_id,
      admin_pk,
      test_utc_s,
      InitCaFault::CrashAfterKeyCreationBeforePin,
    ) {
    Ok(_) => abort("expected crash before pin")
    Err(e) => assert_eq(e.code, "INIT_CA_CRASH_BEFORE_PIN")
  }
  assert_true(cli.pinned_master() is None)

  let anchor = cli
    .run_init_ca(
      "owner:charles",
      test_instance_id,
      admin_pk,
      test_utc_s,
      InitCaFault::NoInitFault,
    )
    .unwrap()
  // Verify Master anchor is a REAL X.509 v3 DER cert verifiable by strict PureEdDSA!
  let parsed_master = @pki.parse_dreamscape_cert(anchor.anchor_der).unwrap()
  assert_true(parsed_master.is_ca)
  assert_eq(parsed_master.path_len, Some(2))
  assert_true(
    verify_cert_der_signature_strict(anchor.anchor_der, parsed_master.public_key)
    is Ok(_),
  )
  // Forging/flipping 1 byte of the Master X.509 DER signature MUST fail ed25519_verify_strict!
  let forged_master_der = test_flip_byte(
    anchor.anchor_der,
    anchor.anchor_der.length() - 1,
  )
  match
    verify_cert_der_signature_strict(forged_master_der, parsed_master.public_key) {
    Ok(_) => abort("forged Master X.509 signature MUST fail ed25519_verify_strict")
    Err(e) => assert_eq(e.exit_code(), 3)
  }

  // Repeat init-ca returns the EXACT same pinned Master X.509 DER fingerprint!
  let anchor_repeat = cli
    .run_init_ca(
      "owner:charles",
      test_instance_id,
      admin_pk,
      test_utc_s,
      InitCaFault::NoInitFault,
    )
    .unwrap()
  assert_eq(anchor_repeat.der_sha256_hex, anchor.der_sha256_hex)

  // 2. Locked vault during tenant bootstrap leaves ZERO partial workspace!
  cli.vault.lock()
  let codex_seed = test_seed32("pfm-codex-writer")
  let codex_pk = @pki.ed25519_public_key_from_seed(codex_seed).unwrap()
  let quotas = default_cli_tenant_quotas()
  match
    cli.run_tenant_bootstrap(
      "pfm",
      "pfm",
      "pfm-codex",
      codex_pk,
      Some("/home/hoskinson/pfm"),
      quotas,
      test_utc_s,
    ) {
    Ok(_) => abort("locked vault must block tenant bootstrap")
    Err(e) => assert_eq(e.code, "VAULT_LOCKED")
  }
  assert_true(cli.workspace("pfm", "pfm") is None)

  // Unlock vault and bootstrap `pfm` with real X.509 Tenant CA (pathLen=0) & Codex holder leaf!
  cli.vault.unlock()
  let (t_rec, ws_rec, codex_leaf) = cli
    .run_tenant_bootstrap(
      "pfm",
      "pfm",
      "pfm-codex",
      codex_pk,
      Some("/home/hoskinson/pfm"),
      quotas,
      test_utc_s,
    )
    .unwrap()
  assert_eq(t_rec.coordinator_ca_path_len, 0)
  assert_eq(ws_rec.holder_epoch, 0L)
  assert_eq(ws_rec.kg_node_count, 0)
  assert_eq(ws_rec.kg_edge_count, 0)
  assert_eq(codex_leaf.chain_ders.length(), 3)

  // Public VerifierTrustContext verifies Codex's real 3-cert X.509 chain EVEN WHILE VAULT IS LOCKED!
  cli.vault.lock()
  let vctx_locked = cli.verifier_context().unwrap()
  assert_true(
    vctx_locked.verify_chain(
      codex_leaf.chain_ders,
      test_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    )
    is Ok(_),
  )
  cli.vault.unlock()

  // 3. Issue 6 PFM-MUSE reader seats (M1..M6) via real Coordinator CA with ZERO Master sign calls!
  let master_calls_before = cli.vault.sign_count_for_role(@pki.KeyRole::Master)
  let seat_quotas : @pki.CapQuotas = {
    ..quotas,
    tmpfs_bytes: 16_777_216L,
    tmpfs_inodes: 1_024L,
  }
  let seen_serials : Map[String, Bool] = Map([])
  let seen_digests : Map[String, Bool] = Map([])
  let mut m1_leaf : IssuedLeafCertificate? = None
  let mut m1_seed = test_seed32("seat-M1")

  for idx = 1; idx <= 6; idx = idx + 1 {
    let seat_id = "M" + idx.to_string()
    let seed = test_seed32("seat-" + seat_id)
    let sid = test_bytes16("pfm-seat-sid-" + seat_id)
    let seat_cap = @pki.build_pfm_reader_seat_cap(
      inst_bytes,
      "pfm",
      Some("pfm"),
      sid,
      seat_quotas,
    ).unwrap()
    let req = make_seat_request(
      inst_bytes,
      "pfm",
      "pfm",
      seat_id,
      "launch-pfm-r1",
      seed,
      seat_cap,
      test_utc_s,
    )
    let seat_leaf = cli
      .run_issue_seat("pfm", "pfm", req, seat_quotas, test_utc_s)
      .unwrap()
    assert_true(seen_serials.get(seat_leaf.serial_hex) is None)
    assert_true(seen_digests.get(seat_leaf.delivery_digest_hex) is None)
    seen_serials.set(seat_leaf.serial_hex, true)
    seen_digests.set(seat_leaf.delivery_digest_hex, true)
    assert_eq(seat_leaf.chain_ders.length(), 3)
    if idx == 1 {
      m1_leaf = Some(seat_leaf)
      m1_seed = seed
    }
  }
  assert_eq(seen_serials.length(), 6)
  assert_eq(seen_digests.length(), 6)
  assert_eq(
    cli.vault.sign_count_for_role(@pki.KeyRole::Master),
    master_calls_before,
  )

  // Forged seat PoP signature is cryptographically REJECTED by ed25519_verify_strict!
  let bad_seed = test_seed32("seat-M7-forged")
  let bad_sid = test_bytes16("pfm-seat-sid-M7")
  let bad_cap = @pki.build_pfm_reader_seat_cap(
    inst_bytes,
    "pfm",
    Some("pfm"),
    bad_sid,
    seat_quotas,
  ).unwrap()
  let bad_req = make_seat_request(
    inst_bytes,
    "pfm",
    "pfm",
    "M7",
    "launch-pfm-r1",
    bad_seed,
    bad_cap,
    test_utc_s,
  )
  match
    cli.run_issue_seat(
      "pfm",
      "pfm",
      { ..bad_req, enroll_signature: test_flip_byte(bad_req.enroll_signature, 0) },
      seat_quotas,
      test_utc_s,
    ) {
    Ok(_) => abort("forged seat PoP signature MUST be rejected")
    Err(e) => {
      assert_eq(e.code, "KEY_MISMATCH")
      assert_eq(e.exit_code(), 3)
    }
  }
  // Flipping 1 byte of a real issued seat X.509 DER signature fails ed25519_verify_strict directly!
  let m1_check = m1_leaf.unwrap()
  match
    verify_cert_der_signature_strict(
      test_flip_byte(m1_check.cert_der, m1_check.cert_der.length() - 1),
      @pki.parse_dreamscape_cert(t_rec.coordinator_ca_der).unwrap().public_key,
    ) {
    Ok(_) => abort("tampered seat X.509 DER signature MUST fail ed25519_verify_strict")
    Err(e) => {
      assert_eq(e.code, "SIGNATURE_INVALID")
      assert_eq(e.exit_code(), 3)
    }
  }

  // Replaying M1's consumed enrollment ticket MUST fail!
  let m1_cap = @pki.build_pfm_reader_seat_cap(
    inst_bytes,
    "pfm",
    Some("pfm"),
    test_bytes16("pfm-seat-sid-M1"),
    seat_quotas,
  ).unwrap()
  let m1_replay = make_seat_request(
    inst_bytes,
    "pfm",
    "pfm",
    "M1",
    "launch-pfm-r1",
    m1_seed,
    m1_cap,
    test_utc_s,
  )
  match
    cli.run_issue_seat("pfm", "pfm", m1_replay, seat_quotas, test_utc_s) {
    Ok(_) => abort("replayed ticket must be rejected")
    Err(e) => assert_eq(e.code, "ENROLLMENT_TICKET_REPLAYED")
  }

  // Seat requesting checkpoint privilege beyond reader profile MUST fail!
  let esc_sid = test_bytes16("pfm-seat-sid-M8")
  let esc_cap : @pki.CapPayload = {
    role: @pki.PkiRole::Session,
    instance_id: inst_bytes,
    tenant: Some("pfm"),
    namespace_str: Some("tenant:pfm/pfm"),
    session_id: Some(esc_sid),
    quotas: seat_quotas,
    rules: [
      {
        tenant: Some("pfm"),
        workspace: Some("pfm"),
        kind: @pki.ResourceKind::Workspace,
        resource_id: None,
        mask: @pki.PFM_READER_PROFILE_MASK | @pki.PKI_CAP_CHECKPOINT_WRITE,
      },
    ],
  }
  let esc_req = make_seat_request(
    inst_bytes,
    "pfm",
    "pfm",
    "M8",
    "launch-pfm-r1",
    test_seed32("seat-M8"),
    esc_cap,
    test_utc_s,
  )
  match cli.run_issue_seat("pfm", "pfm", esc_req, seat_quotas, test_utc_s) {
    Ok(_) => abort("seat requesting checkpoint must be denied")
    Err(e) => assert_eq(e.code, "ATTENUATION_VIOLATION")
  }

  // 4. Real PureEdDSA Certified Holder Transfer: PFM Codex -> PFM Muse (epoch 0 -> 1)!
  let muse_seed = test_seed32("pfm-muse-writer")
  let muse_pk = @pki.ed25519_public_key_from_seed(muse_seed).unwrap()
  let accept_cbor = encode_holder_accept_cbor(
    inst_bytes,
    "pfm",
    "pfm",
    1L,
    ws_rec.durable_anchor_head_hash,
    "pfm-muse",
    "xfer-pfm-0-to-1",
  )
  let accept_sig = sign_holder_accept_with_seed(muse_seed, accept_cbor).unwrap()
  let xfer_cbor = encode_holder_transfer_cbor(
    inst_bytes,
    "pfm",
    "pfm",
    0L,
    ws_rec.durable_anchor_head_hash,
    "pfm-muse",
    muse_pk,
    "xfer-pfm-0-to-1",
  )
  let out_sig = sign_holder_transfer_with_seed(codex_seed, xfer_cbor).unwrap()

  // Forged incoming acceptance signature MUST fail ed25519_verify_strict!
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws_rec.durable_anchor_head_hash,
      "pfm-muse",
      muse_pk,
      test_flip_byte(accept_sig, 0),
      Some(out_sig),
      false,
      "xfer-pfm-0-to-1",
      test_utc_s,
    ) {
    Ok(_) => abort("forged incoming accept sig must fail")
    Err(e) => assert_eq(e.code, "INCOMING_HOLDER_POP_FAILED")
  }
  // Forged outgoing transfer signature MUST fail ed25519_verify_strict!
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws_rec.durable_anchor_head_hash,
      "pfm-muse",
      muse_pk,
      accept_sig,
      Some(test_flip_byte(out_sig, 0)),
      false,
      "xfer-pfm-0-to-1",
      test_utc_s,
    ) {
    Ok(_) => abort("forged outgoing sig must fail")
    Err(e) => assert_eq(e.code, "OUTGOING_HOLDER_SIGNATURE_INVALID")
  }
  // Valid dual PureEdDSA transfer commits epoch 0 -> 1 and revokes Codex!
  let (ws_ep1, muse_leaf) = cli
    .run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws_rec.durable_anchor_head_hash,
      "pfm-muse",
      muse_pk,
      accept_sig,
      Some(out_sig),
      false,
      "xfer-pfm-0-to-1",
      test_utc_s,
    )
    .unwrap()
  assert_eq(ws_ep1.holder_epoch, 1L)
  assert_eq(ws_ep1.active_holder_id, "pfm-muse")
  assert_true(cli.leaf_by_sha256(codex_leaf.cert_der_sha256_hex).unwrap().revoked)
  assert_false(muse_leaf.revoked)

  // Replay of transfer nonce fails!
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      1L,
      ws_ep1.durable_anchor_head_hash,
      "pfm-claude",
      @pki.ed25519_public_key_from_seed(test_seed32("claude")).unwrap(),
      accept_sig,
      None,
      true,
      "xfer-pfm-0-to-1",
      test_utc_s,
    ) {
    Ok(_) => abort("replayed transfer nonce must fail")
    Err(e) => assert_eq(e.code, "TRANSFER_RECORD_REPLAYED")
  }

  // CA-override transfer (1 -> 2) works even after closing Muse's session!
  cli.close_session(muse_leaf.session_id_hex).unwrap()
  let claude_seed = test_seed32("pfm-claude-writer")
  let claude_pk = @pki.ed25519_public_key_from_seed(claude_seed).unwrap()
  let accept2 = encode_holder_accept_cbor(
    inst_bytes,
    "pfm",
    "pfm",
    2L,
    ws_ep1.durable_anchor_head_hash,
    "pfm-claude",
    "xfer-pfm-1-to-2-ca",
  )
  let accept2_sig = sign_holder_accept_with_seed(claude_seed, accept2).unwrap()
  let (ws_ep2, _) = cli
    .run_transfer_holder(
      "pfm",
      "pfm",
      1L,
      ws_ep1.durable_anchor_head_hash,
      "pfm-claude",
      claude_pk,
      accept2_sig,
      None,
      true,
      "xfer-pfm-1-to-2-ca",
      test_utc_s,
    )
    .unwrap()
  assert_eq(ws_ep2.holder_epoch, 2L)
  assert_eq(ws_ep2.active_holder_id, "pfm-claude")

  // 5. Real RB-08 renewal via @pki.EnrollmentRegistry::renew_session!
  let m1 = m1_leaf.unwrap()
  let m1_fresh_seed = test_seed32("seat-M1-renewed")
  let m1_fresh_pk = @pki.ed25519_public_key_from_seed(m1_fresh_seed).unwrap()
  let m1_fresh_spki = @pki.build_ed25519_spki_der(m1_fresh_pk).unwrap()
  let m1_renew_scope = m1.issuance_record.issued_scope
  let m1_renew_scope_sha = @pki.sha256(
    @pki.encode_cap_payload_cbor(m1_renew_scope).unwrap(),
  )
  let m1_prev_sha = @pki.hex_to_bytes(m1.cert_der_sha256_hex).unwrap()
  let renew_body : @pki.RenewalBody = {
    instance_id: inst_bytes,
    prev_cert_sha256: m1_prev_sha,
    new_spki_der: m1_fresh_spki,
    requested_scope_sha256: m1_renew_scope_sha,
    expires_utc_s: test_utc_s + 120L,
  }
  let renew_sig = @pki.sign_renewal_proof_with_seed(m1_fresh_seed, renew_body).unwrap()

  // Forged renewal PoP signature MUST be rejected by ed25519_verify_strict!
  match
    cli.run_renew_leaf(
      m1.cert_der_sha256_hex,
      renew_body,
      test_flip_byte(renew_sig, 0),
      m1_renew_scope,
      test_utc_s,
    ) {
    Ok(_) => abort("forged renewal PoP must be rejected")
    Err(e) => {
      assert_eq(e.code, "KEY_MISMATCH")
      assert_eq(e.exit_code(), 3)
    }
  }
  // Locked vault blocks renewal!
  cli.vault.lock()
  match
    cli.run_renew_leaf(
      m1.cert_der_sha256_hex,
      renew_body,
      renew_sig,
      m1_renew_scope,
      test_utc_s,
    ) {
    Ok(_) => abort("locked vault must block renewal")
    Err(e) => assert_eq(e.code, "VAULT_LOCKED")
  }
  cli.vault.unlock()
  let renewed_m1 = cli
    .run_renew_leaf(
      m1.cert_der_sha256_hex,
      renew_body,
      renew_sig,
      m1_renew_scope,
      test_utc_s,
    )
    .unwrap()
  assert_true(renewed_m1.cert_der_sha256_hex != m1.cert_der_sha256_hex)
  assert_eq(renewed_m1.lease_id, "")
  // Prior M1 issuance record deactivated (`RB-08`)!
  assert_false(
    cli.enrollment_registry.has_active_issuance(m1.cert_der_sha256_hex),
  )
  assert_true(
    cli.enrollment_registry.has_active_issuance(renewed_m1.cert_der_sha256_hex),
  )

  // Closing renewed M1 session permanently disables renewal!
  cli.close_session(renewed_m1.session_id_hex).unwrap()
  let m1_v3_seed = test_seed32("seat-M1-v3")
  let m1_v3_spki = @pki.build_ed25519_spki_der(
    @pki.ed25519_public_key_from_seed(m1_v3_seed).unwrap(),
  ).unwrap()
  let renew_v3 : @pki.RenewalBody = {
    instance_id: inst_bytes,
    prev_cert_sha256: @pki.hex_to_bytes(renewed_m1.cert_der_sha256_hex).unwrap(),
    new_spki_der: m1_v3_spki,
    requested_scope_sha256: m1_renew_scope_sha,
    expires_utc_s: test_utc_s + 120L,
  }
  let renew_v3_sig = @pki.sign_renewal_proof_with_seed(m1_v3_seed, renew_v3).unwrap()
  match
    cli.run_renew_leaf(
      renewed_m1.cert_der_sha256_hex,
      renew_v3,
      renew_v3_sig,
      m1_renew_scope,
      test_utc_s,
    ) {
    Ok(_) => abort("closed session renewal must fail")
    Err(e) => assert_eq(e.code, "RENEWAL_SESSION_CLOSED")
  }

  // 6. Real disk persistence & reload of TrustStore + EnrollmentRegistry across restart!
  let auth_dir = "/tmp/selune-v030-mig-fs-pki"
  ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-pki"]))
  cli.persist_authority_to_dir(auth_dir).unwrap()
  let (reloaded_ts, reloaded_reg, reloaded_vctx) = load_persisted_authority_from_dir(
    auth_dir,
  ).unwrap()
  assert_eq(
    reloaded_ts.active_anchor_fingerprints()[0],
    anchor.der_sha256_hex,
  )
  assert_false(reloaded_reg.has_active_issuance(m1.cert_der_sha256_hex))
  assert_true(
    reloaded_vctx.verify_chain(
      renewed_m1.chain_ders,
      test_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    )
    is Ok(_),
  )
  ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-pki"]))

  // 7. Hygiene audit + CLI parser checks.
  let hygiene = cli.audit_service_state_hygiene()
  assert_true(hygiene.clean)
  assert_eq(hygiene.private_key_count, 0)
  assert_eq(hygiene.legacy_owner_ack_count, 0)
  assert_eq(hygiene.external_script_ref_count, 0)
  assert_true(hygiene.inspected_record_count >= 8)

  assert_eq(
    parse_v030_cli_command(["init-ca", "--vault-profile", "dreamscape-master"]).unwrap(),
    NativeV030CliCommand::CmdInitCa("dreamscape-master"),
  )
  match
    parse_v030_cli_command([
      "tenant", "bootstrap", "--tenant", "pfm", "--workspace", "pfm", "--holder",
      "pfm-muse", "--owner-ack", "{\"sig\":\"hmac\"}",
    ]) {
    Ok(_) => abort("legacy --owner-ack must be rejected in v0.3.0 CLI")
    Err(e) => {
      assert_eq(e.code, "LEGACY_OWNER_ACK_FORBIDDEN_IN_V030")
      assert_eq(e.exit_code(), 3)
    }
  }
  match
    parse_v030_cli_command([
      "cert", "renew", "--tenant", "pfm", "--session", "s1", "--legacy-lease",
      "old-lease-json",
    ]) {
    Ok(_) => abort("--legacy-lease must fail with exit 5")
    Err(e) => {
      assert_eq(e.code, "LEGACY_LEASE_FORBIDDEN_IN_V030")
      assert_eq(e.exit_code(), 5)
    }
  }
  match
    parse_v030_cli_command([
      "init-ca", "--vault-profile", "default", "--python-helper", "dreamscape-init.py",
    ]) {
    Ok(_) => abort("Python helper must be rejected in v0.3.0 CLI")
    Err(e) => {
      assert_eq(e.code, "EXTERNAL_SCRIPT_FORBIDDEN_IN_V030")
      assert_eq(e.exit_code(), 2)
    }
  }
}

///|
test "DMT-021: cold-restart crash recovery reconstructs tenant:default from durable marker and detects K15 tamper" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)

  let eng_cold = make_test_engine()
  let _ = eng_cold.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailDuringWorkspaceImport(1),
  )
  match
    eng_cold.admit_mutation(
      MutationCredential::LegacyHmacOwnerAck("n", sha256_hex("h"), "pin"),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      false,
      test_utc_s * 1000L,
    ) {
    Ok(_) => abort("quiesced migration must block mutations")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_QUIESCED")
      assert_eq(e.exit_code(), 1)
    }
  }
  eng_cold.simulate_cold_restart()
  let rec_pre = eng_cold.recover_after_crash().unwrap()
  assert_eq(rec_pre.active_mode, AuthorityFormatMode::V020Active)
  assert_true(rec_pre.shadow_resumable)

  let drifted : LegacyV02StateTree = {
    ..snapshot,
    state_dir: "/home/hoskinson/.local/share/dreamscape-drifted",
  }
  match
    eng_cold.migrate_shadow_and_cutover(
      drifted,
      make_owner_approval(drifted),
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("drifted resume after cold restart must fail")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_INPUT_DRIFT")
      assert_eq(e.exit_code(), 2)
    }
  }

  let _ = eng_cold.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailAfterAtomicRenameBeforeCleanup,
  )
  eng_cold.simulate_cold_restart()
  assert_true(eng_cold.tenant(DEFAULT_TENANT_ID) is None)

  let rec_post = eng_cold.recover_after_crash().unwrap()
  assert_eq(rec_post.active_mode, AuthorityFormatMode::V030Active)
  assert_true(rec_post.cutover_complete)
  assert_eq(rec_post.verified_workspace_count, 4)

  let (tid, pfm_ws) = eng_cold.resolve_workspace_scope(None, "pfm", true).unwrap()
  assert_eq(tid, DEFAULT_TENANT_ID)
  assert_eq(pfm_ws.parity.k15_holder_epoch, 1L)
  assert_eq(eng_cold.tenant(DEFAULT_TENANT_ID).unwrap().workspaces.length(), 4)

  match
    eng_cold.admit_mutation(
      MutationCredential::LegacyHmacOwnerAck(
        "nonce-cold",
        sha256_hex("hmac"),
        "pin",
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "pin",
      @contracts.CAP_CHECKPOINT,
      false,
      test_utc_s * 1000L,
    ) {
    Ok(_) => abort("legacy HMAC must fail after cold restart")
    Err(e) => assert_eq(e.exit_code(), 3)
  }
  match
    eng_cold.admit_mutation(
      MutationCredential::LegacyV02Lease(
        "lease-v020-pfm-m1",
        "pfm",
        sha256_hex("mac"),
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      test_utc_s * 1000L,
    ) {
    Ok(_) => abort("legacy lease must fail after cold restart")
    Err(e) => assert_eq(e.exit_code(), 5)
  }

  eng_cold.store.inject_tamper_for_test(
    "tenants/default/workspaces/ws-selune-crypto/k15_events.json",
    "{\"tampered\":true}",
  )
  match eng_cold.recover_after_crash() {
    Ok(_) => abort("tampered K15 log must fail closed on recovery")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }
}

///|
test "DMT-021 & DMT-029: legacy snapshot negative controls and tenant-scoped audit isolation" {
  let snapshot = build_canonical_four_workspace_fixture()

  match verify_legacy_snapshot(snapshot, false) {
    Ok(_) => abort("unauthorized reader must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_READER_UNAUTHORIZED")
      assert_eq(e.exit_code(), 3)
    }
  }

  let pfm = snapshot.workspaces[0]
  let bad_auth_ws : LegacyWorkspaceSnapshot = {
    ..pfm,
    authority_db: Some({
      ..pfm.authority_db.unwrap(),
      payload: "TAMPERED_PAYLOAD",
    }),
  }
  match verify_legacy_snapshot({ ..snapshot, workspaces: [bad_auth_ws] }, true) {
    Ok(_) => abort("tampered authority payload must fail")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }

  let bad_k15_ws : LegacyWorkspaceSnapshot = {
    ..pfm,
    k15_head: Some({
      ..pfm.k15_head.unwrap(),
      mac_verified_by_owner_reader: false,
    }),
  }
  match verify_legacy_snapshot({ ..snapshot, workspaces: [bad_k15_ws] }, true) {
    Ok(_) => abort("unverified K15 MAC must fail")
    Err(e) => {
      assert_eq(e.code, "UNVERIFIED_LEGACY_K15_HEAD")
      assert_eq(e.exit_code(), 3)
    }
  }

  match verify_legacy_snapshot({ ..snapshot, workspaces: [pfm, pfm] }, true) {
    Ok(_) => abort("duplicate workspace ID must fail")
    Err(e) => {
      assert_eq(e.code, "DUPLICATE_WORKSPACE_ID")
      assert_eq(e.exit_code(), 2)
    }
  }

  let eng = make_test_engine()
  let _ = eng
    .migrate_shadow_and_cutover(
      snapshot,
      make_owner_approval(snapshot),
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()
  let _ = eng
    .bootstrap_named_tenant({
      tenant_id: "alpha",
      workspace_id: "ws-alpha",
      holder_id: "alpha-coord",
      mount_path: "/mnt/ai-scratch/tenants/alpha",
      mount_dev_id: 201L,
      mount_is_tmpfs: true,
      mount_noswap: true,
      mount_is_private: true,
      mount_symlink_free: true,
      origin_dir: None,
      issuer_vault_handle_id: "vh-alpha-ca",
      issuer_public_key_hex: sha256_hex("pub-alpha-ca"),
      limits: default_tenant_limits(),
    })
    .unwrap()
  let alpha_receipts = eng.audit.receipts_for_tenant("alpha")
  let default_receipts = eng.audit.receipts_for_tenant(DEFAULT_TENANT_ID)
  assert_eq(alpha_receipts.length(), 1)
  assert_true(default_receipts.length() >= 1)
  for r in alpha_receipts {
    assert_eq(r.tenant_id, "alpha")
    assert_false(contains_prohibited_secret_material(r.request_digest_hex))
  }
}

///|
fn populate_real_v020_tree_on_disk(state_dir : String) -> Unit {
  @ramdisk.mkdir_p(state_dir + "/workspaces/pfm", mode=0o700).unwrap()
  @ramdisk.mkdir_p(state_dir + "/workspaces/ws-selune-crypto", mode=0o700).unwrap()
  @ramdisk.mkdir_p(state_dir + "/workspaces/ws-jenevelle-v2", mode=0o700).unwrap()
  @ramdisk.mkdir_p(
    state_dir + "/workspaces/ws-selunecraft-jenevelle",
    mode=0o700,
  ).unwrap()
  @ramdisk.mkdir_p(state_dir + "/staged", mode=0o700).unwrap()
  @ramdisk.mkdir_p(state_dir + "/owner_auth", mode=0o700).unwrap()
  @ramdisk.mkdir_p(state_dir + "/broker", mode=0o700).unwrap()

  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/authority.sqlite",
    str_to_utf8("REAL_ON_DISK_PFM_AUTHORITY_BYTES_V020"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/kg.sqlite",
    str_to_utf8("REAL_ON_DISK_PFM_KG_BYTES_V020"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/pfm/k15_events.json",
    str_to_utf8("{\"workspace\":\"pfm\",\"epoch\":1,\"holder\":\"pfm-muse\"}"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/staged/pfm.reg",
    str_to_utf8("origin=/home/hoskinson/pfm\n"),
    mode=0o600,
  ).unwrap()

  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selune-crypto/authority.sqlite",
    str_to_utf8("REAL_ON_DISK_CRYPTO_AUTHORITY_BYTES_V020"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selune-crypto/kg.sqlite",
    str_to_utf8("REAL_ON_DISK_CRYPTO_KG_BYTES_93KB_FIXTURE_V020"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selune-crypto/k15_events.json",
    str_to_utf8("{\"workspace\":\"ws-selune-crypto\",\"epoch\":0}"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/staged/ws-selune-crypto.reg",
    str_to_utf8("origin=/home/hoskinson/selune-crypto\n"),
    mode=0o600,
  ).unwrap()

  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-jenevelle-v2/authority.sqlite",
    str_to_utf8("REAL_ON_DISK_JENEVELLE_AUTHORITY_BYTES_V020"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-jenevelle-v2/kg.sqlite",
    str_to_utf8("REAL_ON_DISK_JENEVELLE_KG_BYTES_V020"),
    mode=0o600,
  ).unwrap()

  @ramdisk.write_file_bytes_sync(
    state_dir + "/workspaces/ws-selunecraft-jenevelle/kg.sqlite",
    str_to_utf8("REAL_ON_DISK_SELUNECRAFT_KG_BYTES_V020"),
    mode=0o600,
  ).unwrap()

  // Populate real legacy HMAC key, nonces, broker key, and live leases (MUST be excluded!).
  @ramdisk.write_file_bytes_sync(
    state_dir + "/owner_auth/signing.key",
    str_to_utf8("LEGACY_HMAC_SIGNING_SECRET_DO_NOT_MIGRATE"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/owner_auth/consumed_nonces.json",
    str_to_utf8("[\"nonce-1\",\"nonce-2\"]"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/broker/broker.key",
    str_to_utf8("LEGACY_BROKER_KEY_DO_NOT_MIGRATE"),
    mode=0o600,
  ).unwrap()
  @ramdisk.write_file_bytes_sync(
    state_dir + "/broker/state.json",
    str_to_utf8("{\"leases\":[\"lease-v020-pfm-m1\"]}"),
    mode=0o600,
  ).unwrap()
}

///|
test "RB-02 & DMT-021/DMT-029: REAL on-disk POSIX shadow cutover, restart recovery, legacy refusal, and real X.509 admission" {
  let state_dir = "/tmp/selune-v030-mig-fs-cutover"
  ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-cutover"]))
  populate_real_v020_tree_on_disk(state_dir)

  // Before cutover: on-disk mode is V020Active!
  assert_false(is_v030_cutover_active_on_disk(state_dir))
  assert_eq(
    read_active_format_mode_from_disk(state_dir),
    AuthorityFormatMode::V020Active,
  )

  // 1. Real on-disk interrupted-import crash: marker NOT published, mode remains V020Active!
  match
    execute_filesystem_shadow_cutover(
      state_dir,
      test_instance_id,
      "owner:charles",
      [],
      fault_point=MigrationFaultPoint::FailDuringWorkspaceImport(1),
    ) {
    Ok(_) => abort("expected injected crash during disk import")
    Err(e) => assert_eq(e.code, "CRASH_INJECTED_DURING_IMPORT")
  }
  assert_false(is_v030_cutover_active_on_disk(state_dir))
  let rec1 = recover_filesystem_cutover(state_dir).unwrap()
  assert_eq(rec1.active_mode, AuthorityFormatMode::V020Active)
  assert_false(rec1.cutover_complete)
  assert_true(rec1.shadow_resumable)

  // 2. Real on-disk interrupted-activation crash (after temp marker fsync, before atomic rename)!
  match
    execute_filesystem_shadow_cutover(
      state_dir,
      test_instance_id,
      "owner:charles",
      [],
      fault_point=MigrationFaultPoint::FailAfterMarkerTempWriteBeforeAtomicRename,
    ) {
    Ok(_) => abort("expected injected crash before atomic rename")
    Err(e) => assert_eq(e.code, "CRASH_INJECTED_BEFORE_ATOMIC_RENAME")
  }
  assert_true(@ramdisk.path_exists(state_dir + "/" + FORMAT_MARKER_TMP_PATH))
  assert_false(is_v030_cutover_active_on_disk(state_dir))
  let rec2 = recover_filesystem_cutover(state_dir).unwrap()
  assert_eq(rec2.active_mode, AuthorityFormatMode::V020Active)
  assert_true(rec2.orphan_temp_marker_cleaned)
  assert_false(@ramdisk.path_exists(state_dir + "/" + FORMAT_MARKER_TMP_PATH))

  // 3. Real on-disk atomic shadow cutover completes across all 4 workspaces!
  let receipt = execute_filesystem_shadow_cutover(
    state_dir,
    test_instance_id,
    "owner:charles",
    [],
    fault_point=MigrationFaultPoint::NoFault,
  ).unwrap()
  assert_eq(receipt.active_mode, AuthorityFormatMode::V030Active)
  assert_eq(receipt.workspaces.length(), 4)
  assert_eq(receipt.excluded_legacy_secret_files_detected.length(), 4)
  assert_true(is_valid_sha256_hex(receipt.marker_digest_hex))

  // Reconstruct active format mode strictly from disk (simulating fresh process restart)!
  assert_true(is_v030_cutover_active_on_disk(state_dir))
  assert_eq(
    read_active_format_mode_from_disk(state_dir),
    AuthorityFormatMode::V030Active,
  )
  assert_eq(
    read_active_format_mode_from_disk_strict(state_dir).unwrap(),
    AuthorityFormatMode::V030Active,
  )

  // Verify real on-disk SHA-256 parity between v0.2.0 source and migrated v0.3.0 files!
  let src_pfm_auth_sha = @ramdisk.sha256_file_hex(
    state_dir + "/workspaces/pfm/authority.sqlite",
  ).unwrap()
  let dst_pfm_auth_sha = @ramdisk.sha256_file_hex(
    state_dir + "/tenants/default/workspaces/pfm/authority.sqlite",
  ).unwrap()
  assert_eq(dst_pfm_auth_sha, src_pfm_auth_sha)

  let src_crypto_kg_sha = @ramdisk.sha256_file_hex(
    state_dir + "/workspaces/ws-selune-crypto/kg.sqlite",
  ).unwrap()
  let dst_crypto_kg_sha = @ramdisk.sha256_file_hex(
    state_dir + "/tenants/default/workspaces/ws-selune-crypto/kg.sqlite",
  ).unwrap()
  assert_eq(dst_crypto_kg_sha, src_crypto_kg_sha)

  // Verify legacy secret files were NOT copied into tenants/default/!
  assert_false(@ramdisk.path_exists(state_dir + "/tenants/default/signing.key"))
  assert_false(@ramdisk.path_exists(state_dir + "/tenants/default/broker.key"))
  assert_false(
    @ramdisk.path_exists(state_dir + "/tenants/default/consumed_nonces.json"),
  )
  assert_true(@ramdisk.is_file(state_dir + "/tenants/default/broker.json"))

  // 4. Post-cutover legacy HMAC & legacy lease MUST be refused on disk!
  match
    enforce_post_cutover_legacy_guard_on_disk(
      state_dir,
      MutationCredential::LegacyHmacOwnerAck("n1", sha256_hex("mac"), "pin"),
    ) {
    Ok(_) => abort("on-disk post-cutover legacy HMAC must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_HMAC_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 3)
    }
  }
  match
    enforce_post_cutover_legacy_guard_on_disk(
      state_dir,
      MutationCredential::LegacyV02Lease("l1", "pfm", sha256_hex("lmac")),
    ) {
    Ok(_) => abort("on-disk post-cutover legacy lease must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_LEASE_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 5)
    }
  }

  // 5. Real on-disk X.509 v3 DER + PureEdDSA PoP admission succeeds, while forged PoP fails!
  let (_, vctx, real_leaf, leaf_seed) = test_build_real_pki_default_leaf(
    DEFAULT_TENANT_ID, "pfm", "disk-admit",
  )
  let (pop_payload, pop_sig) = sign_mutation_pop_with_seed(
    leaf_seed, DEFAULT_TENANT_ID, "pfm", "flush", "disk-req-1",
  ).unwrap()
  let rev_map : Map[String, Bool] = Map([])
  let verified = admit_mutation_on_disk(
    state_dir,
    vctx,
    rev_map,
    MutationCredential::X509VerifiedLeaf(
      real_leaf.chain_ders,
      pop_payload,
      pop_sig,
      None,
    ),
    DEFAULT_TENANT_ID,
    "pfm",
    "flush",
    @contracts.CAP_FLUSH,
    test_utc_s * 1000L + 5_000L,
  ).unwrap()
  assert_eq(verified.leaf.der_sha256_hex, real_leaf.cert_der_sha256_hex)

  // Forged PoP signature on disk fails cryptographically!
  match
    admit_mutation_on_disk(
      state_dir,
      vctx,
      rev_map,
      MutationCredential::X509VerifiedLeaf(
        real_leaf.chain_ders,
        pop_payload,
        test_flip_byte(pop_sig, 0),
        None,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      test_utc_s * 1000L + 5_000L,
    ) {
    Ok(_) => abort("forged PoP on disk must fail")
    Err(e) => assert_eq(e.exit_code(), 3)
  }

  // 6. Restart recovery verifies all 4 workspaces and detects on-disk tampering fail-closed!
  let rec_ok = recover_filesystem_cutover(state_dir).unwrap()
  assert_eq(rec_ok.active_mode, AuthorityFormatMode::V030Active)
  assert_true(rec_ok.cutover_complete)
  assert_eq(rec_ok.verified_workspace_count, 4)

  // Tamper migrated pfm/authority.sqlite on disk -> strict mode & recovery fail closed!
  @ramdisk.write_file_bytes_sync(
    state_dir + "/tenants/default/workspaces/pfm/authority.sqlite",
    str_to_utf8("TAMPERED_ON_DISK_AUTHORITY"),
    mode=0o600,
  ).unwrap()
  match read_active_format_mode_from_disk_strict(state_dir) {
    Ok(_) => abort("tampered migrated file on disk must fail closed")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }
  match recover_filesystem_cutover(state_dir) {
    Ok(_) => abort("recovery must detect tampered migrated file on disk")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }

  ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-cutover"]))
}

///|
test "RB-02: corrupt format_version.v030.marker on disk STILL evaluates V030Active fail-closed" {
  let state_dir = "/tmp/selune-v030-mig-fs-corrupt-marker"
  ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-corrupt-marker"]))
  @ramdisk.mkdir_p(state_dir, mode=0o700).unwrap()
  defer ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", "/tmp/selune-v030-mig-fs-corrupt-marker"]))

  // Before any marker exists, disk reports V020Active and cutover inactive.
  assert_eq(read_active_format_mode_from_disk(state_dir), AuthorityFormatMode::V020Active)
  assert_false(is_v030_cutover_active_on_disk(state_dir))

  // Write a corrupted/truncated `format_version.v030.marker` on disk.
  @ramdisk.write_file_bytes_sync(
    state_dir + "/" + FORMAT_MARKER_PATH,
    str_to_utf8("format_version=0.3.0\ncorrupt_truncated_garbage_no_digest\n"),
    mode=0o600,
  ).unwrap()

  // Strict check MUST fail closed with an error.
  match read_active_format_mode_from_disk_strict(state_dir) {
    Ok(_) => abort("corrupt format_version.v030.marker must fail strict read")
    Err(e) => assert_eq(e.exit_code(), 1)
  }

  // Non-strict active-mode query & boolean guard MUST STILL treat the corrupt marker
  // as V030Active so legacy v0.2.0 paths NEVER silently re-open on marker corruption!
  assert_eq(read_active_format_mode_from_disk(state_dir), AuthorityFormatMode::V030Active)
  assert_true(is_v030_cutover_active_on_disk(state_dir))

  // On-disk legacy guard MUST also refuse legacy credentials when marker is corrupt.
  match
    enforce_post_cutover_legacy_guard_on_disk(
      state_dir,
      MutationCredential::LegacyHmacOwnerAck("n-corrupt", sha256_hex("mac"), "pin"),
    ) {
    Ok(_) => abort("corrupt marker must fail closed on legacy HMAC guard")
    Err(e) => assert_eq(e.exit_code(), 1)
  }
}
