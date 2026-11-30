///|
/// Comprehensive whitebox test suite for `hoskinson/agentic_ramdisk/tenant_store`
/// covering `DMT-010`, `DMT-011`, `DMT-012`, `DMT-013`, `DMT-016`, `DMT-025`,
/// `DMT-026`, `DMT-027`, and `DMT-028`.

///|
let test_instance_hex : String = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
fn ts_test_hex(seed : String) -> String {
  @ramdisk.sha256_hex("ts-test:" + seed)
}

///|
fn ts_test_limits(
  max_bytes? : Int64 = 67_108_864L,
  max_inodes? : Int64 = 4096L,
  max_pinned_generations? : Int = 16,
  max_lease_turns? : Int = 30,
  max_lease_tokens? : Int64 = 64_000L,
  max_lease_ttl_ms? : Int64 = 1_800_000L,
) -> @contracts.TenantLimits {
  {
    max_bytes,
    max_inodes,
    max_pinned_generations,
    max_lease_turns,
    max_lease_tokens,
    max_lease_ttl_ms,
  }
}

///|
fn ts_make_caller(
  tenant_id : String,
  namespace_prefix : String,
  uid : Int,
  role : @contracts.CertRole,
  capability_mask : UInt64,
  seed : String,
  session_id? : String = "sess-1",
  launch_id? : String = "launch-1",
  limits? : @contracts.TenantLimits = ts_test_limits(),
  not_before_ms? : Int64 = 1_000_000L,
  not_after_ms? : Int64 = 9_000_000_000L,
) -> CallerIdentity {
  {
    principal_uid: uid,
    scope: {
      instance_id_hex: test_instance_hex,
      tenant_id,
      namespace_prefix,
      role,
      path_len: match role {
        @contracts.MasterCa => 3
        @contracts.TeamCa => 2
        @contracts.TenantCa => 1
        @contracts.CoordinatorCa => 0
        @contracts.SessionLeaf => 0
      },
      capability_mask,
      limits,
      not_before_ms,
      not_after_ms,
    },
    cert_der_sha256: ts_test_hex("cert:" + seed),
    spki_sha256: ts_test_hex("spki:" + seed),
    session_id,
    launch_id,
  }
}

///|
fn ts_all_tenant_caps() -> UInt64 {
  @contracts.CAP_CONTEXT_RECALL |
  @contracts.CAP_CONTEXT_HYDRATE_READ |
  @contracts.CAP_CONTEXT_HYDRATE_PUBLISH |
  @contracts.CAP_KG_QUERY |
  @contracts.CAP_KG_INGEST |
  @contracts.CAP_CHECKPOINT |
  @contracts.CAP_FENCE |
  @contracts.CAP_HANDOFF |
  @contracts.CAP_FLUSH |
  @contracts.CAP_TENANT_BOOTSTRAP
}

///|
fn ts_mk_test_root(tag : String) -> (String, String) {
  let nonce = @ramdisk.getpid().to_string() +
    "_" +
    @ramdisk.clock_monotonic_ns().to_string()
  let base = "/tmp/selune-v030-tenant-store-wbtest/" + tag + "_" + nonce
  let state_dir = @ramdisk.path_join(base, "ssd_state")
  let mounts_dir = @ramdisk.path_join(base, "tmpfs_mounts")
  match @ramdisk.mkdir_p(state_dir, mode=0o700) {
    Err(e) => abort("failed creating test state_dir: " + e.message())
    Ok(_) => ()
  }
  match @ramdisk.mkdir_p(mounts_dir, mode=0o700) {
    Err(e) => abort("failed creating test mounts_dir: " + e.message())
    Ok(_) => ()
  }
  (base, state_dir)
}

///|
fn ts_cleanup_dir(path : String) -> Unit {
  if path.length() > 16 {
    ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", path]))
  }
}

///|
fn ts_make_mount_slot(
  base : String,
  tenant_id : String,
  uid : Int,
  max_bytes? : Int64 = 67_108_864L,
  max_inodes? : Int64 = 4096L,
) -> TenantMountRegistration {
  let mpath = @ramdisk.path_join(
    @ramdisk.path_join(base, "tmpfs_mounts"),
    tenant_id,
  )
  match @ramdisk.mkdir_p(mpath, mode=0o700) {
    Err(e) => abort("failed mkdir mount slot: " + e.message())
    Ok(_) => ()
  }
  let st = match @ramdisk.stat_mount(mpath) {
    Err(e) => abort("failed stat_mount: " + e.message())
    Ok(s) => s
  }
  let mnt_id = match @ramdisk.stat_mount_id(mpath) {
    Err(e) => abort("failed stat_mount_id: " + e.message())
    Ok(id) => id
  }
  let noswap_supported = match @ramdisk.verify_mount_noswap(mpath) {
    Ok(v) => v
    Err(_) => false
  }
  {
    tenant_id,
    mount_path: mpath,
    expected_dev_id: st.dev_id,
    expected_mnt_id: mnt_id,
    expected_fs_magic: st.fs_magic,
    require_noswap: noswap_supported,
    require_tmpfs: st.is_tmpfs,
    registered_uid: uid,
    max_bytes,
    max_inodes,
  }
}

///|
/// Builds a deterministic Crypto research KG fixture whose portable SQLite
/// snapshot exceeds 93 KB (`DMT-027`, `DMT-028`).
fn ts_build_crypto_kg_fixture(
  workspace_id : String,
  node_count : Int,
  rev_tag : String,
) -> @ramdisk.KgSnapshotImport {
  let classes : Array[@ramdisk.OntClassInput] = [
    {
      class_id: "CryptoConcept",
      parent_class_id: None,
      extra_parents: [],
      rank_cert: Some(2L),
    },
    {
      class_id: "ProtocolPrimitive",
      parent_class_id: Some("CryptoConcept"),
      extra_parents: [],
      rank_cert: Some(1L),
    },
    {
      class_id: "SecurityProof",
      parent_class_id: Some("CryptoConcept"),
      extra_parents: [],
      rank_cert: Some(1L),
    },
  ]
  let relations : Array[@ramdisk.OntRelationInput] = [
    {
      rel_name: "dependsOn",
      domain_class: "CryptoConcept",
      range_class: "CryptoConcept",
      min_card: 0,
      max_card: 1000,
    },
    {
      rel_name: "verifiedBy",
      domain_class: "ProtocolPrimitive",
      range_class: "SecurityProof",
      min_card: 0,
      max_card: 1000,
    },
  ]
  let nodes : Array[@ramdisk.KgNodeInput] = []
  let edges : Array[@ramdisk.KgEdgeInput] = []
  let entity_types : Array[@ramdisk.OntEntityTypeInput] = []
  let pad = "deterministic-crypto-knowledge-graph-payload-ed25519-rfc8032-cbor-rfc8949-smt-sha256-proof-artifact-segment"
  for i = 0; i < node_count; i = i + 1 {
    let is_proof = i % 3 == 2
    let nid = "crypto:node:" + i.to_string()
    let kind = if is_proof { "SecurityProof" } else { "ProtocolPrimitive" }
    nodes.push({
      node_id: nid,
      kind,
      label: kind + "-" + rev_tag + "-" + i.to_string() + "-" + pad,
      community_id: Some("comm-" + (i % 5).to_string()),
      god_rank: Some(1.0 / (i + 1).to_double()),
      source_id: "selune://crypto/fixture/" + rev_tag + "/doc-" + i.to_string() + "/" + pad,
      source_rev: rev_tag + "-sha256-" + ts_test_hex(rev_tag + ":" + i.to_string()),
      trust_class: @ramdisk.VerifiedReceipt,
    })
    entity_types.push({ entity_id: nid, class_id: kind })
  }
  for i = 0; i < node_count; i = i + 1 {
    let src = "crypto:node:" + i.to_string()
    let dst = "crypto:node:" + ((i + 1) % node_count).to_string()
    edges.push({
      src_id: src,
      rel: "dependsOn",
      dst_id: dst,
      source_id: "selune://crypto/fixture/" + rev_tag + "/edge-" + i.to_string() + "/" + pad,
      source_rev: rev_tag + "-edge-" + ts_test_hex("e:" + rev_tag + ":" + i.to_string()),
      trust_class: @ramdisk.VerifiedReceipt,
    })
    if i % 3 != 2 {
      let proof_idx = if i + 2 < node_count {
        i + (2 - i % 3)
      } else {
        2
      }
      if proof_idx < node_count {
        edges.push({
          src_id: src,
          rel: "verifiedBy",
          dst_id: "crypto:node:" + proof_idx.to_string(),
          source_id: "selune://crypto/fixture/" + rev_tag + "/ver-" + i.to_string() + "/" + pad,
          source_rev: rev_tag + "-ver-" + ts_test_hex("v:" + rev_tag + ":" + i.to_string()),
          trust_class: @ramdisk.VerifiedReceipt,
        })
      }
    }
  }
  {
    workspace_id,
    schema_version: @ramdisk.KG_SCHEMA_VERSION,
    expected_source_digest: None,
    ontology_version: 1L,
    ranking_profile: "crypto-v030",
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
test "DMT-010: tenant effect confinement across distinct OS principals, symlinks, and mount replacement" {
  let (base, state_dir) = ts_mk_test_root("dmt010")
  defer ts_cleanup_dir(base)

  let mount_a = ts_make_mount_slot(base, "tenant-a", 1001)
  let mount_b = ts_make_mount_slot(base, "tenant-b", 1002)
  let ws_a = match workspace_ssd_dir(state_dir, "tenant-a", "ws-a") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let ws_b = match workspace_ssd_dir(state_dir, "tenant-b", "ws-b") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  ignore(@ramdisk.mkdir_p(ws_a, mode=0o700))
  ignore(@ramdisk.mkdir_p(ws_b, mode=0o700))

  let caller_a = ts_make_caller(
    "tenant-a",
    "tenant-a/ws-a",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "a",
  )
  let caller_b = ts_make_caller(
    "tenant-b",
    "tenant-b/ws-b",
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "b",
  )
  let caller_a_wrong_uid = ts_make_caller(
    "tenant-a",
    "tenant-a/ws-a",
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "a-spoof",
  )
  let revoked : Map[String, Bool] = Map([])
  let now_ms = 5_000_000L

  // Baseline valid writes for Tenant A and Tenant B.
  assert_true(
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-a",
      "ws-a",
      1001,
      "data.txt",
      @ramdisk.str_to_utf8("tenant-a-authoritative"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    )
    is Ok(_),
  )
  assert_true(
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_b,
      "tenant-b",
      "ws-b",
      1002,
      "data.txt",
      @ramdisk.str_to_utf8("tenant-b-authoritative"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    )
    is Ok(_),
  )
  assert_true(
    confined_write_tenant_mount_artifact(
      mount_a,
      test_instance_hex,
      caller_a,
      "ws-a",
      "proj.bin",
      @ramdisk.str_to_utf8("tenant-a-ram"),
      @contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
      now_ms,
      revoked,
    )
    is Ok(_),
  )
  assert_true(
    confined_write_tenant_mount_artifact(
      mount_b,
      test_instance_hex,
      caller_b,
      "ws-b",
      "proj.bin",
      @ramdisk.str_to_utf8("tenant-b-ram"),
      @contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
      now_ms,
      revoked,
    )
    is Ok(_),
  )

  let digest_a_before = match
    @ramdisk.sha256_file_hex(@ramdisk.path_join(ws_a, "data.txt")) {
    Ok(h) => h
    Err(e) => abort(e.message())
  }
  let digest_b_before = match
    @ramdisk.sha256_file_hex(@ramdisk.path_join(ws_b, "data.txt")) {
    Ok(h) => h
    Err(e) => abort(e.message())
  }

  // 1. Cross-tenant write and read by distinct OS principal (UID 1001 -> Tenant B) DENIED (exit 3).
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-b",
      "ws-b",
      1002,
      "data.txt",
      @ramdisk.str_to_utf8("pwned"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "CROSS_TENANT_DENIED")
    }
    Ok(_) => abort("cross-tenant SSD write must be denied")
  }
  match
    confined_read_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-b",
      "ws-b",
      1002,
      "data.txt",
      @contracts.CAP_CONTEXT_HYDRATE_READ,
      now_ms,
      revoked,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("cross-tenant SSD read must be denied")
  }
  // Spoofed OS principal UID (UID 1002 presenting Tenant A cert) DENIED (exit 3).
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a_wrong_uid,
      "tenant-a",
      "ws-a",
      1001,
      "data.txt",
      @ramdisk.str_to_utf8("spoofed-uid"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "PRINCIPAL_UID_MISMATCH")
    }
    Ok(_) => abort("wrong OS principal UID must be denied")
  }

  // 2. Path traversal and OS symlink escapes (intermediate parent AND leaf) DENIED.
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-a",
      "ws-a",
      1001,
      "../../tenant-b/workspaces/ws-b/data.txt",
      @ramdisk.str_to_utf8("escape"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("dot-dot traversal must be denied")
  }
  let sym_leaf = @ramdisk.path_join(ws_a, "link_to_b")
  let sym_dir = @ramdisk.path_join(ws_a, "dir_to_b")
  ignore(
    @ramdisk.run_argv_absolute([
      "/bin/ln",
      "-s",
      @ramdisk.path_join(ws_b, "data.txt"),
      sym_leaf,
    ]),
  )
  ignore(@ramdisk.run_argv_absolute(["/bin/ln", "-s", ws_b, sym_dir]))
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-a",
      "ws-a",
      1001,
      "link_to_b",
      @ramdisk.str_to_utf8("symlink-leaf-escape"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("leaf symlink escape must be denied")
  }
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_a,
      "tenant-a",
      "ws-a",
      1001,
      "dir_to_b/data.txt",
      @ramdisk.str_to_utf8("symlink-parent-escape"),
      @contracts.CAP_FLUSH,
      now_ms,
      revoked,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("parent symlink escape must be denied")
  }

  // 3. Mount replacement (`mnt_id` change & symlinked mount root) DENIED before effects.
  let replaced_probe : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    mnt_id_override: Some(mount_a.expected_mnt_id + 777L),
  }
  match
    confined_write_tenant_mount_artifact(
      mount_a,
      test_instance_hex,
      caller_a,
      "ws-a",
      "proj.bin",
      @ramdisk.str_to_utf8("tampered-mount"),
      @contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
      now_ms,
      revoked,
      probe=replaced_probe,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 1)
      assert_eq(e.code, "MOUNT_ID_MISMATCH")
    }
    Ok(_) => abort("mount_id replacement must be denied")
  }

  // Verify BOTH tenants' authoritative files remained bit-for-bit unchanged.
  let digest_a_after = match
    @ramdisk.sha256_file_hex(@ramdisk.path_join(ws_a, "data.txt")) {
    Ok(h) => h
    Err(e) => abort(e.message())
  }
  let digest_b_after = match
    @ramdisk.sha256_file_hex(@ramdisk.path_join(ws_b, "data.txt")) {
    Ok(h) => h
    Err(e) => abort(e.message())
  }
  assert_eq(digest_a_before, digest_a_after)
  assert_eq(digest_b_before, digest_b_after)
}

///|
test "DMT-011: dual tenant+session ceilings, races at capacity, and independent block/inode 80% cutover" {
  let (base, _state_dir) = ts_mk_test_root("dmt011")
  defer ts_cleanup_dir(base)

  let mount_a = ts_make_mount_slot(
    base,
    "tenant-a",
    1001,
    max_bytes=10_000L,
    max_inodes=20L,
  )
  let mount_b = ts_make_mount_slot(
    base,
    "tenant-b",
    1002,
    max_bytes=10_000L,
    max_inodes=20L,
  )

  let ledger = match QuotaLedger::new(100_000L, 10_000L) {
    Ok(l) => l
    Err(e) => abort(e.message)
  }
  let lim_a = ts_test_limits(
    max_bytes=10_000L,
    max_inodes=20L,
    max_pinned_generations=4,
  )
  let lim_b = ts_test_limits(
    max_bytes=10_000L,
    max_inodes=20L,
    max_pinned_generations=4,
  )
  assert_true(ledger.register_tenant("tenant-a", lim_a) is Ok(_))
  assert_true(ledger.register_tenant("tenant-b", lim_b) is Ok(_))

  // Session attempting limits broader than tenant MUST be rejected.
  let broader_sess = ts_test_limits(
    max_bytes=12_000L,
    max_inodes=20L,
    max_pinned_generations=4,
  )
  match ledger.register_session("tenant-a", "sess-bad", broader_sess) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "SESSION_LIMITS_EXCEED_TENANT")
    }
    Ok(_) => abort("session broader than tenant must be rejected")
  }

  let s1_lim = ts_test_limits(
    max_bytes=4_000L,
    max_inodes=5L,
    max_pinned_generations=2,
  )
  let s2_lim = ts_test_limits(
    max_bytes=8_000L,
    max_inodes=15L,
    max_pinned_generations=4,
  )
  assert_true(ledger.register_session("tenant-a", "sess-a1", s1_lim) is Ok(_))
  assert_true(ledger.register_session("tenant-a", "sess-a2", s2_lim) is Ok(_))
  assert_true(ledger.register_session("tenant-b", "sess-b1", s2_lim) is Ok(_))

  // Race independent requests at capacity across s1 and s2:
  // s1 admits 2000 + 2000 = 4000, third 1-byte request hits SESSION ceiling (exit 4) with zero side effect!
  assert_true(
    ledger.reserve("tenant-a", "sess-a1", "r1", {
      ..ResourceDelta::zero(),
      bytes: 2_000L,
      inodes: 2L,
      pinned_generations: 1,
    })
    is Ok(_),
  )
  assert_true(
    ledger.reserve("tenant-a", "sess-a1", "r2", {
      ..ResourceDelta::zero(),
      bytes: 2_000L,
      inodes: 2L,
      pinned_generations: 1,
    })
    is Ok(_),
  )
  match
    ledger.reserve("tenant-a", "sess-a1", "r3-over-sess", {
      ..ResourceDelta::zero(),
      bytes: 1L,
      inodes: 0L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "SESSION_BYTE_QUOTA_EXCEEDED")
    }
    Ok(_) => abort("session byte ceiling must deny allocation")
  }
  assert_eq(ledger.session_usage_of("sess-a1").bytes, 4_000L)
  assert_eq(ledger.tenant_usage_of("tenant-a").bytes, 4_000L)

  // s2 fills remaining Tenant A capacity (6000 bytes -> total 10000); next 1-byte request hits TENANT ceiling (exit 4).
  assert_true(
    ledger.reserve("tenant-a", "sess-a2", "r4", {
      ..ResourceDelta::zero(),
      bytes: 6_000L,
      inodes: 5L,
      pinned_generations: 2,
    })
    is Ok(_),
  )
  match
    ledger.reserve("tenant-a", "sess-a2", "r5-over-tenant", {
      ..ResourceDelta::zero(),
      bytes: 1L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "TENANT_BYTE_QUOTA_EXCEEDED")
    }
    Ok(_) => abort("tenant byte ceiling must deny allocation")
  }
  assert_eq(ledger.tenant_usage_of("tenant-a").bytes, 10_000L)
  assert_eq(ledger.tenant_usage_of("tenant-a").pinned_generations, 4)

  // Tenant A is at 100% capacity, yet Tenant B retains full workspace admission!
  assert_true(
    ledger.reserve("tenant-b", "sess-b1", "rb1", {
      ..ResourceDelta::zero(),
      bytes: 5_000L,
      inodes: 3L,
      pinned_generations: 2,
    })
    is Ok(_),
  )
  assert_eq(ledger.tenant_usage_of("tenant-b").bytes, 5_000L)

  // Release Tenant A usage down to 10% so we can test mount-level 80% block vs inode cutovers independently!
  ignore(ledger.release("r1"))
  ignore(ledger.release("r2"))
  ignore(ledger.release("r4"))
  assert_eq(ledger.tenant_usage_of("tenant-a").bytes, 0L)

  // Independent BLOCK 80% cutover on Tenant A (80% blocks, 10% inodes): Tenant B unaffected!
  let a_block_80 : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    stat_override: Some({
      total_bytes: 1_000_000L,
      free_bytes: 200_000L,
      used_bytes: 800_000L,
      total_inodes: 1_000L,
      free_inodes: 900L,
      used_inodes: 100L,
      fs_magic: mount_a.expected_fs_magic,
      dev_id: mount_a.expected_dev_id,
      is_tmpfs: mount_a.require_tmpfs,
    }),
  }
  let b_healthy : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    stat_override: Some({
      total_bytes: 1_000_000L,
      free_bytes: 900_000L,
      used_bytes: 100_000L,
      total_inodes: 1_000L,
      free_inodes: 900L,
      used_inodes: 100L,
      fs_magic: mount_b.expected_fs_magic,
      dev_id: mount_b.expected_dev_id,
      is_tmpfs: mount_b.require_tmpfs,
    }),
  }
  assert_eq(
    ledger.evaluate_tenant_cutover("tenant-a", Some(mount_a), probe=a_block_80),
    SsdFallback(BlockOccupancyCutover),
  )
  assert_eq(
    ledger.evaluate_tenant_cutover("tenant-b", Some(mount_b), probe=b_healthy),
    ActiveRam,
  )

  // Independent INODE 80% cutover on Tenant A (10% blocks, 80% inodes): Tenant B unaffected!
  let a_inode_80 : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    stat_override: Some({
      total_bytes: 1_000_000L,
      free_bytes: 900_000L,
      used_bytes: 100_000L,
      total_inodes: 1_000L,
      free_inodes: 200L,
      used_inodes: 800L,
      fs_magic: mount_a.expected_fs_magic,
      dev_id: mount_a.expected_dev_id,
      is_tmpfs: mount_a.require_tmpfs,
    }),
  }
  assert_eq(
    ledger.evaluate_tenant_cutover("tenant-a", Some(mount_a), probe=a_inode_80),
    SsdFallback(InodeOccupancyCutover),
  )
  assert_eq(
    ledger.evaluate_tenant_cutover("tenant-b", Some(mount_b), probe=b_healthy),
    ActiveRam,
  )
}

///|
test "DMT-012 & DMT-013: verified non-Tier-0 projection, mount-loss SSD fallback, and revision-bound cross-tenant read grants" {
  let (base, state_dir) = ts_mk_test_root("dmt012_013")
  defer ts_cleanup_dir(base)

  let mount_a = ts_make_mount_slot(base, "tenant-a", 1001)
  let mount_b = ts_make_mount_slot(base, "tenant-b", 1002)
  let ledger = match QuotaLedger::new(2_000_000_000L, 100_000_000L) {
    Ok(l) => l
    Err(e) => abort(e.message)
  }
  assert_true(ledger.register_tenant("tenant-a", ts_test_limits()) is Ok(_))
  assert_true(ledger.register_tenant("tenant-b", ts_test_limits()) is Ok(_))

  let ws_a = match workspace_ssd_dir(state_dir, "tenant-a", "ws-a") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let ws_b = match workspace_ssd_dir(state_dir, "tenant-b", "ws-b") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let auth_a = @ramdisk.path_join(ws_a, "authority.sqlite")
  let auth_b = @ramdisk.path_join(ws_b, "authority.sqlite")
  assert_true(init_workspace_authority_db(auth_a) is Ok(_))
  assert_true(init_workspace_authority_db(auth_b) is Ok(_))

  // Seed Tenant A with Tier-0 secrets, OwnerAuthenticated rows, audit receipts, AND permitted Tier-1..3 rows!
  assert_true(
    upsert_authority_row(auth_a, {
      row_id: "t0-secret",
      tier: @ramdisk.Tier0Authority,
      trust_class: @ramdisk.OwnerAuthenticated,
      record_kind: "authority_secret",
      title: "MASTER VAULT PIN",
      body: "TOP-SECRET-TIER0-KEY",
      source_rev: "rev1",
    })
    is Ok(_),
  )
  assert_true(
    upsert_authority_row(auth_a, {
      row_id: "t0-derived",
      tier: @ramdisk.Tier2Compaction,
      trust_class: @ramdisk.SystemCheckpoint,
      record_kind: "tier0_derived",
      title: "Derived secret",
      body: "MUST-NOT-LEAK",
      source_rev: "rev1",
    })
    is Ok(_),
  )
  assert_true(
    upsert_authority_row(auth_a, {
      row_id: "t1-receipt-row",
      tier: @ramdisk.Tier1Workflow,
      trust_class: @ramdisk.VerifiedReceipt,
      record_kind: "receipt",
      title: "Private Receipt",
      body: "MUST-NOT-PUBLISH",
      source_rev: "rev1",
    })
    is Ok(_),
  )
  assert_true(
    record_private_authority_receipt(auth_a, {
      receipt_id: "rcpt-priv-1",
      tenant_id: "tenant-a",
      workspace_id: "ws-a",
      sequence: 1L,
      trust_epoch: 1L,
      holder_epoch: 0L,
      revocation_epoch: 0L,
      action: "vault:sign",
      request_digest_hex: ts_test_hex("priv-rcpt"),
      outcome_code: 0,
    })
    is Ok(_),
  )
  for i = 1; i <= 4; i = i + 1 {
    assert_true(
      upsert_authority_row(auth_a, {
        row_id: "pub-row-" + i.to_string(),
        tier: @ramdisk.Tier1Workflow,
        trust_class: @ramdisk.VerifiedReceipt,
        record_kind: "context",
        title: "Permitted Context " + i.to_string(),
        body: "Safe non-Tier-0 payload " + i.to_string(),
        source_rev: "rev1",
      })
      is Ok(_),
    )
  }
  assert_true(
    upsert_authority_row(auth_b, {
      row_id: "b-row-1",
      tier: @ramdisk.Tier1Workflow,
      trust_class: @ramdisk.VerifiedReceipt,
      record_kind: "context",
      title: "Tenant B Context",
      body: "Tenant B remains on RAM tmpfs",
      source_rev: "rev1",
    })
    is Ok(_),
  )

  let pub_a = ts_make_caller(
    "tenant-a",
    "tenant-a/ws-a",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pub-a",
  )
  let pub_b = ts_make_caller(
    "tenant-b",
    "tenant-b/ws-b",
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pub-b",
  )
  let revoked : Map[String, Bool] = Map([])
  let now_ms = 5_000_000L

  let rec_a_rev1 = match
    hydrate_tenant_projection(
      state_dir,
      test_instance_hex,
      pub_a,
      "tenant-a",
      "ws-a",
      1001,
      1L,
      Some(mount_a),
      ledger,
      "sess-pub-a",
      now_ms,
      revoked,
    ) {
    Ok(r) => r
    Err(e) => abort("hydrate A rev1 failed: " + e.message)
  }
  let rec_b_rev1 = match
    hydrate_tenant_projection(
      state_dir,
      test_instance_hex,
      pub_b,
      "tenant-b",
      "ws-b",
      1002,
      1L,
      Some(mount_b),
      ledger,
      "sess-pub-b",
      now_ms,
      revoked,
    ) {
    Ok(r) => r
    Err(e) => abort("hydrate B rev1 failed: " + e.message)
  }

  // Verify ONLY the 4 permitted rows entered Tenant A's projection (ZERO Tier 0 or receipts!).
  assert_eq(rec_a_rev1.row_count, 4)
  assert_eq(rec_a_rev1.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(rec_b_rev1.storage_origin, @ramdisk.RamTmpfsProjection)

  // Verify sealed 0400 mode on tmpfs projection.
  match rec_a_rev1.ram_rel_path {
    Some(rrel) => {
      let full_ram = @ramdisk.path_join(mount_a.mount_path, rrel)
      match @ramdisk.file_mode(full_ram) {
        Ok(m) => assert_eq(m & 0o777, 0o400)
        Err(e) => abort("file_mode failed: " + e.message())
      }
    }
    None => abort("expected hydrated ram_rel_path")
  }

  // Simulate mount disappearance & replacement for Tenant A -> SSD fallback at SAME generation, Tenant B unaffected!
  let missing_probe : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    force_missing: true,
  }
  let replaced_probe : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    mnt_id_override: Some(mount_a.expected_mnt_id + 42L),
  }
  let read_a_missing = match
    read_verified_projection_page(
      rec_a_rev1,
      Some(mount_a),
      ledger,
      0,
      10,
      probe=missing_probe,
    ) {
    Ok(r) => r
    Err(e) => abort("SSD fallback on missing mount failed: " + e.message)
  }
  assert_eq(read_a_missing.storage_origin, @ramdisk.SsdAuthoritativeFallback)
  assert_eq(read_a_missing.generation, 1L)
  assert_eq(read_a_missing.rows.length(), 4)
  assert_eq(read_a_missing.projection_digest, rec_a_rev1.projection_digest)

  let read_a_replaced = match
    read_verified_projection_page(
      rec_a_rev1,
      Some(mount_a),
      ledger,
      0,
      10,
      probe=replaced_probe,
    ) {
    Ok(r) => r
    Err(e) => abort("SSD fallback on replaced mount failed: " + e.message)
  }
  assert_eq(read_a_replaced.storage_origin, @ramdisk.SsdAuthoritativeFallback)
  assert_eq(read_a_replaced.generation, 1L)
  for row in read_a_replaced.rows {
    assert_true(row.tier > 0)
    assert_true(row.trust_class != "owner_authenticated")
    assert_true(!is_forbidden_projection_kind(row.record_kind))
  }

  // Tenant B continues serving directly from RAM tmpfs!
  let read_b_live = match
    read_verified_projection_page(rec_b_rev1, Some(mount_b), ledger, 0, 10) {
    Ok(r) => r
    Err(e) => abort("Tenant B live read failed: " + e.message)
  }
  assert_eq(read_b_live.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(read_b_live.rows.length(), 1)

  // Hydrate Rev 2 for Tenant A to test revision binding under DMT-013!
  assert_true(
    upsert_authority_row(auth_a, {
      row_id: "pub-row-5",
      tier: @ramdisk.Tier1Workflow,
      trust_class: @ramdisk.VerifiedReceipt,
      record_kind: "context",
      title: "Rev2 Extra Row",
      body: "Not covered by rev1 grant",
      source_rev: "rev2",
    })
    is Ok(_),
  )
  let rec_a_rev2 = match
    hydrate_tenant_projection(
      state_dir,
      test_instance_hex,
      pub_a,
      "tenant-a",
      "ws-a",
      1001,
      2L,
      Some(mount_a),
      ledger,
      "sess-pub-a",
      now_ms,
      revoked,
    ) {
    Ok(r) => r
    Err(e) => abort("hydrate A rev2 failed: " + e.message)
  }
  assert_true(rec_a_rev2.projection_digest != rec_a_rev1.projection_digest)

  // --- DMT-013 Revision-Bound Cross-Tenant Read Grants ---
  let grants = ReadGrantRegistry::new(test_instance_hex)
  let tenant_a_ca = ts_make_caller(
    "tenant-a",
    "tenant-a",
    1001,
    @contracts.TenantCa,
    ts_all_tenant_caps(),
    "tenant-a-ca",
  )
  let foreign_b_ca = ts_make_caller(
    "tenant-b",
    "tenant-b",
    1002,
    @contracts.TenantCa,
    ts_all_tenant_caps(),
    "tenant-b-ca",
  )
  let grantee_b_k1 = ts_make_caller(
    "tenant-b",
    "tenant-b/ws-b",
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK | @contracts.CAP_KG_INGEST | @contracts.CAP_CHECKPOINT,
    "grantee-b-k1",
  )
  let grantee_b_k2 = ts_make_caller(
    "tenant-b",
    "tenant-b/ws-b",
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "grantee-b-k2",
  )

  // Non-origin CA and SessionLeaf CANNOT issue cross-tenant grants.
  assert_true(
    grants.issue_grant(
      foreign_b_ca,
      "g-bad-issuer",
      "tenant-a",
      "ws-a",
      rec_a_rev1.publication_id,
      rec_a_rev1.projection_digest,
      1L,
      "tenant-b",
      grantee_b_k1.spki_sha256,
      @contracts.CAP_CONTEXT_HYDRATE_READ,
      1000L,
      2000L,
    )
    is Err(_),
  )
  assert_true(
    grants.issue_grant(
      pub_a,
      "g-bad-leaf",
      "tenant-a",
      "ws-a",
      rec_a_rev1.publication_id,
      rec_a_rev1.projection_digest,
      1L,
      "tenant-b",
      grantee_b_k1.spki_sha256,
      @contracts.CAP_CONTEXT_HYDRATE_READ,
      1000L,
      2000L,
    )
    is Err(_),
  )
  // Grant with mutation bit MUST be rejected at issuance.
  assert_true(
    grants.issue_grant(
      tenant_a_ca,
      "g-bad-mut",
      "tenant-a",
      "ws-a",
      rec_a_rev1.publication_id,
      rec_a_rev1.projection_digest,
      1L,
      "tenant-b",
      grantee_b_k1.spki_sha256,
      @contracts.CAP_CONTEXT_HYDRATE_READ | @contracts.CAP_CHECKPOINT,
      1000L,
      2000L,
    )
    is Err(_),
  )

  // Issue valid grant for Rev 1 to Grantee B Key 1.
  let grant = match
    grants.issue_grant(
      tenant_a_ca,
      "grant-a-to-b-rev1",
      "tenant-a",
      "ws-a",
      rec_a_rev1.publication_id,
      rec_a_rev1.projection_digest,
      1L,
      "tenant-b",
      grantee_b_k1.spki_sha256,
      @contracts.CAP_CONTEXT_HYDRATE_READ | @contracts.CAP_KG_QUERY,
      1_000L,
      10_000L,
    ) {
    Ok(g) => g
    Err(e) => abort("issue_grant failed: " + e.message)
  }

  // Page 1 read by intended recipient (Grantee B Key 1) on Rev 1 SUCCEEDS.
  let page1 = match
    read_cross_tenant_projection_page(
      grants,
      grantee_b_k1,
      grant.grant_id,
      rec_a_rev1,
      Some(mount_a),
      ledger,
      0,
      2,
      5_000L,
      revoked,
    ) {
    Ok(p) => p
    Err(e) => abort("authorized cross-tenant page 1 failed: " + e.message)
  }
  assert_eq(page1.rows.length(), 2)
  assert_eq(page1.total_rows, 4)

  // Different public key in SAME tenant DENIED!
  match
    read_cross_tenant_projection_page(
      grants,
      grantee_b_k2,
      grant.grant_id,
      rec_a_rev1,
      Some(mount_a),
      ledger,
      0,
      2,
      5_000L,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_KEY_MISMATCH")
    }
    Ok(_) => abort("different key must be denied")
  }

  // Different publication revision (Rev 2 with Rev 1 grant) DENIED!
  match
    read_cross_tenant_projection_page(
      grants,
      grantee_b_k1,
      grant.grant_id,
      rec_a_rev2,
      Some(mount_a),
      ledger,
      0,
      2,
      5_000L,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_REVISION_MISMATCH")
    }
    Ok(_) => abort("different revision must be denied")
  }

  // Exact expiry boundary (`now == expires_utc_s`) DENIED!
  match
    grants.authorize_read(
      grantee_b_k1,
      grant.grant_id,
      "tenant-a",
      "ws-a",
      rec_a_rev1.publication_id,
      rec_a_rev1.projection_digest,
      @contracts.CAP_CONTEXT_HYDRATE_READ,
      10_000L,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_EXPIRED")
    }
    Ok(_) => abort("expired grant must be denied")
  }

  // ALL mutation capability attempts DENIED!
  let mut_caps : Array[UInt64] = [
    @contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
    @contracts.CAP_KG_INGEST,
    @contracts.CAP_CHECKPOINT,
    @contracts.CAP_FENCE,
    @contracts.CAP_HANDOFF,
    @contracts.CAP_FLUSH,
    @contracts.CAP_ISSUE_SEAT,
    @contracts.CAP_HOLDER_TRANSFER,
    @contracts.CAP_REVOKE,
    @contracts.CAP_TENANT_BOOTSTRAP,
  ]
  for mcap in mut_caps {
    match
      grants.authorize_read(
        grantee_b_k1,
        grant.grant_id,
        "tenant-a",
        "ws-a",
        rec_a_rev1.publication_id,
        rec_a_rev1.projection_digest,
        mcap,
        5_000L,
        revoked,
      ) {
      Err(e) => {
        assert_eq(e.exit_code(), 3)
        assert_eq(e.code, "READ_GRANT_MUTATION_DENIED")
      }
      Ok(_) => abort("mutation under cross-tenant read grant must be denied")
    }
  }

  // Revoke grant mid-pagination -> Page 2 immediately DENIED!
  grants.revoke_grant(grant.grant_id)
  match
    read_cross_tenant_projection_page(
      grants,
      grantee_b_k1,
      grant.grant_id,
      rec_a_rev1,
      Some(mount_a),
      ledger,
      2,
      2,
      5_000L,
      revoked,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_REVOKED")
    }
    Ok(_) => abort("revoked grant must block page 2")
  }
}

///|
test "DMT-016: leaf-bound freshness leases, time/turn/token boundaries, lifecycle fencing, and restart" {
  let (base, state_dir) = ts_mk_test_root("dmt016")
  defer ts_cleanup_dir(base)

  let broker_db = @ramdisk.path_join(state_dir, "tenants/tenant-a/lease_broker.sqlite")
  let policy : LeafLeasePolicy = {
    policy_version: "v030-test",
    max_ttl_ms: 10_000L,
    max_turns: 5,
    max_tokens: 1_000L,
  }
  let t_limits = ts_test_limits(
    max_lease_turns=10,
    max_lease_tokens=5_000L,
    max_lease_ttl_ms=60_000L,
  )
  let broker = match
    TenantLeaseBroker::open(
      broker_db,
      test_instance_hex,
      "tenant-a",
      "boot-1",
      policy~,
    ) {
    Ok(b) => b
    Err(e) => abort("open broker failed: " + e.message)
  }

  let leaf1 = ts_make_caller(
    "tenant-a",
    "tenant-a/ws-a",
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_CONTEXT_RECALL | @contracts.CAP_KG_QUERY | @contracts.CAP_FLUSH,
    "leaf-1",
    session_id="sess-1",
    launch_id="launch-1",
    limits=ts_test_limits(
      max_lease_turns=4,
      max_lease_tokens=500L,
      max_lease_ttl_ms=8_000L,
    ),
    not_before_ms=1_000L,
    not_after_ms=50_000L,
  )
  let leaf2_same_ws = ts_make_caller(
    "tenant-a",
    "tenant-a/ws-a",
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_CONTEXT_RECALL | @contracts.CAP_KG_QUERY | @contracts.CAP_FLUSH,
    "leaf-2",
    session_id="sess-1",
    launch_id="launch-1",
    not_before_ms=1_000L,
    not_after_ms=50_000L,
  )
  let leaf1_ws_b = ts_make_caller(
    "tenant-a",
    "tenant-a",
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_CONTEXT_RECALL | @contracts.CAP_KG_QUERY | @contracts.CAP_FLUSH,
    "leaf-1",
    session_id="sess-1",
    launch_id="launch-1",
    not_before_ms=1_000L,
    not_after_ms=50_000L,
  )
  let other_tenant_leaf = ts_make_caller(
    "tenant-b",
    "tenant-b/ws-b",
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_CONTEXT_RECALL | @contracts.CAP_KG_QUERY,
    "leaf-b",
    session_id="sess-b",
    launch_id="launch-b",
    not_before_ms=1_000L,
    not_after_ms=50_000L,
  )

  let pkt_digest = ts_test_hex("recall-pkt-1")
  let dlv = match
    broker.begin_recall_delivery(leaf1, "ws-a", Some(1001), pkt_digest, 1L, 10_000L) {
    Ok(d) => d
    Err(e) => abort("begin_recall failed: " + e.message)
  }
  let lease = match
    broker.complete_recall_and_issue_lease(
      leaf1,
      dlv.delivery_id,
      t_limits,
      Some(1001),
      10_000L,
      10L,
      100L,
    ) {
    Ok(l) => l
    Err(e) => abort("complete_recall failed: " + e.message)
  }
  // Effective limits are min(policy, tenant, leaf_cert): ttl=8000, turns=4, tokens=500.
  assert_eq(lease.effective_ttl_ms, 8_000L)
  assert_eq(lease.max_turns, 4L)
  assert_eq(lease.max_tokens, 500L)

  // Valid use just inside boundaries (ttl=7999, turns=+3, tokens=+499) SUCCEEDS.
  let ok_v = match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      599L,
      1L,
    ) {
    Ok(v) => v
    Err(e) => abort("valid leaf lease check failed: " + e.message)
  }
  assert_eq(ok_v.remaining_ms, 1L)
  assert_eq(ok_v.remaining_turns, 1L)
  assert_eq(ok_v.remaining_tokens, 1L)

  // Reject lease presented by another leaf cert in same workspace (exit 5).
  match
    broker.verify_lease(
      leaf2_same_ws,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_LEAF_MISMATCH")
    }
    Ok(_) => abort("another leaf presenting lease must be rejected")
  }

  // Reject lease presented for another workspace (exit 5).
  match
    broker.verify_lease(
      leaf1_ws_b,
      lease.lease_id,
      "tenant-a",
      "ws-b",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_WORKSPACE_MISMATCH")
    }
    Ok(_) => abort("another workspace presenting lease must be rejected")
  }

  // Reject lease presented by another tenant (exit 5 LEASE_TENANT_MISMATCH on valid tenant-b cert).
  match
    broker.verify_lease(
      other_tenant_leaf,
      lease.lease_id,
      "tenant-b",
      "ws-b",
      Some(1002),
      @contracts.CAP_KG_QUERY,
      17_999L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_TENANT_MISMATCH")
    }
    Ok(_) => abort("another tenant presenting lease must be rejected")
  }

  // High-water rewind rejected (clock or turns below 17999 / 13).
  match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_000L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_HIGH_WATER_REGRESSION")
    }
    Ok(_) => abort("clock rewind must be rejected")
  }

  // Exact TIME boundary (`now - issued == effective_ttl_ms`) rejected (exit 5).
  match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      18_000L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_EXPIRED")
    }
    Ok(_) => abort("exact time ceiling must be rejected")
  }

  // Exact TURN boundary (`observed - issued == max_turns`) rejected (exit 5).
  match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      14L,
      599L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_TURN_LIMIT_EXCEEDED")
    }
    Ok(_) => abort("exact turn ceiling must be rejected")
  }

  // Exact TOKEN boundary (`observed - issued == max_tokens`) rejected (exit 5).
  match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      600L,
      1L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_TOKEN_LIMIT_EXCEEDED")
    }
    Ok(_) => abort("exact token ceiling must be rejected")
  }

  // DMT-018 precedence: when BOTH cert (expired at 50_000) AND lease (expired) fail, exit 3 wins!
  match
    broker.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      60_000L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(_) => abort("expired cert + expired lease must fail with exit 3")
  }

  // Lifecycle fencing (`PreCompact` -> restart -> `PostCompact` -> fresh recall -> `Disconnect` -> `Close`).
  assert_true(
    broker.apply_lifecycle_event("sess-1", @contracts.PreCompact) is Ok(_),
  )
  broker.close()

  // Reopen broker from durable SQLite WAL to prove fencing survives restart!
  let broker2 = match
    TenantLeaseBroker::open(
      broker_db,
      test_instance_hex,
      "tenant-a",
      "boot-1",
      policy~,
    ) {
    Ok(b) => b
    Err(e) => abort("reopen broker failed: " + e.message)
  }
  defer broker2.close()

  match
    broker2.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      599L,
      1L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 5)
    Ok(_) => abort("pre_compact fenced lease must stay invalid after restart")
  }
  assert_true(
    broker2.apply_lifecycle_event(
      "sess-1",
      @contracts.PostCompact,
      checkpoint_digest_hex=ts_test_hex("ckpt-1"),
    )
    is Ok(_),
  )
  // PostCompact NEVER revives old lease, but permits a fresh recall issuing a new lease!
  assert_true(
    broker2.verify_lease(
      leaf1,
      lease.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      17_999L,
      13L,
      599L,
      1L,
    )
    is Err(_),
  )
  let dlv2 = match
    broker2.begin_recall_delivery(
      leaf1,
      "ws-a",
      Some(1001),
      ts_test_hex("pkt-2"),
      1L,
      20_000L,
    ) {
    Ok(d) => d
    Err(e) => abort("post_compact recall failed: " + e.message)
  }
  let lease2 = match
    broker2.complete_recall_and_issue_lease(
      leaf1,
      dlv2.delivery_id,
      t_limits,
      Some(1001),
      20_000L,
      20L,
      200L,
    ) {
    Ok(l) => l
    Err(e) => abort("post_compact lease issue failed: " + e.message)
  }
  assert_true(
    broker2.verify_lease(
      leaf1,
      lease2.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      21_000L,
      21L,
      250L,
      1L,
    )
    is Ok(_),
  )
  assert_true(
    broker2.apply_lifecycle_event("sess-1", @contracts.Disconnect) is Ok(_),
  )
  assert_true(
    broker2.verify_lease(
      leaf1,
      lease2.lease_id,
      "tenant-a",
      "ws-a",
      Some(1001),
      @contracts.CAP_FLUSH,
      22_000L,
      22L,
      260L,
      1L,
    )
    is Err(_),
  )
  assert_true(broker2.apply_lifecycle_event("sess-1", @contracts.Close) is Ok(_))
  assert_true(
    broker2.begin_recall_delivery(
      leaf1,
      "ws-a",
      Some(1001),
      ts_test_hex("pkt-3"),
      1L,
      23_000L,
    )
    is Err(_),
  )
}

///|
test "DMT-025 & DMT-026: atomic tenant bootstrap faults, idempotent retry, changed-origin refusal, genesis anchor, and STAGE_NOT_CONFIGURED" {
  let (base, state_dir) = ts_mk_test_root("dmt025_026")
  defer ts_cleanup_dir(base)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort("open store failed: " + e.message)
  }
  defer store.close()

  let provisioner = ts_make_caller(
    "tenant-alpha",
    "tenant-alpha",
    1001,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-master",
  )
  let holder_spki = ts_test_hex("holder-alpha")
  let mount_alpha = ts_make_mount_slot(base, "tenant-alpha", 1001)
  let req_no_origin : BootstrapRequest = {
    intent_id: "intent-alpha-1",
    tenant_id: "tenant-alpha",
    workspace_id: "ws-alpha",
    registered_uid: 1001,
    initial_holder_id: "coord-alpha",
    initial_holder_spki_sha256: holder_spki,
    tenant_limits: ts_test_limits(),
    mount_slot: Some(mount_alpha),
    ssd_only: false,
    origin_dir: None,
    now_utc_s: 5_000L,
  }

  // Inject failure at EVERY preparation and pre-publication boundary -> ZERO partial visibility!
  let faults : Array[BootstrapFaultPoint] = [
    FailAfterIntentRecord,
    FailAfterMountVerify,
    FailAfterAuthorityDbPrepare,
    FailAfterKgGenesisPrepare,
    FailAfterK15GenesisPrepare,
    FailAfterStagePrepare,
    FailBeforeRegistryPublish,
  ]
  for fp in faults {
    match
      store.bootstrap_tenant_workspace(provisioner, req_no_origin, fault_point=fp) {
      Err(e) => assert_eq(e.code, "BOOTSTRAP_FAULT_INJECTED")
      Ok(_) => abort("injected bootstrap fault must fail")
    }
    match store.list_visible_tenants() {
      Ok(ts) => assert_eq(ts.length(), 0)
      Err(e) => abort(e.message)
    }
    match store.list_visible_workspaces("tenant-alpha") {
      Ok(ws) => assert_eq(ws.length(), 0)
      Err(e) => abort(e.message)
    }
  }

  // Simulate crash right after durable commit before reply -> workspace IS committed, retry is idempotent!
  match
    store.bootstrap_tenant_workspace(
      provisioner,
      req_no_origin,
      fault_point=FailAfterRegistryCommitBeforeReturn,
    ) {
    Err(e) => assert_eq(e.code, "BOOTSTRAP_FAULT_AFTER_COMMIT")
    Ok(_) => abort("expected FailAfterRegistryCommitBeforeReturn")
  }
  let bs1 = match store.bootstrap_tenant_workspace(provisioner, req_no_origin) {
    Ok(r) => r
    Err(e) => abort("idempotent retry failed: " + e.message)
  }
  assert_true(bs1.idempotent_replay)
  assert_eq(bs1.holder_epoch, 0L)
  assert_eq(bs1.kg_generation, 0L)
  assert_eq(bs1.durable_anchor_head_hash.length(), 64)
  assert_eq(bs1.stage_status, StageDisabled)

  // Repeat retry with SAME intent_id preserves identity and anchor.
  let bs2 = match store.bootstrap_tenant_workspace(provisioner, req_no_origin) {
    Ok(r) => r
    Err(e) => abort("second idempotent retry failed: " + e.message)
  }
  assert_eq(bs1.durable_anchor_head_hash, bs2.durable_anchor_head_hash)
  assert_eq(bs1.receipt_id, bs2.receipt_id)

  // Repeat provisioning with a CHANGED origin MUST be refused (same intent AND new intent)!
  let alt_origin = @ramdisk.path_join(base, "origin_alpha")
  ignore(@ramdisk.mkdir_p(alt_origin, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(
      @ramdisk.path_join(alt_origin, "README.md"),
      "alpha-origin",
    ),
  )
  let req_changed_same_intent : BootstrapRequest = {
    ..req_no_origin,
    origin_dir: Some(alt_origin),
  }
  match store.bootstrap_tenant_workspace(provisioner, req_changed_same_intent) {
    Err(e) => {
      assert_eq(e.exit_code(), 2)
      assert_eq(e.code, "BOOTSTRAP_ORIGIN_MISMATCH")
    }
    Ok(_) => abort("changed origin with same intent must be refused")
  }
  let req_changed_new_intent : BootstrapRequest = {
    ..req_no_origin,
    intent_id: "intent-alpha-2",
    origin_dir: Some(alt_origin),
  }
  match store.bootstrap_tenant_workspace(provisioner, req_changed_new_intent) {
    Err(e) => {
      assert_eq(e.exit_code(), 2)
      assert_eq(e.code, "BOOTSTRAP_ORIGIN_MISMATCH")
    }
    Ok(_) => abort("repeat provisioning existing workspace must be refused")
  }

  // DMT-026: Query fresh KG (empty, gen=0), handoff (epoch 0 + 64-hex anchor), and checkpoint (`STAGE_NOT_CONFIGURED`).
  let alpha_caller = ts_make_caller(
    "tenant-alpha",
    "tenant-alpha/ws-alpha",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "alpha-leaf",
  )
  let rdr = match
    store.pin_kg_reader(
      alpha_caller,
      "tenant-alpha",
      "ws-alpha",
      "sess-alpha-gen0",
      5_000_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("pin gen0 KG failed: " + e.message)
  }
  assert_eq(rdr.generation(), 0L)
  match rdr.count_nodes_and_edges() {
    Ok((n, e)) => {
      assert_eq(n, 0L)
      assert_eq(e, 0L)
    }
    Err(e) => abort(e.message)
  }
  match rdr.query_neighborhood("missing-node") {
    Ok(nb) => {
      assert_eq(nb.nodes.length(), 0)
      assert_eq(nb.edges.length(), 0)
      assert_eq(nb.generation, 0L)
    }
    Err(e) => abort(e.message)
  }
  store.release_kg_reader(rdr)

  let handoff = match
    store.query_handoff(alpha_caller, "tenant-alpha", "ws-alpha", 5_000_000L) {
    Ok(h) => h
    Err(e) => abort("query_handoff failed: " + e.message)
  }
  assert_eq(handoff.holder_id, "coord-alpha")
  assert_eq(handoff.holder_epoch, 0L)
  assert_eq(handoff.durable_anchor_head_hash, bs1.durable_anchor_head_hash)
  assert_true(
    validate_hex64("durable_anchor_head_hash", handoff.durable_anchor_head_hash)
    is Ok(_),
  )
  // Verify k15_events.json was materialized with `"genesis"` parent sentinel.
  let ws_alpha_dir = match
    workspace_ssd_dir(state_dir, "tenant-alpha", "ws-alpha") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let k15_txt = match
    @ramdisk.read_file_text(@ramdisk.path_join(ws_alpha_dir, "k15_events.json")) {
    Ok(t) => t
    Err(e) => abort("k15_events.json missing: " + e.message())
  }
  assert_true(k15_txt.contains(bs1.durable_anchor_head_hash))
  assert_true(k15_txt.contains("\"parent_hash\":\"genesis\""))

  // Checkpoint with no origin MUST report `STAGE_NOT_CONFIGURED`!
  match
    store.checkpoint_workspace(alpha_caller, "tenant-alpha", "ws-alpha", 5_001L) {
    Err(e) => {
      assert_eq(e.exit_code(), 2)
      assert_eq(e.code, "STAGE_NOT_CONFIGURED")
    }
    Ok(_) => abort("checkpoint without origin must return STAGE_NOT_CONFIGURED")
  }

  // Optional staging (`--origin`): bootstrap workspace with origin and immediately checkpoint!
  let req_with_origin : BootstrapRequest = {
    intent_id: "intent-alpha-staged",
    tenant_id: "tenant-alpha",
    workspace_id: "ws-staged",
    registered_uid: 1001,
    initial_holder_id: "coord-alpha",
    initial_holder_spki_sha256: holder_spki,
    tenant_limits: ts_test_limits(),
    mount_slot: Some(mount_alpha),
    ssd_only: false,
    origin_dir: Some(alt_origin),
    now_utc_s: 5_002L,
  }
  let bs_staged = match
    store.bootstrap_tenant_workspace(provisioner, req_with_origin) {
    Ok(r) => r
    Err(e) => abort("bootstrap with origin failed: " + e.message)
  }
  assert_eq(bs_staged.stage_status, StageEnabled(alt_origin))
  assert_true(
    bs_staged.durable_anchor_head_hash != bs1.durable_anchor_head_hash,
  )
  let staged_caller = ts_make_caller(
    "tenant-alpha",
    "tenant-alpha/ws-staged",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "alpha-staged-leaf",
  )
  let ckpt = match
    store.checkpoint_workspace(
      staged_caller,
      "tenant-alpha",
      "ws-staged",
      5_003L,
    ) {
    Ok(c) => c
    Err(e) => abort("immediate checkpoint with origin failed: " + e.message)
  }
  assert_eq(ckpt.checkpoint_seq, 1L)
  assert_eq(ckpt.file_count, 1)
  assert_eq(ckpt.manifest_digest_hex.length(), 64)
}

///|
test "DMT-027: atomic kg ingest --hydrate on >=93KB Crypto fixture, 0400 parity, pre-pub rollback, and post-commit SSD fallback" {
  let (base, state_dir) = ts_mk_test_root("dmt027")
  defer ts_cleanup_dir(base)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let mount_crypto = ts_make_mount_slot(base, "tenant-crypto", 1001)
  let prov = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto",
    1001,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-crypto",
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-crypto",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: ts_test_hex("coord-crypto"),
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_crypto),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  let writer = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto/ws-crypto",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "writer-crypto",
  )

  // Tier-0 / OwnerAuthenticated node MUST be rejected before mutation!
  let bad_snap = ts_build_crypto_kg_fixture("ws-crypto", 6, "bad")
  let bad_nodes = bad_snap.nodes
  bad_nodes.push({
    node_id: "crypto:secret:tier0",
    kind: "ProtocolPrimitive",
    label: "secret",
    community_id: None,
    god_rank: None,
    source_id: "vault",
    source_rev: "v1",
    trust_class: @ramdisk.OwnerAuthenticated,
  })
  match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      { ..bad_snap, nodes: bad_nodes },
      "sess-writer",
      5_001L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TIER0_PROJECTION_VIOLATION")
    }
    Ok(_) => abort("OwnerAuthenticated KG node must be denied")
  }

  // 1. Ingest Gen 1 with Crypto >= 93 KB fixture (`160` nodes + ~266 edges -> >100 KB SQLite snapshot!).
  let snap1 = ts_build_crypto_kg_fixture("ws-crypto", 160, "gen1")
  let ing1 = match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap1,
      "sess-writer",
      5_002L,
    ) {
    Ok(r) => r
    Err(e) => abort("Gen 1 ingest failed: " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_true(ing1.size_bytes >= 93_000L)
  assert_eq(ing1.projection_mode, 0o400)
  assert_eq(ing1.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(ing1.ram_sha256, Some(ing1.ssd_sha256))

  // Verify live tmpfs projection file mode is strictly 0400.
  match ing1.ram_rel_path {
    Some(rrel) => {
      let full_ram = @ramdisk.path_join(mount_crypto.mount_path, rrel)
      match @ramdisk.file_mode(full_ram) {
        Ok(m) => assert_eq(m & 0o777, 0o400)
        Err(e) => abort(e.message())
      }
    }
    None => abort("expected hydrated gen1 ram_rel_path")
  }

  // 2. Inject EVERY pre-publication failure attempting Gen 2 -> Gen 1 MUST remain visible and unchanged!
  let snap2 = ts_build_crypto_kg_fixture("ws-crypto", 180, "gen2")
  let bytes_before_faults = store.quota_ledger().tenant_usage_of("tenant-crypto").bytes
  let ingest_faults : Array[IngestFaultPoint] = [
    FailDuringSsdPrepare,
    FailDuringProjectionBuild,
    FailDuringProjectionVerify,
    FailBeforePublicationCommit,
  ]
  for fp in ingest_faults {
    match
      store.kg_ingest_hydrate(
        writer,
        "tenant-crypto",
        "ws-crypto",
        snap2,
        "sess-writer",
        5_003L,
        fault_point=fp,
      ) {
      Err(e) => assert_eq(e.code, "INGEST_FAULT_INJECTED")
      Ok(_) => abort("injected pre-pub ingest fault must fail")
    }
    let active = match
      store.get_active_kg_generation("tenant-crypto", "ws-crypto") {
      Ok(r) => r
      Err(e) => abort(e.message)
    }
    assert_eq(active.generation, 1L)
    assert_eq(active.graph_digest, ing1.graph_digest)
    assert_eq(
      store.quota_ledger().tenant_usage_of("tenant-crypto").bytes,
      bytes_before_faults,
    )
  }

  // Missing mount at `--hydrate` time MUST also retain Gen 1 without publishing Gen 2!
  match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap2,
      "sess-writer",
      5_004L,
      mount_probe={ ..MountTelemetryProbe::live(), force_missing: true },
    ) {
    Err(e) => assert_eq(e.code, "MOUNT_MISSING")
    Ok(_) => abort("hydrate with missing mount must retain prior generation")
  }
  assert_eq(
    match store.get_active_kg_generation("tenant-crypto", "ws-crypto") {
      Ok(r) => r.generation
      Err(e) => abort(e.message)
    },
    1L,
  )

  // 3. Commit Gen 2 cleanly, then remove tmpfs projection AFTER commit -> same-generation SSD fallback!
  let ing2 = match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap2,
      "sess-writer",
      5_005L,
    ) {
    Ok(r) => r
    Err(e) => abort("Gen 2 ingest failed: " + e.message)
  }
  assert_eq(ing2.generation, 2L)
  assert_eq(ing2.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_true(ing2.graph_digest != ing1.graph_digest)

  // Remove the tmpfs projection file physically AND probe missing mount -> reader falls back to SSD Gen 2!
  match ing2.ram_rel_path {
    Some(rrel) => {
      let full_ram = @ramdisk.path_join(mount_crypto.mount_path, rrel)
      ignore(@ramdisk.chmod(full_ram, 0o600))
      ignore(@ramdisk.remove_file(full_ram))
    }
    None => ()
  }
  let rdr_fb = match
    store.pin_kg_reader(
      writer,
      "tenant-crypto",
      "ws-crypto",
      "sess-rdr-fb",
      5_006_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("post-commit SSD fallback reader failed: " + e.message)
  }
  assert_eq(rdr_fb.generation(), 2L)
  assert_eq(rdr_fb.graph_digest(), ing2.graph_digest)
  assert_eq(rdr_fb.storage_origin(), @ramdisk.SsdAuthoritativeFallback)
  match rdr_fb.count_nodes_and_edges() {
    Ok((n, _e)) => assert_eq(n, 180L)
    Err(e) => abort(e.message)
  }
  store.release_kg_reader(rdr_fb)
}

///|
test "DMT-028: 10 concurrent pinned Crypto readers during ingest + 5 PFM checkpoints, quota accounting, reclaim, and 80% isolation" {
  let (base, state_dir) = ts_mk_test_root("dmt028")
  defer ts_cleanup_dir(base)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let mount_crypto = ts_make_mount_slot(base, "tenant-crypto", 1001)
  let mount_pfm = ts_make_mount_slot(base, "tenant-pfm", 1002)
  let pfm_origin = @ramdisk.path_join(base, "pfm_origin")
  ignore(@ramdisk.mkdir_p(pfm_origin, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(
      @ramdisk.path_join(pfm_origin, "pfm_state.txt"),
      "pfm-v1",
    ),
  )

  let prov = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto",
    1001,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-root",
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-crypto-28",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: ts_test_hex("coord-crypto-28"),
      tenant_limits: ts_test_limits(
        max_bytes=67_108_864L,
        max_inodes=4096L,
        max_pinned_generations=13,
      ),
      mount_slot: Some(mount_crypto),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-pfm-28",
      tenant_id: "tenant-pfm",
      workspace_id: "ws-pfm",
      registered_uid: 1002,
      initial_holder_id: "coord-pfm",
      initial_holder_spki_sha256: ts_test_hex("coord-pfm-28"),
      tenant_limits: ts_test_limits(
        max_bytes=67_108_864L,
        max_inodes=4096L,
        max_pinned_generations=13,
      ),
      mount_slot: Some(mount_pfm),
      ssd_only: false,
      origin_dir: Some(pfm_origin),
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  let crypto_writer = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto/ws-crypto",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "crypto-writer",
  )
  let pfm_writer = ts_make_caller(
    "tenant-pfm",
    "tenant-pfm/ws-pfm",
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pfm-writer",
  )

  // Ingest Crypto Gen 1 (150 nodes -> >93 KB snapshot).
  let ing1 = match
    store.kg_ingest_hydrate(
      crypto_writer,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 150, "gen1"),
      "sess-crypto-writer",
      5_001L,
    ) {
    Ok(r) => r
    Err(e) => abort("Crypto Gen 1 failed: " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_eq(ing1.storage_origin, @ramdisk.RamTmpfsProjection)

  // Open 10 separate Crypto leaf reader sessions pinning Gen 1 simultaneously WITHOUT writer lock!
  let gen1_readers : Array[PinnedKgReader] = []
  for i = 1; i <= 10; i = i + 1 {
    let leaf = ts_make_caller(
      "tenant-crypto",
      "tenant-crypto/ws-crypto",
      1001,
      @contracts.SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "crypto-leaf-" + i.to_string(),
      session_id="sess-leaf-" + i.to_string(),
    )
    let rdr = match
      store.pin_kg_reader(
        leaf,
        "tenant-crypto",
        "ws-crypto",
        "sess-leaf-" + i.to_string(),
        5_002_000L,
      ) {
      Ok(r) => r
      Err(e) => abort("pin reader " + i.to_string() + " failed: " + e.message)
    }
    assert_eq(rdr.generation(), 1L)
    assert_eq(rdr.storage_origin(), @ramdisk.RamTmpfsProjection)
    gen1_readers.push(rdr)
  }
  assert_eq(
    store.pinned_reader_count_for("tenant-crypto", "ws-crypto", 1L),
    10,
  )
  assert_eq(
    store.quota_ledger().tenant_usage_of("tenant-crypto").pinned_generations,
    10,
  )

  // While ALL 10 Gen-1 readers remain pinned:
  // (a) Ingest Crypto Gen 2 (165 nodes) & Gen 3 (180 nodes) — writers are NOT blocked by readers!
  // (b) Run 5 PFM checkpoints in tenant-pfm (interleaved churn)!
  let ing2 = match
    store.kg_ingest_hydrate(
      crypto_writer,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 165, "gen2"),
      "sess-crypto-writer",
      5_003L,
    ) {
    Ok(r) => r
    Err(e) => abort("Crypto Gen 2 failed during 10 pinned readers: " + e.message)
  }
  assert_eq(ing2.generation, 2L)

  for c = 1; c <= 5; c = c + 1 {
    ignore(
      @ramdisk.write_file_atomic(
        @ramdisk.path_join(pfm_origin, "pfm_state.txt"),
        "pfm-checkpoint-" + c.to_string(),
      ),
    )
    let ck = match
      store.checkpoint_workspace(
        pfm_writer,
        "tenant-pfm",
        "ws-pfm",
        5_003L + c.to_int64(),
      ) {
      Ok(r) => r
      Err(e) => abort("PFM checkpoint " + c.to_string() + " failed: " + e.message)
    }
    assert_eq(ck.checkpoint_seq, c.to_int64())
  }

  let ing3 = match
    store.kg_ingest_hydrate(
      crypto_writer,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 180, "gen3"),
      "sess-crypto-writer",
      5_010L,
    ) {
    Ok(r) => r
    Err(e) => abort("Crypto Gen 3 failed during 10 pinned readers: " + e.message)
  }
  assert_eq(ing3.generation, 3L)

  // Retired Gen 1 MUST remain retained & charged to tenant-crypto while pinned;
  // unpinned retired Gen 2 MUST already be reclaimed!
  match store.get_kg_generation("tenant-crypto", "ws-crypto", 1L) {
    Ok(Some(g1)) => {
      assert_true(g1.retired)
      assert_false(g1.reclaimed)
    }
    _ => abort("expected gen1 record")
  }
  match store.get_kg_generation("tenant-crypto", "ws-crypto", 2L) {
    Ok(Some(g2)) => {
      assert_true(g2.retired)
      assert_true(g2.reclaimed)
    }
    _ => abort("expected gen2 record")
  }
  let bytes_while_gen1_pinned = store.quota_ledger().tenant_usage_of("tenant-crypto").bytes

  // Open 3 new readers pinning Gen 3 (total pinned = 13 = tenant max_pinned_generations).
  let gen3_readers : Array[PinnedKgReader] = []
  for i = 11; i <= 13; i = i + 1 {
    let leaf = ts_make_caller(
      "tenant-crypto",
      "tenant-crypto/ws-crypto",
      1001,
      @contracts.SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "crypto-leaf-" + i.to_string(),
      session_id="sess-leaf-" + i.to_string(),
    )
    let rdr = match
      store.pin_kg_reader(
        leaf,
        "tenant-crypto",
        "ws-crypto",
        "sess-leaf-" + i.to_string(),
        5_011_000L,
      ) {
      Ok(r) => r
      Err(e) => abort("pin gen3 reader failed: " + e.message)
    }
    assert_eq(rdr.generation(), 3L)
    gen3_readers.push(rdr)
  }

  // 14th concurrent pinned reader MUST fail with exit 4 (max_pinned_generations=13)!
  let leaf14 = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto/ws-crypto",
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "crypto-leaf-14",
    session_id="sess-leaf-14",
  )
  match
    store.pin_kg_reader(
      leaf14,
      "tenant-crypto",
      "ws-crypto",
      "sess-leaf-14",
      5_011_000L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "TENANT_PINNED_GEN_QUOTA_EXCEEDED")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      abort("14th pinned reader must exceed max_pinned_generations")
    }
  }

  // Every single one of the 10 Gen-1 readers observes ONE complete Gen-1 graph (150 nodes, exact digest)!
  for rdr in gen1_readers {
    assert_eq(rdr.generation(), 1L)
    assert_eq(rdr.graph_digest(), ing1.graph_digest)
    match rdr.count_nodes_and_edges() {
      Ok((n, _)) => assert_eq(n, 150L)
      Err(e) => abort(e.message)
    }
    match rdr.query_neighborhood("crypto:node:0", max_hops=2L) {
      Ok(nb) => {
        assert_eq(nb.generation, 1L)
        assert_true(nb.nodes.length() >= 2)
      }
      Err(e) => abort(e.message)
    }
  }
  // Every Gen-3 reader observes ONE complete Gen-3 graph (180 nodes, exact digest)!
  for rdr in gen3_readers {
    assert_eq(rdr.generation(), 3L)
    assert_eq(rdr.graph_digest(), ing3.graph_digest)
    match rdr.count_nodes_and_edges() {
      Ok((n, _)) => assert_eq(n, 180L)
      Err(e) => abort(e.message)
    }
  }

  // Release all 10 Gen-1 readers -> retired Gen 1 is reclaimed & its bytes/inodes freed from tenant-crypto!
  for rdr in gen1_readers {
    store.release_kg_reader(rdr)
  }
  assert_eq(
    store.pinned_reader_count_for("tenant-crypto", "ws-crypto", 1L),
    0,
  )
  match store.get_kg_generation("tenant-crypto", "ws-crypto", 1L) {
    Ok(Some(g1)) => assert_true(g1.reclaimed)
    _ => abort("expected gen1 reclaimed")
  }
  let bytes_after_gen1_reclaim = store.quota_ledger().tenant_usage_of("tenant-crypto").bytes
  assert_true(bytes_after_gen1_reclaim < bytes_while_gen1_pinned)

  // At tenant-crypto's 80% cutover, tenant-crypto falls back to SSD Gen 3 while tenant-pfm stays on RAM tmpfs!
  let crypto_80_probe : MountTelemetryProbe = {
    ..MountTelemetryProbe::live(),
    stat_override: Some({
      total_bytes: 1_000_000L,
      free_bytes: 200_000L,
      used_bytes: 800_000L,
      total_inodes: 1_000L,
      free_inodes: 900L,
      used_inodes: 100L,
      fs_magic: mount_crypto.expected_fs_magic,
      dev_id: mount_crypto.expected_dev_id,
      is_tmpfs: mount_crypto.require_tmpfs,
    }),
  }
  let rdr_crypto_cutover = match
    store.pin_kg_reader(
      leaf14,
      "tenant-crypto",
      "ws-crypto",
      "sess-leaf-14",
      5_012_000L,
      mount_probe=crypto_80_probe,
    ) {
    Ok(r) => r
    Err(e) => abort("crypto cutover fallback reader failed: " + e.message)
  }
  assert_eq(rdr_crypto_cutover.generation(), 3L)
  assert_eq(rdr_crypto_cutover.storage_origin(), @ramdisk.SsdAuthoritativeFallback)
  store.release_kg_reader(rdr_crypto_cutover)

  // Tenant PFM remains completely unaffected on RAM tmpfs!
  let pfm_rdr = match
    store.pin_kg_reader(
      pfm_writer,
      "tenant-pfm",
      "ws-pfm",
      "sess-pfm-rdr",
      5_012_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("PFM reader unaffected check failed: " + e.message)
  }
  assert_eq(pfm_rdr.storage_origin(), @ramdisk.RamTmpfsProjection)
  store.release_kg_reader(pfm_rdr)

  for rdr in gen3_readers {
    store.release_kg_reader(rdr)
  }
  assert_eq(
    store.quota_ledger().tenant_usage_of("tenant-crypto").pinned_generations,
    0,
  )
}

///|
test "DMT-012 & DMT-013 adversarial: tampered Tier-0 projection rejection and cross-tenant KG read grants" {
  let (base, state_dir) = ts_mk_test_root("dmt012_013_adv")
  defer ts_cleanup_dir(base)

  // 1. Tampered projection SQLite DB carrying a Tier-0 row or receipt table MUST be rejected!
  let bad_proj_path = @ramdisk.path_join(base, "tampered_proj.sqlite")
  let tdb = match @ramdisk.sql_open(bad_proj_path, read_only=false) {
    Ok(d) => d
    Err(e) => abort(e.message())
  }
  assert_true(
    tdb.exec(
      "CREATE TABLE projection_meta(tenant_id TEXT, workspace_id TEXT, generation INTEGER, projection_digest TEXT);" +
      "CREATE TABLE projected_rows(row_id TEXT PRIMARY KEY, tier INTEGER, trust_class TEXT, record_kind TEXT, title TEXT, body TEXT, source_rev TEXT);" +
      "INSERT INTO projection_meta VALUES ('tenant-a', 'ws-a', 1, '0000000000000000000000000000000000000000000000000000000000000000');" +
      "INSERT INTO projected_rows VALUES ('bad-t0', 0, 'verified_receipt', 'context', 't', 'b', 'r1');",
    )
    is Ok(_),
  )
  match verify_projection_db_clean(tdb, "tenant-a", "ws-a", 1L, None) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TIER0_PROJECTION_VIOLATION")
    }
    Ok(_) => abort("tampered tier=0 row must be rejected")
  }
  assert_true(
    tdb.exec(
      "DELETE FROM projected_rows; CREATE TABLE authority_receipts(receipt_id TEXT);",
    )
    is Ok(_),
  )
  match verify_projection_db_clean(tdb, "tenant-a", "ws-a", 1L, None) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TIER0_PROJECTION_VIOLATION")
    }
    Ok(_) => abort("forbidden authority_receipts table must be rejected")
  }
  tdb.close()

  // 2. Cross-tenant KG pinned read grant issued by MasterCa, key/revision/cascade enforcement!
  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let mount_crypto = ts_make_mount_slot(base, "tenant-crypto", 1001)
  let mount_pfm = ts_make_mount_slot(base, "tenant-pfm", 1002)
  let master = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto",
    1001,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "master-issuer",
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-c-adv",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: ts_test_hex("coord-c"),
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_crypto),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-p-adv",
      tenant_id: "tenant-pfm",
      workspace_id: "ws-pfm",
      registered_uid: 1002,
      initial_holder_id: "coord-pfm",
      initial_holder_spki_sha256: ts_test_hex("coord-p"),
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_pfm),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  let crypto_w = ts_make_caller(
    "tenant-crypto",
    "tenant-crypto/ws-crypto",
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "cw",
  )
  let ing1 = match
    store.kg_ingest_hydrate(
      crypto_w,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 12, "r1"),
      "sess-cw",
      5_001L,
    ) {
    Ok(r) => r
    Err(e) => abort(e.message)
  }
  let ing2 = match
    store.kg_ingest_hydrate(
      crypto_w,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 18, "r2"),
      "sess-cw",
      5_002L,
    ) {
    Ok(r) => r
    Err(e) => abort(e.message)
  }

  let pfm_k1 = ts_make_caller(
    "tenant-pfm",
    "tenant-pfm/ws-pfm",
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "pfm-k1",
  )
  let pfm_k2 = ts_make_caller(
    "tenant-pfm",
    "tenant-pfm/ws-pfm",
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "pfm-k2",
  )

  // Cross-tenant KG read WITHOUT a grant MUST be denied (exit 3).
  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-nogrant",
      5_003_000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(r) => {
      store.release_kg_reader(r)
      abort("cross-tenant KG read without grant must be denied")
    }
  }

  // MasterCa issues grant for Gen 1 ONLY to pfm_k1!
  let g1 = match
    store.grant_registry().issue_grant(
      master,
      "kg-grant-gen1",
      "tenant-crypto",
      "ws-crypto",
      "kg:tenant-crypto:ws-crypto:gen1",
      ing1.graph_digest,
      1L,
      "tenant-pfm",
      pfm_k1.spki_sha256,
      @contracts.CAP_KG_QUERY,
      5_000L,
      10_000L,
    ) {
    Ok(g) => g
    Err(e) => abort(e.message)
  }

  // Intended recipient reading Gen 1 succeeds (reaches Gen 1 SSD snapshot cleanly even after Gen 2 retired Gen 1 tmpfs!).
  let rdr_shared = match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-shared",
      5_005_000L,
      cross_tenant_grant_id=Some(g1.grant_id),
      expected_revision_sha256=Some(ing1.graph_digest),
    ) {
    Ok(r) => r
    Err(e) => abort("cross-tenant KG grant read failed: " + e.message)
  }
  assert_eq(rdr_shared.generation(), 1L)
  assert_eq(rdr_shared.graph_digest(), ing1.graph_digest)
  match rdr_shared.count_nodes_and_edges() {
    Ok((n, _)) => assert_eq(n, 12L)
    Err(e) => abort(e.message)
  }
  store.release_kg_reader(rdr_shared)

  // Wrong key (pfm_k2) denied!
  match
    store.pin_kg_reader(
      pfm_k2,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-k2",
      5_005_000L,
      cross_tenant_grant_id=Some(g1.grant_id),
      expected_revision_sha256=Some(ing1.graph_digest),
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_KEY_MISMATCH")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      abort("wrong key must be denied")
    }
  }

  // Wrong revision (requesting Gen 2 digest under Gen 1 grant) denied!
  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-rev2",
      5_005_000L,
      cross_tenant_grant_id=Some(g1.grant_id),
      expected_revision_sha256=Some(ing2.graph_digest),
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_REVISION_MISMATCH")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      abort("wrong revision must be denied")
    }
  }

  // Revoking MasterCa issuer cascades to READ_GRANT_ISSUER_REVOKED!
  store.revoke_cert(master.cert_der_sha256)
  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-revoked-issuer",
      5_005_000L,
      cross_tenant_grant_id=Some(g1.grant_id),
      expected_revision_sha256=Some(ing1.graph_digest),
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "READ_GRANT_ISSUER_REVOKED")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      abort("revoked issuer must cascade to grant denial")
    }
  }
}

///|
test "DMT-011 & DMT-025: dual ceiling race invariants, ssd_only bootstrap, and TenantStore restart persistence" {
  let (base, state_dir) = ts_mk_test_root("dmt011_025_restart")
  defer ts_cleanup_dir(base)

  // 1. Interleaved dual-ceiling race across 4 sessions and host memory reserve.
  let q = match QuotaLedger::new(20_000L, 5_000L) {
    Ok(l) => l
    Err(e) => abort(e.message)
  }
  assert_true(
    q.register_tenant(
      "t1",
      ts_test_limits(max_bytes=12_000L, max_inodes=12L, max_pinned_generations=4),
    )
    is Ok(_),
  )
  assert_true(
    q.register_tenant(
      "t2",
      ts_test_limits(max_bytes=12_000L, max_inodes=12L, max_pinned_generations=4),
    )
    is Ok(_),
  )
  assert_true(
    q.register_session(
      "t1",
      "s1",
      ts_test_limits(max_bytes=5_000L, max_inodes=5L, max_pinned_generations=2),
    )
    is Ok(_),
  )
  assert_true(
    q.register_session(
      "t1",
      "s2",
      ts_test_limits(max_bytes=9_000L, max_inodes=9L, max_pinned_generations=3),
    )
    is Ok(_),
  )
  assert_true(
    q.register_session(
      "t2",
      "s3",
      ts_test_limits(max_bytes=9_000L, max_inodes=9L, max_pinned_generations=3),
    )
    is Ok(_),
  )
  let mut admitted = 0
  let mut denied = 0
  for step = 0; step < 24; step = step + 1 {
    let (tid, sid) = match step % 3 {
      0 => ("t1", "s1")
      1 => ("t1", "s2")
      _ => ("t2", "s3")
    }
    match
      q.reserve(tid, sid, "race-" + step.to_string(), {
        ..ResourceDelta::zero(),
        bytes: 2_000L,
        inodes: 2L,
      }) {
      Ok(_) => admitted = admitted + 1
      Err(e) => {
        assert_eq(e.exit_code(), 4)
        denied = denied + 1
      }
    }
    // Hard invariants hold after EVERY competing step!
    assert_true(q.host_used() <= 15_000L)
    assert_true(q.tenant_usage_of("t1").bytes <= 12_000L)
    assert_true(q.tenant_usage_of("t2").bytes <= 12_000L)
    assert_true(q.session_usage_of("s1").bytes <= 5_000L)
    assert_true(q.session_usage_of("s2").bytes <= 9_000L)
    assert_true(q.session_usage_of("s3").bytes <= 9_000L)
  }
  assert_true(admitted > 0 && denied > 0)
  // Reconcile usage cleanly.
  assert_true(
    q.reconcile_tenant_usage("t1", { ..ResourceUsage::zero(), bytes: 1_024L, inodes: 1L })
    is Ok(_),
  )
  assert_eq(q.tenant_usage_of("t1").bytes, 1_024L)

  // 2. Missing mount slot without ssd_only MUST fail without publishing; ssd_only succeeds and survives restart!
  let store1 = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  let prov = ts_make_caller(
    "tenant-ssd",
    "tenant-ssd",
    1003,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-ssd",
  )
  match
    store1.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-no-slot",
      tenant_id: "tenant-ssd",
      workspace_id: "ws-ssd",
      registered_uid: 1003,
      initial_holder_id: "coord-ssd",
      initial_holder_spki_sha256: ts_test_hex("coord-ssd"),
      tenant_limits: ts_test_limits(),
      mount_slot: None,
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    }) {
    Err(e) => assert_eq(e.code, "NO_PROVISIONED_MOUNT_SLOT")
    Ok(_) => abort("bootstrap without mount slot and ssd_only=false must fail")
  }
  assert_eq(
    match store1.list_visible_tenants() {
      Ok(ts) => ts.length()
      Err(e) => abort(e.message)
    },
    0,
  )
  let bs_ssd = match
    store1.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-ssd-only",
      tenant_id: "tenant-ssd",
      workspace_id: "ws-ssd",
      registered_uid: 1003,
      initial_holder_id: "coord-ssd",
      initial_holder_spki_sha256: ts_test_hex("coord-ssd"),
      tenant_limits: ts_test_limits(),
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_001L,
    }) {
    Ok(r) => r
    Err(e) => abort("ssd_only bootstrap failed: " + e.message)
  }
  store1.close()

  // Reopen TenantStore after restart and verify durability!
  let store2 = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store2.close()
  let ssd_leaf = ts_make_caller(
    "tenant-ssd",
    "tenant-ssd/ws-ssd",
    1003,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "ssd-leaf",
  )
  let hv = match
    store2.query_handoff(ssd_leaf, "tenant-ssd", "ws-ssd", 5_002_000L) {
    Ok(h) => h
    Err(e) => abort("handoff after restart failed: " + e.message)
  }
  assert_eq(hv.durable_anchor_head_hash, bs_ssd.durable_anchor_head_hash)
  assert_eq(hv.holder_epoch, 0L)
  assert_eq(hv.stage_status, StageDisabled)
  let rdr = match
    store2.pin_kg_reader(
      ssd_leaf,
      "tenant-ssd",
      "ws-ssd",
      "sess-ssd-rdr",
      5_002_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("pin ssd_only reader after restart failed: " + e.message)
  }
  assert_eq(rdr.storage_origin(), @ramdisk.SsdAuthoritativeFallback)
  assert_eq(rdr.generation(), 0L)
  store2.release_kg_reader(rdr)
}

///|
test "DMT-010 & DMT-027 adversarial: parent symlink root swap and tampered 0400 tmpfs fallback" {
  let (base, state_dir) = ts_mk_test_root("dmt010_027_tamper")
  defer ts_cleanup_dir(base)

  // 1. Replace `<state_dir>/tenants/tenant-x/workspaces` with symlink to `tenant-y/workspaces` -> DENIED!
  let ws_y = match workspace_ssd_dir(state_dir, "tenant-y", "ws-y") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let tx_root = match tenant_ssd_root(state_dir, "tenant-x") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let ty_root = match tenant_ssd_root(state_dir, "tenant-y") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  ignore(@ramdisk.mkdir_p(ws_y, mode=0o700))
  ignore(@ramdisk.mkdir_p(tx_root, mode=0o700))
  ignore(
    @ramdisk.run_argv_absolute([
      "/bin/ln",
      "-s",
      @ramdisk.path_join(ty_root, "workspaces"),
      @ramdisk.path_join(tx_root, "workspaces"),
    ]),
  )
  let caller_x = ts_make_caller(
    "tenant-x",
    "tenant-x/ws-y",
    1010,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "cx",
  )
  match
    confined_write_tenant_ssd_artifact(
      state_dir,
      test_instance_hex,
      caller_x,
      "tenant-x",
      "ws-y",
      1010,
      "pwn.txt",
      @ramdisk.str_to_utf8("escaped"),
      @contracts.CAP_FLUSH,
      5_000_000L,
      Map([]),
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "SYMLINK_ESCAPE_DENIED")
    }
    Ok(_) => abort("parent symlinked workspaces dir must be rejected")
  }

  // 2. Tampering with a committed tmpfs projection's permissions (0400 -> 0644) forces verified SSD fallback!
  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()
  let mount_z = ts_make_mount_slot(base, "tenant-z", 1011)
  let prov = ts_make_caller(
    "tenant-z",
    "tenant-z",
    1011,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-z",
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-z",
      tenant_id: "tenant-z",
      workspace_id: "ws-z",
      registered_uid: 1011,
      initial_holder_id: "coord-z",
      initial_holder_spki_sha256: ts_test_hex("coord-z"),
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_z),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  let z_caller = ts_make_caller(
    "tenant-z",
    "tenant-z/ws-z",
    1011,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "z-leaf",
  )
  let ing = match
    store.kg_ingest_hydrate(
      z_caller,
      "tenant-z",
      "ws-z",
      ts_build_crypto_kg_fixture("ws-z", 15, "z1"),
      "sess-z",
      5_001L,
    ) {
    Ok(r) => r
    Err(e) => abort(e.message)
  }
  assert_eq(ing.storage_origin, @ramdisk.RamTmpfsProjection)
  // Tamper mode from 0400 -> 0644 on tmpfs file!
  match ing.ram_rel_path {
    Some(rrel) => {
      let full_ram = @ramdisk.path_join(mount_z.mount_path, rrel)
      ignore(@ramdisk.chmod(full_ram, 0o644))
    }
    None => abort("expected ram_rel_path")
  }
  let rdr = match
    store.pin_kg_reader(
      z_caller,
      "tenant-z",
      "ws-z",
      "sess-z-rdr",
      5_002_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("fallback on tampered 0644 mode failed: " + e.message)
  }
  assert_eq(rdr.generation(), 1L)
  assert_eq(rdr.graph_digest(), ing.graph_digest)
  assert_eq(rdr.storage_origin(), @ramdisk.SsdAuthoritativeFallback)
  store.release_kg_reader(rdr)
}

