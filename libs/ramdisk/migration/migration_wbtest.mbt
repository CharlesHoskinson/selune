///|
/// Comprehensive whitebox test suite for `hoskinson/agentic_ramdisk/migration`
/// verifying `DMT-021`, `DMT-022`, `DMT-029`, and `DMT-030`:
/// - FIPS 180-4 SHA-256 vectors & strict identifier/secret-hygiene checks
/// - 4-workspace legacy fixture (`pfm`, `ws-selune-crypto`, `ws-jenevelle-v2`,
///   `ws-selunecraft-jenevelle`) digest parity and secret exclusion (`DMT-029`)
/// - Interrupted-import and interrupted-activation crash recovery (`DMT-021`)
/// - Post-cutover legacy HMAC `--owner-ack` and `--lease` rejection (`DMT-021`)
/// - Explicit read-only v0.2.0 inspection mode (`DMT-021`)
/// - DirectCli same-UID boundary disclosure and hostile-tenant refusal (`DMT-022`)
/// - Zero-Python native vault CLI lifecycle: init-ca, bootstrap, 6-seat batch,
///   certified holder transfer 0->1, renewal, locked vault, and adapters (`DMT-030`)

///|
let test_instance_id : String = "0123456789abcdef0123456789abcdef"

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
    approved_at_ms: 1796000000000L,
  }
}

///|
fn make_valid_x509_leaf(
  tenant_id : String,
  caps : UInt64,
  lease_id : String?,
  lease_fresh : Bool,
  revoked : Bool,
) -> MutationCredential {
  let scope : @contracts.CertScope = {
    instance_id_hex: test_instance_id,
    tenant_id,
    namespace_prefix: "tenant:" + tenant_id + "/*",
    role: @contracts.CertRole::SessionLeaf,
    path_len: -1,
    capability_mask: caps,
    limits: {
      max_bytes: 33554432L,
      max_inodes: 2048L,
      max_pinned_generations: 8,
      max_lease_turns: 20,
      max_lease_tokens: 32000L,
      max_lease_ttl_ms: 900000L,
    },
    not_before_ms: 1796000000000L,
    not_after_ms: 1796000900000L,
  }
  MutationCredential::X509SessionLeaf(
    scope,
    sha256_hex("x509-leaf-cert-" + tenant_id),
    true,
    lease_id,
    lease_fresh,
    revoked,
  )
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

  // Verify legacy secret artifacts were explicitly excluded.
  assert_true(res.excluded.owner_hmac_key_excluded)
  assert_eq(res.excluded.consumed_nonces_excluded, 3)
  assert_true(res.excluded.legacy_broker_key_excluded)
  assert_eq(res.excluded.legacy_leases_excluded, 2)
  assert_eq(res.excluded.legacy_projections_rebuilt_from_ssd, 4)

  // Verify zero secret leakage in durable v0.3.0 store.
  match engine.audit_zero_legacy_secrets_in_v030() {
    Ok(checked) => assert_true(checked >= 10)
    Err(e) => abort("secret audit failed: " + e.message)
  }

  // Verify default tenant exists with fresh broker (0 imported leases) and all
  // 4 workspaces with exact IDs, authority/KG/K15 digest parity, and rebuilt 0400 projections.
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

  // Re-running migration after cutover must be refused.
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

  // Unqualified ID lookup fails outside explicit compatibility mode.
  match engine.resolve_workspace_scope(None, "pfm", false) {
    Ok(_) => abort("unqualified ID must fail without compat mode")
    Err(e) => {
      assert_eq(e.code, "UNQUALIFIED_ID_REQUIRES_COMPAT_MODE")
      assert_eq(e.exit_code(), 2)
    }
  }
  // Unqualified ID resolves to tenant:default ONLY in explicit compat mode.
  match engine.resolve_workspace_scope(None, "pfm", true) {
    Ok((tid, ws)) => {
      assert_eq(tid, DEFAULT_TENANT_ID)
      assert_eq(ws.workspace_id, "pfm")
    }
    Err(e) => abort("explicit compat lookup failed: " + e.message)
  }

  // Capture pfm parity before bootstrapping two new named tenants.
  let pfm_before = engine
    .resolve_workspace_scope(Some(DEFAULT_TENANT_ID), "pfm", false)
    .unwrap().1.parity

  // Bootstrap named tenant 1 (`pfm-prod`) and named tenant 2 (`crypto-prod`).
  let limits : @contracts.TenantLimits = {
    max_bytes: 67108864L,
    max_inodes: 4096L,
    max_pinned_generations: 10,
    max_lease_turns: 30,
    max_lease_tokens: 64000L,
    max_lease_ttl_ms: 1800000L,
  }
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

  // Idempotent retry succeeds; changed origin is refused.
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

  // Verify all 4 default workspaces were NOT rebound or modified.
  let def_t = engine.tenant(DEFAULT_TENANT_ID).unwrap()
  assert_eq(def_t.workspaces.length(), 4)
  assert_eq(def_t.workspaces.get("pfm").unwrap().parity, pfm_before)

  // Moving a default workspace into a named tenant without separate owner approval is refused.
  match
    engine.migrate_default_workspace_to_named_tenant("pfm", "pfm-prod", None) {
    Ok(_) => abort("cross-tenant move without approval must fail")
    Err(e) => {
      assert_eq(e.code, "CROSS_TENANT_REBIND_DENIED")
      assert_eq(e.exit_code(), 3)
    }
  }
  // With explicit digest-bound owner approval, cross-tenant migration succeeds.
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
        approved_at_ms: 1796000010000L,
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

  // Crash mid-import after importing 2 of 4 workspaces (index 1).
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

  // Crash recovery observes v0.2.0 still active and shadow state resumable.
  let rec = engine.recover_after_crash().unwrap()
  assert_eq(rec.active_mode, AuthorityFormatMode::V020Active)
  assert_false(rec.cutover_complete)
  assert_true(rec.shadow_resumable)

  // Attempting to resume with a changed snapshot must be rejected (MIGRATION_INPUT_DRIFT).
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

  // Resume with exact approved snapshot: completes cleanly and activates v0.3.0.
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

  // Also test crash before shadow manifest fsync and during projection rebuild.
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

  // Case A: Crash AFTER temp marker fsync, BEFORE atomic rename.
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

  // Resume finishes atomic activation cleanly.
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

  // Case B: Crash IMMEDIATELY AFTER atomic rename, BEFORE shadow cleanup.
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

  // Case C: Tampering with a committed v0.3.0 artifact causes fail-closed recovery error.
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
test "DMT-021: post-cutover legacy HMAC --owner-ack and --lease rejection vs valid X.509 admission and rollback gates" {
  let snapshot = build_canonical_four_workspace_fixture()
  let approval = make_owner_approval(snapshot)
  let engine = make_test_engine()

  // First test clean pre-cutover rollback after interrupted import.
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

  // Now complete atomic cutover cleanly.
  let _ = engine
    .migrate_shadow_and_cutover(
      snapshot,
      approval,
      true,
      false,
      MigrationFaultPoint::NoFault,
    )
    .unwrap()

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
      1796000100000L,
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
      1796000100000L,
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
      1796000100000L,
    ) {
    Ok(_) => abort("legacy combined credential must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_HMAC_AND_LEASE_REJECTED_POST_CUTOVER")
      assert_eq(e.exit_code(), 3)
    }
  }
  assert_eq(engine.post_cutover_writes(), 0L)

  // 4. Valid X.509 leaf without registered fresh v0.3.0 lease fails exit 5.
  match
    engine.admit_mutation(
      make_valid_x509_leaf(
        DEFAULT_TENANT_ID,
        @contracts.CAP_CHECKPOINT | @contracts.CAP_FLUSH,
        Some("unregistered-lease"),
        true,
        false,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      1796000100000L,
    ) {
    Ok(_) => abort("unregistered lease must fail exit 5")
    Err(e) => {
      assert_eq(e.code, "V030_LEASE_FRESHNESS_DENIED")
      assert_eq(e.exit_code(), 5)
    }
  }

  // 5. Revoked X.509 leaf with stale lease fails exit 3 (auth before freshness).
  match
    engine.admit_mutation(
      make_valid_x509_leaf(
        DEFAULT_TENANT_ID,
        @contracts.CAP_FLUSH,
        None,
        false,
        true,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      1796000100000L,
    ) {
    Ok(_) => abort("revoked leaf must fail exit 3")
    Err(e) => {
      assert_eq(e.code, "X509_ADMISSION_DENIED")
      assert_eq(e.exit_code(), 3)
    }
  }

  // 6. Register fresh v0.3.0 lease in default broker -> valid X.509 mutation succeeds!
  engine.register_v030_lease(DEFAULT_TENANT_ID, "lease-v030-pfm-01").unwrap()
  let rcpt = engine
    .admit_mutation(
      make_valid_x509_leaf(
        DEFAULT_TENANT_ID,
        @contracts.CAP_FLUSH,
        Some("lease-v030-pfm-01"),
        true,
        false,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      1796000100000L,
    )
    .unwrap()
  assert_eq(rcpt.outcome_code, 0)
  assert_eq(engine.post_cutover_writes(), 1L)

  // 7. Post-cutover direct rollback is refused; requires owner-reviewed export/restore.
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
      approved_at_ms: 1796000200000L,
    })
    .unwrap()
  assert_eq(restore_rcpt.outcome_code, 0)
  assert_eq(engine.active_mode(), AuthorityFormatMode::V020Active)
}

///|
test "DMT-021: read-only v0.2.0 inspection mode, quiesce guard, tamper checks, and SSD fallback" {
  let snapshot = build_canonical_four_workspace_fixture()

  // Implicit inspection without compat flag is refused.
  match inspect_v020_readonly(snapshot, false, true) {
    Ok(_) => abort("implicit v0.2.0 inspection must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_COMPAT_MODE_REQUIRED")
      assert_eq(e.exit_code(), 3)
    }
  }
  // Explicit read-only v0.2.0 inspection lists all 4 workspaces and digests.
  let view = inspect_v020_readonly(snapshot, true, true).unwrap()
  assert_eq(view.format_version, FORMAT_VERSION_V020)
  assert_true(view.read_only)
  assert_eq(view.workspaces.length(), 4)
  assert_eq(view.excluded_secret_artifact_count, 7) // 1 hmac + 1 broker + 3 nonces + 2 leases

  let list_json = execute_v020_readonly_op(
    snapshot,
    true,
    true,
    V020InspectOp::ListWorkspaces,
  ).unwrap()
  assert_true(str_contains_substr(list_json, "ws-selunecraft-jenevelle"))
  assert_true(str_contains_substr(list_json, "\"read_only\":true"))

  // All mutations under read-only v0.2.0 inspection are unconditionally denied.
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

  // Unquiesced legacy snapshot is refused.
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

  // Non-noswap mount fails closed when allow_ssd_fallback=false, succeeds with SSD fallback when true.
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
  // 1. DirectCli MUST refuse MultiTenantHostile and report same-UID boundary.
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

  // 2. DirectCli admits trusted local single-owner use and explicitly discloses same-UID boundary.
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
  assert_true(
    str_contains_substr(
      render_deployment_status_json(ok_direct),
      "Direct CLI mode operates under the caller's UID",
    ),
  )

  // 3. IsolatedDaemon rejects service UID colliding with tenant UID.
  let bad_daemon_uid : DeploymentProfileConfig = {
    mode: @contracts.DeploymentMode::IsolatedDaemon,
    trust_profile: TenantTrustProfile::MultiTenantHostile,
    service_uid: 990,
    tenants: [
      {
        tenant_id: "pfm",
        uid: 990, // collides with service_uid!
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

  // 4. IsolatedDaemon rejects two hostile tenants sharing one UID.
  let bad_hostile_shared : DeploymentProfileConfig = {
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
        uid: 2001, // collides with pfm!
        has_isolated_tmpfs: true,
        signer_isolated: true,
      },
    ],
  }
  match validate_deployment_profile(bad_hostile_shared) {
    Ok(_) => abort("hostile tenants sharing UID must be refused")
    Err((e, _)) => {
      assert_eq(e.code, "HOSTILE_TENANT_UID_COLLISION")
      assert_eq(e.exit_code(), 3)
    }
  }

  // 5. Properly isolated multi-tenant daemon passes with full isolation.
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
  assert_eq(ok_daemon.exit_code, 0)

  // 6. Fleet rejects unenrolled host and admits enrolled host.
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
  assert_true(ok_fleet.hostile_tenant_isolation)
}

///|
test "DMT-030: representative vault provider adapters and WebAuthn/prehash/permission rejections" {
  // Valid representative providers.
  assert_true(
    VaultSignerAdapter::new(
      VaultBackendKind::OwnerVaultCli("dreamscape-signer"),
      false,
    )
    is Ok(_),
  )
  assert_true(
    VaultSignerAdapter::new(VaultBackendKind::OsKeyring("dreamscape-ca"), false)
    is Ok(_),
  )
  assert_true(
    VaultSignerAdapter::new(
      VaultBackendKind::YubiKeyPivPkcs11("9a", true),
      false,
    )
    is Ok(_),
  )
  assert_true(
    VaultSignerAdapter::new(
      VaultBackendKind::AwsKms(
        "arn:aws:kms:us-east-1:123456789012:key/ed25519",
        "v1",
        "ED25519_SHA_512:RAW",
      ),
      false,
    )
    is Ok(_),
  )
  assert_true(
    VaultSignerAdapter::new(
      VaultBackendKind::GcpKms(
        "projects/p/locations/g/keyRings/r/cryptoKeys/k/cryptoKeyVersions/1",
        "EC_SIGN_ED25519",
      ),
      false,
    )
    is Ok(_),
  )
  assert_true(
    VaultSignerAdapter::new(
      VaultBackendKind::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o400,
        false,
        0,
        990,
      ),
      false,
    )
    is Ok(_),
  )

  // Rejected providers: WebAuthn, non-raw PIV, prehash KMS, symlink/0644 file.
  match
    VaultSignerAdapter::new(VaultBackendKind::WebAuthnFido2Only, false) {
    Ok(_) => abort("WebAuthn must not be accepted as X.509 TBS signer")
    Err(e) => {
      assert_eq(e.code, "WEBAUTHN_CANNOT_SIGN_X509_TBS")
      assert_eq(e.exit_code(), 3)
    }
  }
  match
    VaultSignerAdapter::new(
      VaultBackendKind::YubiKeyPivPkcs11("9a", false),
      false,
    ) {
    Ok(_) => abort("non-raw PIV must fail")
    Err(e) => assert_eq(e.code, "VAULT_RAW_ED25519_UNSUPPORTED")
  }
  match
    VaultSignerAdapter::new(
      VaultBackendKind::AwsKms("arn:aws:kms:k", "v1", "ED25519_PREHASH"),
      false,
    ) {
    Ok(_) => abort("prehashed AWS KMS must fail")
    Err(e) => assert_eq(e.code, "VAULT_RAW_ED25519_UNSUPPORTED")
  }
  match
    VaultSignerAdapter::new(
      VaultBackendKind::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o644,
        false,
        0,
        990,
      ),
      false,
    ) {
    Ok(_) => abort("0644 signer file must fail")
    Err(e) => assert_eq(e.code, "SIGNER_KEY_FILE_PERMISSIONS_INVALID")
  }
  match
    VaultSignerAdapter::new(
      VaultBackendKind::RootOwnedFile(
        "/etc/dreamscape/signer.key",
        0o400,
        true,
        0,
        990,
      ),
      false,
    ) {
    Ok(_) => abort("symlink signer file must fail")
    Err(e) => assert_eq(e.code, "SIGNER_KEY_FILE_SYMLINK_REFUSED")
  }
}

///|
test "DMT-030: zero-Python native vault CLI workflow (init, locked vault, bootstrap, 6-seat batch, transfer 0->1, renewal, hygiene)" {
  // Start with a LOCKED vault to prove fail-closed zero-partial behavior.
  let vault = VaultSignerAdapter::new(
    VaultBackendKind::OwnerVaultCli("dreamscape-master"),
    true,
  ).unwrap()
  let cli = NativeCliWorkflow::new(vault)

  // 1. Locked vault blocks init-ca with zero pinned anchor.
  match
    cli.run_init_ca(
      "owner:charles",
      test_instance_id,
      InitCaFault::NoInitFault,
    ) {
    Ok(_) => abort("locked vault must block init-ca")
    Err(e) => {
      assert_eq(e.code, "VAULT_LOCKED")
      assert_eq(e.exit_code(), 1)
    }
  }
  assert_true(cli.pinned_master() is None)

  // Unlock vault, inject crash after key creation before pin, then resume idempotently.
  cli.vault.set_locked(false)
  match
    cli.run_init_ca(
      "owner:charles",
      test_instance_id,
      InitCaFault::CrashAfterKeyCreationBeforePin,
    ) {
    Ok(_) => abort("expected crash before pin")
    Err(e) => assert_eq(e.code, "INIT_CA_CRASH_BEFORE_PIN")
  }
  assert_true(cli.pinned_master() is None)
  assert_true(cli.pending_init() is Some(_))

  let anchor = cli
    .run_init_ca("owner:charles", test_instance_id, InitCaFault::NoInitFault)
    .unwrap()
  assert_true(cli.pending_init() is None)
  assert_true(is_valid_sha256_hex(anchor.master_der_sha256_hex))
  // Repeat init-ca returns the exact same pinned fingerprint.
  let anchor_repeat = cli
    .run_init_ca("owner:charles", test_instance_id, InitCaFault::NoInitFault)
    .unwrap()
  assert_eq(anchor_repeat.master_der_sha256_hex, anchor.master_der_sha256_hex)

  // 2. Locked vault during tenant bootstrap leaves ZERO partial workspace.
  cli.vault.set_locked(true)
  let limits : @contracts.TenantLimits = {
    max_bytes: 67108864L,
    max_inodes: 4096L,
    max_pinned_generations: 10,
    max_lease_turns: 30,
    max_lease_tokens: 64000L,
    max_lease_ttl_ms: 1800000L,
  }
  let codex_pub = sha256_hex("pfm-codex-writer-key")
  match
    cli.run_tenant_bootstrap(
      "pfm",
      "pfm",
      "pfm-codex",
      codex_pub,
      Some("/home/hoskinson/pfm"),
      limits,
      1796000000000L,
    ) {
    Ok(_) => abort("locked vault must block tenant bootstrap")
    Err(e) => assert_eq(e.code, "VAULT_LOCKED")
  }
  assert_true(cli.workspace("pfm", "pfm") is None)

  // Unlock vault and bootstrap `pfm` cleanly.
  cli.vault.set_locked(false)
  let (t_rec, ws_rec, codex_leaf) = cli
    .run_tenant_bootstrap(
      "pfm",
      "pfm",
      "pfm-codex",
      codex_pub,
      Some("/home/hoskinson/pfm"),
      limits,
      1796000000000L,
    )
    .unwrap()
  assert_eq(t_rec.coordinator_ca_path_len, 0)
  assert_eq(ws_rec.holder_epoch, 0L)
  assert_eq(ws_rec.kg_node_count, 0)
  assert_eq(ws_rec.kg_edge_count, 0)
  assert_true(is_valid_sha256_hex(ws_rec.durable_anchor_head_hash))

  // 3. Issue 6 PFM-MUSE reader seats (M1..M6) with ZERO Master CA sign calls!
  let master_calls_before = cli.vault.master_sign_calls()
  let seat_limits : @contracts.TenantLimits = {
    ..limits,
    max_bytes: 16777216L,
    max_inodes: 1024L,
  }
  let seen_serials : Map[String, Bool] = Map([])
  let seen_digests : Map[String, Bool] = Map([])
  let mut m1_serial = ""

  for idx = 1; idx <= 6; idx = idx + 1 {
    let seat_id = "M" + idx.to_string()
    let session_id = "pfm-M" + idx.to_string() + "-r1-20261130"
    let ticket : EnrollmentTicket = {
      ticket_id: "tkt-pfm-" + seat_id,
      tenant_id: "pfm",
      workspace_id: "pfm",
      seat_id,
      session_id,
      candidate_public_key_hex: sha256_hex("pfm-seat-key-" + seat_id),
      expires_at_ms: 1796000600000L,
      launch_revoked: false,
    }
    let seat_leaf = cli
      .run_issue_seat(
        ticket,
        @contracts.CAP_READER_PROFILE_MASK,
        seat_limits,
        1796000010000L,
      )
      .unwrap()
    assert_true(seen_serials.get(seat_leaf.serial_hex) is None)
    assert_true(seen_digests.get(seat_leaf.delivery_digest_hex) is None)
    seen_serials.set(seat_leaf.serial_hex, true)
    seen_digests.set(seat_leaf.delivery_digest_hex, true)
    if idx == 1 {
      m1_serial = seat_leaf.serial_hex
    }
  }
  assert_eq(seen_serials.length(), 6)
  assert_eq(seen_digests.length(), 6)
  // ZERO Master sign calls during the entire 6-seat batch!
  assert_eq(cli.vault.master_sign_calls(), master_calls_before)

  // Ticket replay and seat privilege escalation must be denied.
  match
    cli.run_issue_seat(
      {
        ticket_id: "tkt-pfm-M1",
        tenant_id: "pfm",
        workspace_id: "pfm",
        seat_id: "M1",
        session_id: "pfm-M1-replay",
        candidate_public_key_hex: sha256_hex("replay-key"),
        expires_at_ms: 1796000600000L,
        launch_revoked: false,
      },
      @contracts.CAP_READER_PROFILE_MASK,
      seat_limits,
      1796000010000L,
    ) {
    Ok(_) => abort("replayed ticket must be rejected")
    Err(e) => assert_eq(e.code, "ENROLLMENT_TICKET_REPLAYED")
  }
  match
    cli.run_issue_seat(
      {
        ticket_id: "tkt-pfm-bad-cap",
        tenant_id: "pfm",
        workspace_id: "pfm",
        seat_id: "M7",
        session_id: "pfm-M7",
        candidate_public_key_hex: sha256_hex("m7-key"),
        expires_at_ms: 1796000600000L,
        launch_revoked: false,
      },
      @contracts.CAP_READER_PROFILE_MASK | @contracts.CAP_CHECKPOINT,
      seat_limits,
      1796000010000L,
    ) {
    Ok(_) => abort("seat requesting checkpoint must be denied")
    Err(e) => assert_eq(e.code, "SEAT_CAPABILITY_ATTENUATION_VIOLATION")
  }

  // 4. Certified holder transfer: PFM Codex -> PFM Muse (epoch 0 -> 1).
  let muse_pub = sha256_hex("pfm-muse-writer-key")
  // Reject stale epoch and stale head first.
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      9L,
      ws_rec.durable_anchor_head_hash,
      "pfm-muse",
      muse_pub,
      true,
      false,
      "xfer-bad-epoch",
      1796000020000L,
    ) {
    Ok(_) => abort("stale epoch must fail")
    Err(e) => assert_eq(e.code, "STALE_HOLDER_EPOCH")
  }
  let (ws_ep1, muse_leaf) = cli
    .run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws_rec.durable_anchor_head_hash,
      "pfm-muse",
      muse_pub,
      true,
      false,
      "xfer-pfm-0-to-1",
      1796000020000L,
    )
    .unwrap()
  assert_eq(ws_ep1.holder_epoch, 1L)
  assert_eq(ws_ep1.active_holder_id, "pfm-muse")
  assert_true(ws_ep1.durable_anchor_head_hash != ws_rec.durable_anchor_head_hash)
  // Outgoing Codex writer leaf is immediately revoked!
  assert_true(cli.leaf(codex_leaf.serial_hex).unwrap().revoked)
  assert_false(muse_leaf.revoked)

  // Replay of transfer nonce is rejected.
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      1L,
      ws_ep1.durable_anchor_head_hash,
      "pfm-claude",
      sha256_hex("pfm-claude-key"),
      true,
      false,
      "xfer-pfm-0-to-1",
      1796000030000L,
    ) {
    Ok(_) => abort("replayed transfer must fail")
    Err(e) => assert_eq(e.code, "TRANSFER_RECORD_REPLAYED")
  }

  // 5. Renewal: revoked Codex leaf rejected; key reuse rejected; locked vault rejected; fresh key succeeds; closed session rejected.
  match
    cli.run_renew_leaf(
      codex_leaf.serial_hex,
      sha256_hex("codex-fresh"),
      1796000040000L,
    ) {
    Ok(_) => abort("revoked leaf renewal must fail")
    Err(e) => assert_eq(e.code, "RENEWAL_CERT_REVOKED")
  }
  match
    cli.run_renew_leaf(
      m1_serial,
      sha256_hex("pfm-seat-key-M1"),
      1796000040000L,
    ) {
    Ok(_) => abort("reusing same key on renewal must fail")
    Err(e) => assert_eq(e.code, "RENEWAL_REQUIRES_FRESH_KEY")
  }
  cli.vault.set_locked(true)
  match
    cli.run_renew_leaf(
      m1_serial,
      sha256_hex("pfm-seat-key-M1-v2"),
      1796000040000L,
    ) {
    Ok(_) => abort("locked vault must block renewal")
    Err(e) => assert_eq(e.code, "VAULT_LOCKED")
  }
  cli.vault.set_locked(false)
  let renewed_m1 = cli
    .run_renew_leaf(
      m1_serial,
      sha256_hex("pfm-seat-key-M1-v2"),
      1796000040000L,
    )
    .unwrap()
  assert_true(renewed_m1.serial_hex != m1_serial)
  assert_eq(renewed_m1.lease_id, "") // fresh recall required

  // Closing session disables renewal permanently.
  cli.close_session(renewed_m1.session_id).unwrap()
  match
    cli.run_renew_leaf(
      renewed_m1.serial_hex,
      sha256_hex("pfm-seat-key-M1-v3"),
      1796000050000L,
    ) {
    Ok(_) => abort("closed session renewal must fail")
    Err(e) => assert_eq(e.code, "RENEWAL_SESSION_CLOSED")
  }

  // 6. Verify ZERO private keys, ZERO legacy owner-ack JSON, ZERO Python scripts in service state!
  let hygiene = cli.audit_service_state_hygiene()
  assert_true(hygiene.clean)
  assert_eq(hygiene.private_key_count, 0)
  assert_eq(hygiene.legacy_owner_ack_count, 0)
  assert_eq(hygiene.external_script_ref_count, 0)
  assert_true(hygiene.inspected_record_count >= 8)

  // 7. Native CLI command parser accepts pure v0.3.0 commands and rejects legacy --owner-ack & Python scripts.
  assert_eq(
    parse_v030_cli_command(["init-ca", "--vault-profile", "dreamscape-master"]).unwrap(),
    NativeV030CliCommand::CmdInitCa("dreamscape-master"),
  )
  assert_eq(
    parse_v030_cli_command([
      "tenant", "migrate-v02", "--tenant", "default", "--source", "/home/hoskinson/.local/share/dreamscape",
    ]).unwrap(),
    NativeV030CliCommand::CmdTenantMigrateV02(
      "default",
      "/home/hoskinson/.local/share/dreamscape",
    ),
  )
  assert_eq(
    parse_v030_cli_command([
      "cert", "transfer-holder", "--tenant", "pfm", "--workspace", "pfm", "--incoming-cert",
      "muse.pem", "--expected-epoch", "0",
    ]).unwrap(),
    NativeV030CliCommand::CmdCertTransferHolder("pfm", "pfm", "muse.pem", 0L),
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

  // 1. Mid-import crash + full cold restart wiping volatile memory.
  let eng_cold = make_test_engine()
  let _ = eng_cold.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailDuringWorkspaceImport(1),
  )
  // During quiesced migration before restart, mutations are blocked.
  match
    eng_cold.admit_mutation(
      make_valid_x509_leaf(
        DEFAULT_TENANT_ID,
        @contracts.CAP_FLUSH,
        None,
        true,
        false,
      ),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      false,
      1796000100000L,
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

  // Even after cold restart (in-memory shadow_progress = None), drifted retry is rejected via durable SHADOW_INTENT_PATH.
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

  // Resume through atomic rename and crash immediately before cleanup, then full cold restart!
  let _ = eng_cold.migrate_shadow_and_cutover(
    snapshot,
    approval,
    true,
    false,
    MigrationFaultPoint::FailAfterAtomicRenameBeforeCleanup,
  )
  eng_cold.simulate_cold_restart()
  assert_true(eng_cold.tenant(DEFAULT_TENANT_ID) is None)

  // Recovery reconstructs tenant:default with all 4 workspaces strictly from durable state + marker.
  let rec_post = eng_cold.recover_after_crash().unwrap()
  assert_eq(rec_post.active_mode, AuthorityFormatMode::V030Active)
  assert_true(rec_post.cutover_complete)
  assert_eq(rec_post.verified_workspace_count, 4)

  let (tid, pfm_ws) = eng_cold.resolve_workspace_scope(None, "pfm", true).unwrap()
  assert_eq(tid, DEFAULT_TENANT_ID)
  assert_eq(pfm_ws.parity.k15_holder_epoch, 1L)
  assert_eq(eng_cold.tenant(DEFAULT_TENANT_ID).unwrap().workspaces.length(), 4)

  // Cold-restarted v0.3.0 engine STILL rejects legacy HMAC and legacy lease post-cutover!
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
      1796000100000L,
    ) {
    Ok(_) => abort("legacy HMAC must fail after cold restart")
    Err(e) => assert_eq(e.exit_code(), 3)
  }
  match
    eng_cold.admit_mutation(
      MutationCredential::LegacyV02Lease("lease-v020-pfm-m1", "pfm", sha256_hex("mac")),
      DEFAULT_TENANT_ID,
      "pfm",
      "flush",
      @contracts.CAP_FLUSH,
      true,
      1796000100000L,
    ) {
    Ok(_) => abort("legacy lease must fail after cold restart")
    Err(e) => assert_eq(e.exit_code(), 5)
  }

  // Tampering with K15 durable log is caught fail-closed on recovery!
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

  // Unauthorized legacy reader refused.
  match verify_legacy_snapshot(snapshot, false) {
    Ok(_) => abort("unauthorized reader must fail")
    Err(e) => {
      assert_eq(e.code, "LEGACY_READER_UNAUTHORIZED")
      assert_eq(e.exit_code(), 3)
    }
  }

  // Tampered authority DB SHA-256 refused.
  let pfm = snapshot.workspaces[0]
  let bad_auth_ws : LegacyWorkspaceSnapshot = {
    ..pfm,
    authority_db: Some({
      ..pfm.authority_db.unwrap(),
      payload: "TAMPERED_PAYLOAD",
    }),
  }
  let bad_auth_snap : LegacyV02StateTree = {
    ..snapshot,
    workspaces: [bad_auth_ws],
  }
  match verify_legacy_snapshot(bad_auth_snap, true) {
    Ok(_) => abort("tampered authority payload must fail")
    Err(e) => {
      assert_eq(e.code, "MIGRATION_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 1)
    }
  }

  // Unverified legacy K15 MAC refused.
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

  // Duplicate workspace IDs refused.
  match verify_legacy_snapshot({ ..snapshot, workspaces: [pfm, pfm] }, true) {
    Ok(_) => abort("duplicate workspace ID must fail")
    Err(e) => {
      assert_eq(e.code, "DUPLICATE_WORKSPACE_ID")
      assert_eq(e.exit_code(), 2)
    }
  }

  // Owner approval bound to wrong snapshot digest refused.
  let eng = make_test_engine()
  let bad_appr : OwnerSnapshotApproval = {
    ..make_owner_approval(snapshot),
    snapshot_digest_hex: sha256_hex("wrong-snapshot"),
  }
  match
    eng.migrate_shadow_and_cutover(
      snapshot,
      bad_appr,
      true,
      false,
      MigrationFaultPoint::NoFault,
    ) {
    Ok(_) => abort("wrong approval digest must fail")
    Err(e) => {
      assert_eq(e.code, "OWNER_APPROVAL_DIGEST_MISMATCH")
      assert_eq(e.exit_code(), 3)
    }
  }

  // Verify tenant-scoped audit isolation across tenant:default and tenant:alpha.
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
test "DMT-030: vault role confinement, locked-vault local verify, quota attenuation, CA-override transfer, and CLI --legacy-lease denial" {
  let vault = VaultSignerAdapter::new(
    VaultBackendKind::OwnerVaultCli("dreamscape-prod"),
    false,
  ).unwrap()

  // SessionLeaf handle cannot sign certificates; MasterCa handle cannot sign session leaves.
  let leaf_h = vault
    .create_or_resume("leaf-test", @contracts.CertRole::SessionLeaf)
    .unwrap()
  match vault.sign(leaf_h.handle_id, SignPurpose::IssueSessionLeaf, str_to_utf8("tbs")) {
    Ok(_) => abort("SessionLeaf must not sign certificates")
    Err(e) => {
      assert_eq(e.code, "VAULT_PURPOSE_DENIED_FOR_ROLE")
      assert_eq(e.exit_code(), 3)
    }
  }
  let master_h = vault
    .create_or_resume("master-test", @contracts.CertRole::MasterCa)
    .unwrap()
  match vault.sign(master_h.handle_id, SignPurpose::IssueSessionLeaf, str_to_utf8("tbs")) {
    Ok(_) => abort("MasterCa must not directly mint session leaves")
    Err(e) => assert_eq(e.code, "VAULT_PURPOSE_DENIED_FOR_ROLE")
  }

  // Local verification succeeds even while vault is LOCKED (`DMT-002`, `DMT-030`).
  let tbs = str_to_utf8("MASTER_SELF_SIGNED_TBS_CANONICAL")
  let sig = vault.sign(master_h.handle_id, SignPurpose::MasterSelfSign, tbs).unwrap()
  vault.set_locked(true)
  assert_true(
    verify_vault_signature_locally(
      master_h.handle_id,
      master_h.public_key_hex,
      SignPurpose::MasterSelfSign,
      tbs,
      sig,
    ),
  )
  match vault.sign(master_h.handle_id, SignPurpose::MasterSelfSign, tbs) {
    Ok(_) => abort("locked vault must deny signing")
    Err(e) => assert_eq(e.code, "VAULT_LOCKED")
  }

  // Full workflow: quota attenuation, expired/revoked ticket, transfer negative controls + CA override.
  vault.set_locked(false)
  let cli = NativeCliWorkflow::new(vault)
  let _ = cli
    .run_init_ca("owner:charles", test_instance_id, InitCaFault::NoInitFault)
    .unwrap()
  let limits = default_tenant_limits()
  let (_, ws0, _) = cli
    .run_tenant_bootstrap(
      "pfm",
      "pfm",
      "pfm-codex",
      sha256_hex("codex-k"),
      None,
      limits,
      1796000000000L,
    )
    .unwrap()

  // Seat exceeding parent quota is denied with exit 4 (`QuotaExceeded`).
  match
    cli.run_issue_seat(
      {
        ticket_id: "tkt-quota-overflow",
        tenant_id: "pfm",
        workspace_id: "pfm",
        seat_id: "M9",
        session_id: "pfm-M9",
        candidate_public_key_hex: sha256_hex("m9-k"),
        expires_at_ms: 1796000600000L,
        launch_revoked: false,
      },
      @contracts.CAP_READER_PROFILE_MASK,
      { ..limits, max_bytes: limits.max_bytes + 1L },
      1796000010000L,
    ) {
    Ok(_) => abort("seat exceeding tenant quota must fail")
    Err(e) => {
      assert_eq(e.code, "SEAT_LIMIT_ATTENUATION_VIOLATION")
      assert_eq(e.exit_code(), 4)
    }
  }

  // Revoked launch ticket denied with exit 3.
  match
    cli.run_issue_seat(
      {
        ticket_id: "tkt-revoked",
        tenant_id: "pfm",
        workspace_id: "pfm",
        seat_id: "M10",
        session_id: "pfm-M10",
        candidate_public_key_hex: sha256_hex("m10-k"),
        expires_at_ms: 1796000600000L,
        launch_revoked: true,
      },
      @contracts.CAP_READER_PROFILE_MASK,
      limits,
      1796000010000L,
    ) {
    Ok(_) => abort("revoked launch ticket must fail")
    Err(e) => {
      assert_eq(e.code, "ENROLLMENT_TICKET_REVOKED_OR_EXPIRED")
      assert_eq(e.exit_code(), 3)
    }
  }

  // Transfer negative controls: stale head, failed PoP, same public key.
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      sha256_hex("stale-head"),
      "pfm-muse",
      sha256_hex("muse-k"),
      true,
      false,
      "xfer-stale-head",
      1796000020000L,
    ) {
    Ok(_) => abort("stale K15 head must fail")
    Err(e) => assert_eq(e.code, "STALE_K15_HEAD")
  }
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws0.durable_anchor_head_hash,
      "pfm-muse",
      sha256_hex("muse-k"),
      false,
      false,
      "xfer-bad-pop",
      1796000020000L,
    ) {
    Ok(_) => abort("unverified incoming PoP must fail")
    Err(e) => assert_eq(e.code, "INCOMING_HOLDER_POP_FAILED")
  }
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws0.durable_anchor_head_hash,
      "pfm-muse",
      sha256_hex("codex-k"),
      true,
      false,
      "xfer-same-key",
      1796000020000L,
    ) {
    Ok(_) => abort("same public key must fail")
    Err(e) => assert_eq(e.code, "TRANSFER_SAME_PUBLIC_KEY")
  }

  // Transfer 0->1 normally, close epoch-1 holder session, verify normal transfer fails while CA-override succeeds (1->2)!
  let (ws1, muse_leaf) = cli
    .run_transfer_holder(
      "pfm",
      "pfm",
      0L,
      ws0.durable_anchor_head_hash,
      "pfm-muse",
      sha256_hex("muse-k"),
      true,
      false,
      "xfer-0-1",
      1796000020000L,
    )
    .unwrap()
  cli.close_session(muse_leaf.session_id).unwrap()
  match
    cli.run_transfer_holder(
      "pfm",
      "pfm",
      1L,
      ws1.durable_anchor_head_hash,
      "pfm-claude",
      sha256_hex("claude-k"),
      true,
      false,
      "xfer-1-2-no-override",
      1796000030000L,
    ) {
    Ok(_) => abort("closed outgoing holder without CA override must fail")
    Err(e) => assert_eq(e.code, "OUTGOING_HOLDER_TRANSFER_DENIED")
  }
  let (ws2, claude_leaf) = cli
    .run_transfer_holder(
      "pfm",
      "pfm",
      1L,
      ws1.durable_anchor_head_hash,
      "pfm-claude",
      sha256_hex("claude-k"),
      true,
      true, // Authorized Tenant CA override!
      "xfer-1-2-ca-override",
      1796000030000L,
    )
    .unwrap()
  assert_eq(ws2.holder_epoch, 2L)
  assert_eq(ws2.active_holder_id, "pfm-claude")
  assert_true(cli.leaf(muse_leaf.serial_hex).unwrap().revoked)
  assert_false(claude_leaf.revoked)

  // CLI parser rejects --legacy-lease with exit 5.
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
}
