///|
/// Comprehensive whitebox test suite for `hoskinson/agentic_ramdisk/tenant_store`
/// covering `DMT-010`, `DMT-011`, `DMT-012`, `DMT-013`, `DMT-016`, `DMT-024`,
/// `DMT-025`, `DMT-026`, `DMT-027`, `DMT-028`, and Remediation Wave R1A
/// negative controls (`RB-06`, `RB-15`, `RB-16`, `Note 10`).

///|
/// Canonical 16-byte (32 lowercase hex) Dreamscape instance ID (`RB-06`).
let test_instance_hex : String = "0123456789abcdef0123456789abcdef"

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
  @contracts.CAP_HOLDER_TRANSFER |
  @contracts.CAP_TENANT_BOOTSTRAP |
  @contracts.CAP_MOUNT_REGISTER
}

///|
/// Creates an isolated test root under `/tmp/selune-v030-cell02/...` and a
/// secondary mount root under `/mnt/ai-scratch/...` when writable, else
/// `/dev/shm/selune-v030-cell02/test-mnts/...` (a distinct Linux tmpfs mount on
/// hosts without `/mnt/ai-scratch`), else `/tmp/selune-v030-cell02/test-mnts/...`,
/// so multi-tenant tests exercise two distinct OS mounts with distinct
/// `(dev_id, mnt_id)` (`RB-15`) portably across developer hosts and CI.
fn ts_mk_test_root(tag : String) -> (String, String, String) {
  let nonce = @ramdisk.getpid().to_string() +
    "_" +
    @ramdisk.clock_monotonic_ns().to_string()
  let tmp_base = "/tmp/selune-v030-cell02/" + tag + "_" + nonce
  let state_dir = @ramdisk.path_join(tmp_base, "ssd_state")
  match @ramdisk.mkdir_p(state_dir, mode=0o700) {
    Err(e) => abort("failed creating test state_dir: " + e.message())
    Ok(_) => ()
  }
  let candidates : Array[String] = [
    "/mnt/ai-scratch/mbt-cells/r4-cell02/test-mnts/" + tag + "_" + nonce,
    "/dev/shm/selune-v030-cell02/test-mnts/" + tag + "_" + nonce,
    "/tmp/selune-v030-cell02/test-mnts/" + tag + "_" + nonce,
  ]
  let mut scratch_mnt_base = ""
  let mut last_err = ""
  for cand in candidates {
    let parent_probe = if cand.has_prefix("/mnt/ai-scratch/") {
      "/mnt/ai-scratch"
    } else if cand.has_prefix("/dev/shm/") {
      "/dev/shm"
    } else {
      "/tmp"
    }
    if !@ramdisk.is_dir(parent_probe) {
      continue
    }
    match @ramdisk.mkdir_p(cand, mode=0o700) {
      Ok(_) => {
        scratch_mnt_base = cand
        break
      }
      Err(e) => last_err = e.message()
    }
  }
  if scratch_mnt_base == "" {
    abort("failed creating scratch_mnt_base: " + last_err)
  }
  (tmp_base, state_dir, scratch_mnt_base)
}

///|
fn ts_cleanup_dir(path : String) -> Unit {
  if path.length() > 16 &&
    (path.has_prefix("/tmp/selune-v030-cell02/") ||
    path.has_prefix("/dev/shm/selune-v030-cell02/test-mnts/") ||
    path.has_prefix("/mnt/ai-scratch/mbt-cells/r4-cell02/test-mnts/")) {
    ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", path]))
  }
}

///|
fn ts_make_mount_slot_in(
  mount_root : String,
  tenant_id : String,
  uid : Int,
  max_bytes? : Int64 = 67_108_864L,
  max_inodes? : Int64 = 4096L,
) -> TenantMountRegistration {
  let mpath = @ramdisk.path_join(mount_root, tenant_id)
  match @ramdisk.mkdir_p(mpath, mode=0o700) {
    Err(e) => abort("failed mkdir mount slot: " + e.message())
    Ok(_) => ()
  }
  let canon = match @ramdisk.canonicalize_path(mpath) {
    Err(e) => abort("failed canonicalize mount slot: " + e.message())
    Ok(p) => p
  }
  let st = match @ramdisk.stat_mount(canon) {
    Err(e) => abort("failed stat_mount: " + e.message())
    Ok(s) => s
  }
  let mnt_id = match @ramdisk.stat_mount_id(canon) {
    Err(e) => abort("failed stat_mount_id: " + e.message())
    Ok(id) => id
  }
  let noswap_supported = match @ramdisk.verify_mount_noswap(canon) {
    Ok(v) => v
    Err(_) => false
  }
  {
    tenant_id,
    mount_path: canon,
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
/// Pre-registers a tenant mount slot in `store.provisioned_mounts` (`RB-15`).
fn ts_provision_mount(
  store : TenantStore,
  provisioner : CallerIdentity,
  slot : TenantMountRegistration,
  now_utc_s? : Int64 = 5_000L,
) -> TenantMountRegistration {
  match store.register_provisioned_mount(provisioner, slot, now_utc_s) {
    Ok(reg) => reg
    Err(e) =>
      abort("register_provisioned_mount failed: " + e.code + " " + e.message)
  }
}

///|
/// Helper opening a tenant lease broker and issuing a valid fresh leaf lease
/// for an active workspace holder (`RB-06`).
fn ts_issue_writer_lease(
  broker : TenantLeaseBroker,
  writer : CallerIdentity,
  workspace_id : String,
  uid : Int,
  tenant_limits : @contracts.TenantLimits,
  authority_rev : Int64,
  now_ms : Int64,
  expected_holder_epoch? : Int64 = 0L,
) -> WriteLeaseContext {
  let dlv = match
    broker.begin_recall_delivery(
      writer,
      workspace_id,
      Some(uid),
      ts_test_hex("recall:" + workspace_id + ":" + now_ms.to_string()),
      authority_rev,
      now_ms,
    ) {
    Ok(d) => d
    Err(e) => abort("begin_recall_delivery failed: " + e.code + " " + e.message)
  }
  let lease = match
    broker.complete_recall_and_issue_lease(
      writer,
      dlv.delivery_id,
      tenant_limits,
      Some(uid),
      now_ms,
      0L,
      0L,
    ) {
    Ok(l) => l
    Err(e) =>
      abort(
        "complete_recall_and_issue_lease failed: " + e.code + " " + e.message,
      )
  }
  {
    broker,
    lease_id: lease.lease_id,
    expected_holder_epoch,
    observed_turns: 1L,
    observed_tokens: 100L,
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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt010")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let mount_a = ts_make_mount_slot_in(scratch_mnt, "tenant-a", 1001)
  let mount_b = ts_make_mount_slot_in(tmp_base, "tenant-b", 1002)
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
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "a",
  )
  let caller_b = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "b",
  )
  let caller_a_wrong_uid = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "a-spoof",
  )
  let revoked : Map[String, Bool] = Map([])
  let now_ms = 5_000_000L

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
  let (tmp_base, _state_dir, scratch_mnt) = ts_mk_test_root("dmt011")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let mount_a = ts_make_mount_slot_in(
    scratch_mnt,
    "tenant-a",
    1001,
    max_bytes=10_000L,
    max_inodes=20L,
  )
  let mount_b = ts_make_mount_slot_in(
    tmp_base,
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
  assert_eq(ledger.session_usage_of("tenant-a", "sess-a1").bytes, 4_000L)
  assert_eq(ledger.tenant_usage_of("tenant-a").bytes, 4_000L)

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

  ignore(ledger.release("r1"))
  ignore(ledger.release("r2"))
  ignore(ledger.release("r4"))
  assert_eq(ledger.tenant_usage_of("tenant-a").bytes, 0L)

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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt012_013")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let mount_a = ts_make_mount_slot_in(scratch_mnt, "tenant-a", 1001)
  let mount_b = ts_make_mount_slot_in(tmp_base, "tenant-b", 1002)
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
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pub-a",
    session_id="sess-pub-a",
  )
  let pub_b = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pub-b",
    session_id="sess-pub-b",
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

  assert_eq(rec_a_rev1.row_count, 4)
  assert_eq(rec_a_rev1.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(rec_b_rev1.storage_origin, @ramdisk.RamTmpfsProjection)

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

  let read_b_live = match
    read_verified_projection_page(rec_b_rev1, Some(mount_b), ledger, 0, 10) {
    Ok(r) => r
    Err(e) => abort("Tenant B live read failed: " + e.message)
  }
  assert_eq(read_b_live.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(read_b_live.rows.length(), 1)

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

  let grants = ReadGrantRegistry::new(test_instance_hex)
  let tenant_a_ca = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", None),
    1001,
    @contracts.TenantCa,
    ts_all_tenant_caps(),
    "tenant-a-ca",
  )
  let foreign_b_ca = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", None),
    1002,
    @contracts.TenantCa,
    ts_all_tenant_caps(),
    "tenant-b-ca",
  )
  let grantee_b_k1 = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK | @contracts.CAP_KG_INGEST | @contracts.CAP_CHECKPOINT,
    "grantee-b-k1",
  )
  let grantee_b_k2 = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "grantee-b-k2",
  )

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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt016")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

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
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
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
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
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
    @contracts.canonical_tenant_namespace("tenant-a", None),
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
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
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
  assert_eq(lease.effective_ttl_ms, 8_000L)
  assert_eq(lease.max_turns, 4L)
  assert_eq(lease.max_tokens, 500L)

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

  assert_true(
    broker.apply_lifecycle_event("sess-1", @contracts.PreCompact) is Ok(_),
  )
  broker.close()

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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt025_026")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort("open store failed: " + e.message)
  }
  defer store.close()

  let provisioner = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-master",
  )
  let alpha_caller = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-alpha")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "alpha-leaf",
    session_id="sess-alpha-gen0",
  )
  let mount_alpha = ts_provision_mount(
    store,
    provisioner,
    ts_make_mount_slot_in(scratch_mnt, "tenant-alpha", 1001),
  )
  let req_no_origin : BootstrapRequest = {
    intent_id: "intent-alpha-1",
    tenant_id: "tenant-alpha",
    workspace_id: "ws-alpha",
    registered_uid: 1001,
    initial_holder_id: "coord-alpha",
    initial_holder_spki_sha256: alpha_caller.spki_sha256,
    tenant_limits: ts_test_limits(),
    mount_slot: Some(mount_alpha),
    ssd_only: false,
    origin_dir: None,
    now_utc_s: 5_000L,
  }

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

  let bs2 = match store.bootstrap_tenant_workspace(provisioner, req_no_origin) {
    Ok(r) => r
    Err(e) => abort("second idempotent retry failed: " + e.message)
  }
  assert_eq(bs1.durable_anchor_head_hash, bs2.durable_anchor_head_hash)
  assert_eq(bs1.receipt_id, bs2.receipt_id)

  let alt_origin = @ramdisk.path_join(tmp_base, "origin_alpha")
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

  // Open tenant-alpha lease broker and issue a valid holder lease for checkpoint test.
  let broker_alpha = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-alpha/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-alpha",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_alpha.close()

  let alpha_lctx = ts_issue_writer_lease(
    broker_alpha,
    alpha_caller,
    "ws-alpha",
    1001,
    ts_test_limits(),
    0L,
    5_000_000L,
  )
  match
    store.checkpoint_workspace(
      alpha_caller,
      "tenant-alpha",
      "ws-alpha",
      5_001L,
      alpha_lctx,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 2)
      assert_eq(e.code, "STAGE_NOT_CONFIGURED")
    }
    Ok(_) => abort("checkpoint without origin must return STAGE_NOT_CONFIGURED")
  }

  let staged_caller = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-staged")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "alpha-staged-leaf",
    session_id="sess-alpha-staged",
  )
  let req_with_origin : BootstrapRequest = {
    intent_id: "intent-alpha-staged",
    tenant_id: "tenant-alpha",
    workspace_id: "ws-staged",
    registered_uid: 1001,
    initial_holder_id: "coord-alpha",
    initial_holder_spki_sha256: staged_caller.spki_sha256,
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
  let staged_lctx = ts_issue_writer_lease(
    broker_alpha,
    staged_caller,
    "ws-staged",
    1001,
    ts_test_limits(),
    0L,
    5_002_000L,
  )
  let ckpt = match
    store.checkpoint_workspace(
      staged_caller,
      "tenant-alpha",
      "ws-staged",
      5_003L,
      staged_lctx,
    ) {
    Ok(c) => c
    Err(e) => abort("immediate checkpoint with origin failed: " + e.message)
  }
  assert_eq(ckpt.checkpoint_seq, 1L)
  assert_eq(ckpt.holder_epoch, 0L)
  assert_eq(ckpt.file_count, 1)
  assert_eq(ckpt.manifest_digest_hex.length(), 64)
}

///|
test "DMT-027: atomic kg ingest --hydrate on >=93KB Crypto fixture, 0400 parity, pre-pub rollback, and post-commit SSD fallback" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt027")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let prov = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-crypto",
  )
  let mount_crypto = ts_provision_mount(
    store,
    prov,
    ts_make_mount_slot_in(scratch_mnt, "tenant-crypto", 1001),
  )
  let writer = ts_make_caller(
    "tenant-crypto",
    @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "writer-crypto",
    session_id="sess-writer",
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-crypto",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: writer.spki_sha256,
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_crypto),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  let broker = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-crypto/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-crypto",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker.close()

  let lctx = ts_issue_writer_lease(
    broker,
    writer,
    "ws-crypto",
    1001,
    ts_test_limits(),
    0L,
    5_000_000L,
  )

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
      lctx,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TIER0_PROJECTION_VIOLATION")
    }
    Ok(_) => abort("OwnerAuthenticated KG node must be denied")
  }

  let snap1 = ts_build_crypto_kg_fixture("ws-crypto", 160, "gen1")
  let ing1 = match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap1,
      "sess-writer",
      5_002L,
      { ..lctx, observed_turns: 2L, observed_tokens: 200L },
    ) {
    Ok(r) => r
    Err(e) => abort("Gen 1 ingest failed: " + e.code + " " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_eq(ing1.holder_epoch, 0L)
  assert_true(ing1.size_bytes >= 93_000L)
  assert_eq(ing1.projection_mode, 0o400)
  assert_eq(ing1.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_eq(ing1.ram_sha256, Some(ing1.ssd_sha256))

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
        { ..lctx, observed_turns: 3L, observed_tokens: 300L },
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

  match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap2,
      "sess-writer",
      5_004L,
      { ..lctx, observed_turns: 4L, observed_tokens: 400L },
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

  let ing2 = match
    store.kg_ingest_hydrate(
      writer,
      "tenant-crypto",
      "ws-crypto",
      snap2,
      "sess-writer",
      5_005L,
      { ..lctx, observed_turns: 5L, observed_tokens: 500L },
    ) {
    Ok(r) => r
    Err(e) => abort("Gen 2 ingest failed: " + e.code + " " + e.message)
  }
  assert_eq(ing2.generation, 2L)
  assert_eq(ing2.storage_origin, @ramdisk.RamTmpfsProjection)
  assert_true(ing2.graph_digest != ing1.graph_digest)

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
      "sess-writer",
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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt028")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let prov = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-root",
  )
  // Two genuinely distinct OS tmpfs mounts (`/mnt/ai-scratch` vs `/tmp`)!
  let mount_crypto = ts_provision_mount(
    store,
    prov,
    ts_make_mount_slot_in(scratch_mnt, "tenant-crypto", 1001),
  )
  let mount_pfm = ts_provision_mount(
    store,
    prov,
    ts_make_mount_slot_in(tmp_base, "tenant-pfm", 1002),
  )
  let pfm_origin = @ramdisk.path_join(tmp_base, "pfm_origin")
  ignore(@ramdisk.mkdir_p(pfm_origin, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(
      @ramdisk.path_join(pfm_origin, "pfm_state.txt"),
      "pfm-v1",
    ),
  )

  let tlim = ts_test_limits(
    max_bytes=67_108_864L,
    max_inodes=4096L,
    max_pinned_generations=13,
  )
  let crypto_writer = ts_make_caller(
    "tenant-crypto",
    @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "crypto-writer",
    session_id="sess-crypto-writer",
    limits=tlim,
  )
  let pfm_writer = ts_make_caller(
    "tenant-pfm",
    @contracts.canonical_tenant_namespace("tenant-pfm", Some("ws-pfm")),
    1002,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "pfm-writer",
    session_id="sess-pfm-writer",
    limits=tlim,
  )

  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-crypto-28",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: crypto_writer.spki_sha256,
      tenant_limits: tlim,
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
      initial_holder_spki_sha256: pfm_writer.spki_sha256,
      tenant_limits: tlim,
      mount_slot: Some(mount_pfm),
      ssd_only: false,
      origin_dir: Some(pfm_origin),
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  let broker_crypto = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-crypto/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-crypto",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_crypto.close()
  let broker_pfm = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-pfm/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-pfm",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_pfm.close()

  let crypto_lctx = ts_issue_writer_lease(
    broker_crypto,
    crypto_writer,
    "ws-crypto",
    1001,
    tlim,
    0L,
    5_000_000L,
  )
  let pfm_lctx = ts_issue_writer_lease(
    broker_pfm,
    pfm_writer,
    "ws-pfm",
    1002,
    tlim,
    0L,
    5_000_000L,
  )

  let ing1 = match
    store.kg_ingest_hydrate(
      crypto_writer,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 150, "gen1"),
      "sess-crypto-writer",
      5_001L,
      crypto_lctx,
    ) {
    Ok(r) => r
    Err(e) => abort("Crypto Gen 1 failed: " + e.code + " " + e.message)
  }
  assert_eq(ing1.generation, 1L)
  assert_eq(ing1.storage_origin, @ramdisk.RamTmpfsProjection)

  let leaf_lim = ts_test_limits(
    max_bytes=16_777_216L,
    max_inodes=256L,
    max_pinned_generations=2,
  )
  let gen1_readers : Array[PinnedKgReader] = []
  for i = 1; i <= 10; i = i + 1 {
    let leaf = ts_make_caller(
      "tenant-crypto",
      @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
      1001,
      @contracts.SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "crypto-leaf-" + i.to_string(),
      session_id="sess-leaf-" + i.to_string(),
      limits=leaf_lim,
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

  let ing2 = match
    store.kg_ingest_hydrate(
      crypto_writer,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 165, "gen2"),
      "sess-crypto-writer",
      5_003L,
      { ..crypto_lctx, observed_turns: 2L, observed_tokens: 200L },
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
        {
          ..pfm_lctx,
          observed_turns: c.to_int64(),
          observed_tokens: c.to_int64() * 100L,
        },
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
      { ..crypto_lctx, observed_turns: 3L, observed_tokens: 300L },
    ) {
    Ok(r) => r
    Err(e) => abort("Crypto Gen 3 failed during 10 pinned readers: " + e.message)
  }
  assert_eq(ing3.generation, 3L)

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

  let gen3_readers : Array[PinnedKgReader] = []
  for i = 11; i <= 13; i = i + 1 {
    let leaf = ts_make_caller(
      "tenant-crypto",
      @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
      1001,
      @contracts.SessionLeaf,
      @contracts.CAP_READER_PROFILE_MASK,
      "crypto-leaf-" + i.to_string(),
      session_id="sess-leaf-" + i.to_string(),
      limits=leaf_lim,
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

  let leaf14 = ts_make_caller(
    "tenant-crypto",
    @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "crypto-leaf-14",
    session_id="sess-leaf-14",
    limits=leaf_lim,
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
  for rdr in gen3_readers {
    assert_eq(rdr.generation(), 3L)
    assert_eq(rdr.graph_digest(), ing3.graph_digest)
    match rdr.count_nodes_and_edges() {
      Ok((n, _)) => assert_eq(n, 180L)
      Err(e) => abort(e.message)
    }
  }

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

  let pfm_rdr = match
    store.pin_kg_reader(
      pfm_writer,
      "tenant-pfm",
      "ws-pfm",
      "sess-pfm-writer",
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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt012_013_adv")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let bad_proj_path = @ramdisk.path_join(tmp_base, "tampered_proj.sqlite")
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

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let master = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "master-issuer",
  )
  let mount_crypto = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(scratch_mnt, "tenant-crypto", 1001),
  )
  let mount_pfm = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(tmp_base, "tenant-pfm", 1002),
  )
  let crypto_w = ts_make_caller(
    "tenant-crypto",
    @contracts.canonical_tenant_namespace("tenant-crypto", Some("ws-crypto")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "cw",
    session_id="sess-cw",
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-c-adv",
      tenant_id: "tenant-crypto",
      workspace_id: "ws-crypto",
      registered_uid: 1001,
      initial_holder_id: "coord-crypto",
      initial_holder_spki_sha256: crypto_w.spki_sha256,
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

  let broker_c = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-crypto/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-crypto",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_c.close()
  let cw_lctx = ts_issue_writer_lease(
    broker_c,
    crypto_w,
    "ws-crypto",
    1001,
    ts_test_limits(),
    0L,
    5_000_000L,
  )

  let ing1 = match
    store.kg_ingest_hydrate(
      crypto_w,
      "tenant-crypto",
      "ws-crypto",
      ts_build_crypto_kg_fixture("ws-crypto", 12, "r1"),
      "sess-cw",
      5_001L,
      cw_lctx,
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
      { ..cw_lctx, observed_turns: 2L, observed_tokens: 200L },
    ) {
    Ok(r) => r
    Err(e) => abort(e.message)
  }

  let pfm_k1 = ts_make_caller(
    "tenant-pfm",
    @contracts.canonical_tenant_namespace("tenant-pfm", Some("ws-pfm")),
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "pfm-k1",
    session_id="sess-pfm-k1",
  )
  let pfm_k2 = ts_make_caller(
    "tenant-pfm",
    @contracts.canonical_tenant_namespace("tenant-pfm", Some("ws-pfm")),
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "pfm-k2",
    session_id="sess-pfm-k2",
  )

  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-k1",
      5_003_000L,
    ) {
    Err(e) => assert_eq(e.exit_code(), 3)
    Ok(r) => {
      store.release_kg_reader(r)
      abort("cross-tenant KG read without grant must be denied")
    }
  }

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

  let rdr_shared = match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-k1",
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

  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-k1",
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

  assert_true(store.revoke_cert(master.cert_der_sha256, now_utc_s=5_005L) is Ok(_))
  match
    store.pin_kg_reader(
      pfm_k1,
      "tenant-crypto",
      "ws-crypto",
      "sess-pfm-k1",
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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt011_025_restart")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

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
    assert_true(q.host_used() <= 15_000L)
    assert_true(q.tenant_usage_of("t1").bytes <= 12_000L)
    assert_true(q.tenant_usage_of("t2").bytes <= 12_000L)
    assert_true(q.session_usage_of("t1", "s1").bytes <= 5_000L)
    assert_true(q.session_usage_of("t1", "s2").bytes <= 9_000L)
    assert_true(q.session_usage_of("t2", "s3").bytes <= 9_000L)
  }
  assert_true(admitted > 0 && denied > 0)
  assert_true(
    q.reconcile_tenant_usage("t1", { ..ResourceUsage::zero(), bytes: 1_024L, inodes: 1L })
    is Ok(_),
  )
  assert_eq(q.tenant_usage_of("t1").bytes, 1_024L)

  let store1 = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  let prov = ts_make_caller(
    "",
    "",
    0,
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
  let pre_restart_bytes = store1.quota_ledger().tenant_usage_of("tenant-ssd").bytes
  let pre_restart_inodes = store1.quota_ledger().tenant_usage_of("tenant-ssd").inodes
  assert_true(pre_restart_bytes > 0L)
  assert_true(pre_restart_inodes > 0L)
  store1.close()

  let store2 = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store2.close()
  // RB-16: durable tenant byte & inode usage MUST survive reopen!
  assert_eq(
    store2.quota_ledger().tenant_usage_of("tenant-ssd").bytes,
    pre_restart_bytes,
  )
  assert_eq(
    store2.quota_ledger().tenant_usage_of("tenant-ssd").inodes,
    pre_restart_inodes,
  )

  let ssd_leaf = ts_make_caller(
    "tenant-ssd",
    @contracts.canonical_tenant_namespace("tenant-ssd", Some("ws-ssd")),
    1003,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "ssd-leaf",
    session_id="sess-ssd-rdr",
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
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("dmt010_027_tamper")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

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
    @contracts.canonical_tenant_namespace("tenant-x", Some("ws-y")),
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

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()
  let prov = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "prov-z",
  )
  let mount_z = ts_provision_mount(
    store,
    prov,
    ts_make_mount_slot_in(scratch_mnt, "tenant-z", 1011),
  )
  let z_caller = ts_make_caller(
    "tenant-z",
    @contracts.canonical_tenant_namespace("tenant-z", Some("ws-z")),
    1011,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "z-leaf",
    session_id="sess-z",
  )
  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-z",
      tenant_id: "tenant-z",
      workspace_id: "ws-z",
      registered_uid: 1011,
      initial_holder_id: "coord-z",
      initial_holder_spki_sha256: z_caller.spki_sha256,
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_z),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  let broker_z = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-z/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-z",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_z.close()
  let z_lctx = ts_issue_writer_lease(
    broker_z,
    z_caller,
    "ws-z",
    1011,
    ts_test_limits(),
    0L,
    5_000_000L,
  )
  let ing = match
    store.kg_ingest_hydrate(
      z_caller,
      "tenant-z",
      "ws-z",
      ts_build_crypto_kg_fixture("ws-z", 15, "z1"),
      "sess-z",
      5_001L,
      z_lctx,
    ) {
    Ok(r) => r
    Err(e) => abort(e.message)
  }
  assert_eq(ing.storage_origin, @ramdisk.RamTmpfsProjection)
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
      "sess-z",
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

///|
test "RB-06: canonical 32-hex instance ID, canonical tenant: namespaces, and mandatory active-holder + leaf-lease checks on writes" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("rb06")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  // 1. Non-32-hex instance IDs (including old 64-hex) MUST be rejected!
  let bad_64_hex = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  match TenantStore::open(state_dir, bad_64_hex) {
    Err(e) => {
      assert_eq(e.exit_code(), 2)
      assert_eq(e.code, "INVALID_INSTANCE_ID_HEX")
    }
    Ok(s) => {
      s.close()
      abort("64-hex instance ID must be rejected under RB-06")
    }
  }
  match TenantStore::open(state_dir, "short") {
    Err(e) => assert_eq(e.code, "INVALID_INSTANCE_ID_HEX")
    Ok(s) => {
      s.close()
      abort("short instance ID must be rejected")
    }
  }

  // 2. Canonical namespace checks: reject unprefixed `"tenant-a/ws-a"` and prefix smuggling;
  //    accept `"tenant:tenant-a/ws-a"`, `"tenant:tenant-a/*"`, `"tenant:tenant-a"`.
  assert_false(namespace_admits("tenant-a/ws-a", "tenant-a", Some("ws-a")))
  assert_false(namespace_admits("tenant:tenant-a", "tenant-ab", Some("ws-a")))
  assert_false(
    namespace_admits("tenant:tenant-a/ws-a", "tenant-a", Some("ws-a2")),
  )
  assert_true(
    namespace_admits("tenant:tenant-a/ws-a", "tenant-a", Some("ws-a")),
  )
  assert_true(namespace_admits("tenant:tenant-a/*", "tenant-a", Some("ws-a")))
  assert_true(namespace_admits("tenant:tenant-a", "tenant-a", Some("ws-a")))
  assert_true(namespace_admits("tenant:tenant-a/*", "tenant-a", None))

  // 3. Enforce active holder + live leaf lease on kg_ingest_hydrate AND checkpoint_workspace!
  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let prov = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "rb06-master",
  )
  let mount_a = ts_provision_mount(
    store,
    prov,
    ts_make_mount_slot_in(scratch_mnt, "tenant-a", 1001),
  )
  let origin_a = @ramdisk.path_join(tmp_base, "origin_a")
  ignore(@ramdisk.mkdir_p(origin_a, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(@ramdisk.path_join(origin_a, "f.txt"), "v1"),
  )

  let holder0 = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "holder0",
    session_id="sess-h0",
  )
  let impostor = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "impostor",
    session_id="sess-imp",
  )
  let holder1 = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "holder1",
    session_id="sess-h1",
  )

  assert_true(
    store.bootstrap_tenant_workspace(prov, {
      intent_id: "bs-rb06",
      tenant_id: "tenant-a",
      workspace_id: "ws-a",
      registered_uid: 1001,
      initial_holder_id: "holder-0",
      initial_holder_spki_sha256: holder0.spki_sha256,
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_a),
      ssd_only: false,
      origin_dir: Some(origin_a),
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  let broker = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-a/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-a",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker.close()

  // (a) Non-holder impostor WITH valid lease and CAP_KG_INGEST/CAP_CHECKPOINT MUST be rejected!
  let imp_lctx = ts_issue_writer_lease(
    broker,
    impostor,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_000_000L,
  )
  match
    store.kg_ingest_hydrate(
      impostor,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 6, "imp"),
      "sess-imp",
      5_001L,
      imp_lctx,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "NOT_ACTIVE_HOLDER")
    }
    Ok(_) => abort("non-holder writer must be refused")
  }
  match store.checkpoint_workspace(impostor, "tenant-a", "ws-a", 5_001L, imp_lctx) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "NOT_ACTIVE_HOLDER")
    }
    Ok(_) => abort("non-holder checkpoint must be refused")
  }

  // (b) Active holder with NO valid lease (unknown lease ID) MUST be refused (exit 5)!
  match
    store.kg_ingest_hydrate(
      holder0,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 6, "nolease"),
      "sess-h0",
      5_001L,
      {
        broker,
        lease_id: "0000000000000000000000000000000000000000000000000000000000000000",
        expected_holder_epoch: 0L,
        observed_turns: 1L,
        observed_tokens: 10L,
      },
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_NOT_FOUND")
    }
    Ok(_) => abort("holder without valid lease must be refused")
  }

  // (c) Active holder WITH valid fresh lease succeeds, then PreCompact fences it!
  let h0_lctx = ts_issue_writer_lease(
    broker,
    holder0,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_001_000L,
  )
  assert_true(
    store.kg_ingest_hydrate(
      holder0,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 6, "h0-ok"),
      "sess-h0",
      5_002L,
      h0_lctx,
    )
    is Ok(_),
  )
  assert_true(
    broker.apply_lifecycle_event("sess-h0", @contracts.PreCompact) is Ok(_),
  )
  match
    store.checkpoint_workspace(
      holder0,
      "tenant-a",
      "ws-a",
      5_003L,
      { ..h0_lctx, observed_turns: 2L, observed_tokens: 200L },
    ) {
    Err(e) => assert_eq(e.exit_code(), 5)
    Ok(_) => abort("PreCompact-fenced lease must be denied on checkpoint")
  }

  // (d) Holder transfer epoch 0 -> 1 fences old holder0 and admits incoming holder1 after fresh recall!
  let xfer = match
    store.advance_holder_epoch(
      holder0,
      "tenant-a",
      "ws-a",
      0L,
      "holder-1",
      holder1.spki_sha256,
      5_004L,
      broker,
    ) {
    Ok(r) => r
    Err(e) => abort("advance_holder_epoch failed: " + e.code + " " + e.message)
  }
  assert_eq(xfer.next_holder_epoch, 1L)
  assert_eq(xfer.authority_generation, 1L)

  // Outgoing holder0 with stale epoch 0 OR epoch 1 is DENIED!
  match
    store.kg_ingest_hydrate(
      holder0,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 8, "h0-stale"),
      "sess-h0",
      5_005L,
      { ..h0_lctx, expected_holder_epoch: 0L },
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "STALE_HOLDER_EPOCH")
    }
    Ok(_) => abort("stale holder epoch 0 must be denied")
  }
  // Incoming holder1 with fresh recall at authority_rev=1 and expected_holder_epoch=1 SUCCEEDS!
  let h1_lctx = ts_issue_writer_lease(
    broker,
    holder1,
    "ws-a",
    1001,
    ts_test_limits(),
    1L,
    5_005_000L,
    expected_holder_epoch=1L,
  )
  let ing_h1 = match
    store.kg_ingest_hydrate(
      holder1,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 10, "h1-ok"),
      "sess-h1",
      5_006L,
      h1_lctx,
    ) {
    Ok(r) => r
    Err(e) => abort("incoming holder1 ingest failed: " + e.code + " " + e.message)
  }
  assert_eq(ing_h1.generation, 2L)
  assert_eq(ing_h1.holder_epoch, 1L)
}

///|
test "RB-15 CRITICAL negative control: repeat bootstrap cannot rebind uid/limits/mount, provisioned-mount gate, state_dir confinement, and scoped mount registration" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("rb15_critical")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let master = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "rb15-master",
  )
  let alpha_lim = ts_test_limits(
    max_bytes=16_777_216L,
    max_inodes=512L,
    max_pinned_generations=8,
  )
  let beta_lim = ts_test_limits(
    max_bytes=16_777_216L,
    max_inodes=512L,
    max_pinned_generations=8,
  )

  // Distinct OS tmpfs mounts: alpha on /mnt/ai-scratch, beta on /tmp!
  let raw_alpha = ts_make_mount_slot_in(
    scratch_mnt,
    "tenant-alpha",
    1001,
    max_bytes=alpha_lim.max_bytes,
    max_inodes=alpha_lim.max_inodes,
  )
  let raw_beta = ts_make_mount_slot_in(
    tmp_base,
    "tenant-beta",
    1002,
    max_bytes=beta_lim.max_bytes,
    max_inodes=beta_lim.max_inodes,
  )

  // (0a) Unprovisioned mount slot MUST be denied with exact MOUNT_NOT_PROVISIONED (exit 3)!
  match
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-alpha-unprov",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-unprov",
      registered_uid: 1001,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: alpha_lim,
      mount_slot: Some(raw_alpha),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_NOT_PROVISIONED")
    }
    Ok(_) => abort("unprovisioned mount slot must be denied")
  }
  assert_false(
    @ramdisk.path_exists(
      @ramdisk.path_join(raw_alpha.mount_path, "tenants/tenant-alpha"),
    ),
  )

  // (0b) register_provisioned_mount capability & scope enforcement:
  // - MasterCa with ONLY CAP_TENANT_BOOTSTRAP (missing CAP_MOUNT_REGISTER) -> MOUNT_REGISTER_UNAUTHORIZED
  let master_bs_only = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    @contracts.CAP_TENANT_BOOTSTRAP,
    "rb15-master-bs-only",
  )
  match store.register_provisioned_mount(master_bs_only, raw_alpha, 5_000L) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_REGISTER_UNAUTHORIZED")
    }
    Ok(_) => abort("CAP_TENANT_BOOTSTRAP alone must NOT satisfy register_provisioned_mount")
  }
  // - TenantCa (even with CAP_MOUNT_REGISTER) -> MOUNT_REGISTER_UNAUTHORIZED
  let alpha_ca_reg = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", None),
    1001,
    @contracts.TenantCa,
    ts_all_tenant_caps(),
    "alpha-ca-reg",
    limits=alpha_lim,
  )
  match store.register_provisioned_mount(alpha_ca_reg, raw_alpha, 5_000L) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_REGISTER_UNAUTHORIZED")
    }
    Ok(_) => abort("TenantCa must NOT be allowed to register provisioned mounts")
  }
  // - TeamCa scoped to tenant-alpha trying to register a slot for tenant-delta -> MOUNT_REGISTER_SCOPE_DENIED
  let team_alpha_scoped = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", None),
    0,
    @contracts.TeamCa,
    @contracts.CAP_MOUNT_REGISTER | @contracts.CAP_TENANT_BOOTSTRAP,
    "team-alpha-scoped",
  )
  let raw_delta = ts_make_mount_slot_in(
    tmp_base,
    "tenant-delta",
    1004,
    max_bytes=alpha_lim.max_bytes,
    max_inodes=alpha_lim.max_inodes,
  )
  match store.register_provisioned_mount(team_alpha_scoped, raw_delta, 5_000L) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_REGISTER_SCOPE_DENIED")
    }
    Ok(_) => abort("TeamCa scoped to tenant-alpha must NOT register mount for tenant-delta")
  }
  // - TeamCa scoped via namespace_prefix="tenant:tenant-alpha/*" (tenant_id="") trying tenant-delta -> DENIED
  let team_alpha_ns = ts_make_caller(
    "",
    @contracts.canonical_tenant_namespace("tenant-alpha", None),
    0,
    @contracts.TeamCa,
    @contracts.CAP_MOUNT_REGISTER,
    "team-alpha-ns",
  )
  match store.register_provisioned_mount(team_alpha_ns, raw_delta, 5_000L) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_REGISTER_SCOPE_DENIED")
    }
    Ok(_) => abort("TeamCa with tenant-alpha namespace must NOT register mount for tenant-delta")
  }
  // - That same TeamCa registering its OWN covered tenant-alpha slot -> SUCCEEDS!
  let mount_alpha = ts_provision_mount(store, team_alpha_scoped, raw_alpha)
  // - Idempotent re-register with identical parameters succeeds, mutated params denied!
  assert_true(
    store.register_provisioned_mount(master, mount_alpha, 5_000L) is Ok(_),
  )
  match
    store.register_provisioned_mount(
      master,
      { ..mount_alpha, max_bytes: mount_alpha.max_bytes * 2L },
      5_000L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_ALREADY_PROVISIONED")
    }
    Ok(_) => abort("mutating already-provisioned mount params must be denied")
  }
  let mount_beta = ts_provision_mount(store, master, raw_beta)

  // Tampering slot parameters vs provisioned_mounts at bootstrap -> MOUNT_NOT_PROVISIONED!
  match
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-alpha-tamper-slot",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-tamper",
      registered_uid: 1001,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: alpha_lim,
      mount_slot: Some({ ..mount_alpha, max_bytes: mount_alpha.max_bytes * 2L }),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_NOT_PROVISIONED")
    }
    Ok(_) => abort("slot parameter mismatch against provisioned_mounts must be denied")
  }

  // Bootstrap tenant-alpha and tenant-beta cleanly with their provisioned mounts.
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-alpha-1",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-1",
      registered_uid: 1001,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: alpha_lim,
      mount_slot: Some(mount_alpha),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-beta-1",
      tenant_id: "tenant-beta",
      workspace_id: "ws-beta-1",
      registered_uid: 1002,
      initial_holder_id: "coord-beta",
      initial_holder_spki_sha256: ts_test_hex("holder-beta"),
      tenant_limits: beta_lim,
      mount_slot: Some(mount_beta),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  // (1) Kill mutation M15a (neutralized load_durable_tenant):
  //     Use an unscoped TeamCa with HUGE limits (10^13) so BOTH is_root_provisioner
  //     and attenuates_within pass, isolating the durable tenant rebind guard with
  //     EXACT single error codes (ZERO disjunctions!).
  let huge_lim = ts_test_limits(
    max_bytes=1_000_000_000_000L,
    max_inodes=1_000_000L,
  )
  let team_huge = ts_make_caller(
    "",
    "",
    0,
    @contracts.TeamCa,
    ts_all_tenant_caps(),
    "rb15-team-huge",
    limits=ts_test_limits(
      max_bytes=10_000_000_000_000L,
      max_inodes=10_000_000L,
    ),
  )

  // Exploit 1a: Rebind UID to 6666 on existing tenant-alpha -> exact TENANT_REBIND_UID_DENIED!
  match
    store.bootstrap_tenant_workspace(team_huge, {
      intent_id: "rb15-exploit-uid",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-evil-uid",
      registered_uid: 6666,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: alpha_lim,
      mount_slot: Some({ ..mount_alpha, registered_uid: 6666 }),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_001L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TENANT_REBIND_UID_DENIED")
    }
    Ok(_) => abort("RB-15 uid rebind must be denied")
  }

  // Exploit 1b: Escalate limits to 10^12 on existing tenant-alpha -> exact TENANT_REBIND_LIMITS_DENIED!
  match
    store.bootstrap_tenant_workspace(team_huge, {
      intent_id: "rb15-exploit-lim",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-evil-lim",
      registered_uid: 1001,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: huge_lim,
      mount_slot: Some(mount_alpha),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_002L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TENANT_REBIND_LIMITS_DENIED")
    }
    Ok(_) => abort("RB-15 limit escalation must be denied")
  }

  // Exploit 1c: Rebind existing tenant-alpha mount to tenant-beta's mount -> exact TENANT_REBIND_MOUNT_DENIED!
  let stolen_beta_slot : TenantMountRegistration = {
    ..mount_beta,
    tenant_id: "tenant-alpha",
    registered_uid: 1001,
  }
  match
    store.bootstrap_tenant_workspace(team_huge, {
      intent_id: "rb15-exploit-mount",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-alpha-evil-mnt",
      registered_uid: 1001,
      initial_holder_id: "coord-alpha",
      initial_holder_spki_sha256: ts_test_hex("holder-alpha"),
      tenant_limits: alpha_lim,
      mount_slot: Some(stolen_beta_slot),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_003L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TENANT_REBIND_MOUNT_DENIED")
    }
    Ok(_) => abort("RB-15 mount hijack into tenant-beta must be denied")
  }

  // (2) Kill mutations M15c (uid pre-check) & M15d (attenuates_within pre-check)
  //     using a TenantCa bootstrapping a BRAND-NEW tenant (load_durable_tenant == None)!
  let fresh_ca = ts_make_caller(
    "tenant-fresh",
    @contracts.canonical_tenant_namespace("tenant-fresh", None),
    1005,
    @contracts.TenantCa,
    @contracts.CAP_TENANT_BOOTSTRAP,
    "fresh-ca",
    limits=alpha_lim,
  )
  match
    store.bootstrap_tenant_workspace(fresh_ca, {
      intent_id: "rb15-m15c-uid",
      tenant_id: "tenant-fresh",
      workspace_id: "ws-fresh-1",
      registered_uid: 6666,
      initial_holder_id: "coord-fresh",
      initial_holder_spki_sha256: ts_test_hex("holder-fresh"),
      tenant_limits: alpha_lim,
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_004L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "PRINCIPAL_UID_MISMATCH")
    }
    Ok(_) => abort("M15c: TenantCa with mismatched principal UID must be denied")
  }
  match
    store.bootstrap_tenant_workspace(fresh_ca, {
      intent_id: "rb15-m15d-lim",
      tenant_id: "tenant-fresh",
      workspace_id: "ws-fresh-2",
      registered_uid: 1005,
      initial_holder_id: "coord-fresh",
      initial_holder_spki_sha256: ts_test_hex("holder-fresh"),
      tenant_limits: huge_lim,
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_004L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "TENANT_LIMITS_EXCEED_ISSUER")
    }
    Ok(_) => abort("M15d: TenantCa requesting limits above issuer cert must be denied")
  }

  // (3) Kill probe RB-15b (state_dir overlap in BOTH register_provisioned_mount & bootstrap):
  //     Reproduce Fable's exact counterexample: beta_ssd bootstrapped ssd_only=true,
  //     gamma TenantCa passes beta_ssd's workspace dir as its mount_path -> MOUNT_OVERLAPS_STATE_DIR!
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-beta-ssd",
      tenant_id: "tenant-beta-ssd",
      workspace_id: "ws-b1",
      registered_uid: 1006,
      initial_holder_id: "coord-bssd",
      initial_holder_spki_sha256: ts_test_hex("holder-bssd"),
      tenant_limits: beta_lim,
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_004L,
    })
    is Ok(_),
  )
  let beta_ws = match workspace_ssd_dir(state_dir, "tenant-beta-ssd", "ws-b1") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let gamma_ca = ts_make_caller(
    "tenant-gamma",
    @contracts.canonical_tenant_namespace("tenant-gamma", None),
    1003,
    @contracts.TenantCa,
    @contracts.CAP_TENANT_BOOTSTRAP,
    "gamma-ca",
    session_id="sg",
    limits=alpha_lim,
  )
  let evil_inside_state : TenantMountRegistration = {
    tenant_id: "tenant-gamma",
    mount_path: beta_ws,
    expected_dev_id: 0L,
    expected_mnt_id: 0L,
    expected_fs_magic: 0L,
    require_noswap: false,
    require_tmpfs: false,
    registered_uid: 1003,
    max_bytes: alpha_lim.max_bytes,
    max_inodes: alpha_lim.max_inodes,
  }
  match
    store.bootstrap_tenant_workspace(gamma_ca, {
      intent_id: "rb15b-probe-gamma",
      tenant_id: "tenant-gamma",
      workspace_id: "ws-g1",
      registered_uid: 1003,
      initial_holder_id: "coord-g",
      initial_holder_spki_sha256: ts_test_hex("holder-g"),
      tenant_limits: alpha_lim,
      mount_slot: Some(evil_inside_state),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_005L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_OVERLAPS_STATE_DIR")
    }
    Ok(_) => abort("probe RB-15b: mount_path inside state_dir must be denied")
  }
  assert_false(
    @ramdisk.path_exists(
      @ramdisk.path_join(beta_ws, "tenants/tenant-gamma/context/ws-g1/kg_gen0.sqlite"),
    ),
  )
  // Also reject inside, equal, and containing state_dir in register_provisioned_mount!
  let overlap_paths : Array[String] = [beta_ws, state_dir, tmp_base]
  for op in overlap_paths {
    match
      store.register_provisioned_mount(
        master,
        { ..evil_inside_state, mount_path: op },
        5_005L,
      ) {
      Err(e) => {
        assert_eq(e.exit_code(), 3)
        assert_eq(e.code, "MOUNT_OVERLAPS_STATE_DIR")
      }
      Ok(_) => abort("mount overlapping state_dir must be denied: " + op)
    }
  }

  // (4) Kill mutation M15b: cross-tenant `(dev_id, mnt_id)` collision MUST be denied!
  let gamma_slot_same_dev = ts_make_mount_slot_in(
    tmp_base,
    "tenant-gamma",
    1003,
    max_bytes=beta_lim.max_bytes,
    max_inodes=beta_lim.max_inodes,
  )
  match store.register_provisioned_mount(master, gamma_slot_same_dev, 5_005L) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_DEV_MNT_ALREADY_BOUND")
    }
    Ok(_) => abort("registering shared (dev_id, mnt_id) for another tenant must be denied")
  }
  match
    store.bootstrap_tenant_workspace(master, {
      intent_id: "rb15-exploit-gamma-dev",
      tenant_id: "tenant-gamma",
      workspace_id: "ws-gamma",
      registered_uid: 1003,
      initial_holder_id: "coord-gamma",
      initial_holder_spki_sha256: ts_test_hex("holder-gamma"),
      tenant_limits: beta_lim,
      mount_slot: Some(gamma_slot_same_dev),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_006L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "MOUNT_DEV_MNT_ALREADY_BOUND")
    }
    Ok(_) => abort("sharing (dev_id, mnt_id) across hostile tenants must be denied")
  }

  // Verify ZERO tenant-alpha files exist inside tenant-beta's mount!
  assert_false(
    @ramdisk.path_exists(
      @ramdisk.path_join(mount_beta.mount_path, "tenants/tenant-alpha"),
    ),
  )
  // Verify tenant-alpha's durable UID, limits, and mount are completely intact!
  assert_eq(store.tenant_uid_of("tenant-alpha"), Some(1001))
  assert_eq(store.quota_ledger().tenant_limits_of("tenant-alpha"), Some(alpha_lim))
  match store.tenant_mount_of("tenant-alpha") {
    Some(m) => assert_eq(m.mount_path, mount_alpha.mount_path)
    None => abort("tenant-alpha mount must remain intact")
  }
}

///|
test "RB-16 & Note 10 negative controls: session ceiling enforcement, shared session ID isolation, 1-byte fail-closed bootstrap, restart quota retention, and durable cert revocations" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("rb16_note10")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }

  let master = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "rb16-master",
  )
  let mount_a = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(scratch_mnt, "tenant-a", 1001),
  )
  let mount_b = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(tmp_base, "tenant-b", 1002),
  )

  // 1. RB-16: 1-byte tenant limit MUST fail-closed BEFORE writing ANY directory/file on SSD or tmpfs!
  let one_byte_lim = ts_test_limits(max_bytes=1L)
  match
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-1byte",
      tenant_id: "tenant-tiny",
      workspace_id: "ws-tiny",
      registered_uid: 1099,
      initial_holder_id: "coord-tiny",
      initial_holder_spki_sha256: ts_test_hex("coord-tiny"),
      tenant_limits: one_byte_lim,
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_000L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "TENANT_BYTE_QUOTA_EXCEEDED")
    }
    Ok(_) => abort("1-byte tenant limit must fail-closed on bootstrap")
  }
  let tiny_ws = match workspace_ssd_dir(state_dir, "tenant-tiny", "ws-tiny") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  assert_false(@ramdisk.path_exists(tiny_ws))

  // Also test a 40 KB limit (above 16 KB pre-check floor, below actual ~151 KB SQLite bundle):
  // MUST fail-closed at exact reserve BEFORE writing workspace or tmpfs, with zero files left!
  let tight_lim = ts_test_limits(max_bytes=40_000L)
  match
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-40kb",
      tenant_id: "tenant-tight",
      workspace_id: "ws-tight",
      registered_uid: 1098,
      initial_holder_id: "coord-tight",
      initial_holder_spki_sha256: ts_test_hex("coord-tight"),
      tenant_limits: tight_lim,
      mount_slot: None,
      ssd_only: true,
      origin_dir: None,
      now_utc_s: 5_000L,
    }) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "TENANT_BYTE_QUOTA_EXCEEDED")
    }
    Ok(_) => abort("40 KB tenant limit must fail-closed on ~151 KB bootstrap")
  }
  let tight_ws = match workspace_ssd_dir(state_dir, "tenant-tight", "ws-tight") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  assert_false(@ramdisk.path_exists(tight_ws))
  assert_eq(store.quota_ledger().tenant_limits_of("tenant-tight"), None)

  // 2. Bootstrap tenant-a and tenant-b with realistic ceilings.
  let a_lim = ts_test_limits(
    max_bytes=450_000L,
    max_inodes=64L,
    max_pinned_generations=8,
  )
  let b_lim = ts_test_limits(
    max_bytes=450_000L,
    max_inodes=64L,
    max_pinned_generations=8,
  )
  let writer_a = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "wa",
    session_id="shared-sess",
    limits=a_lim,
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-a-16",
      tenant_id: "tenant-a",
      workspace_id: "ws-a",
      registered_uid: 1001,
      initial_holder_id: "coord-a",
      initial_holder_spki_sha256: writer_a.spki_sha256,
      tenant_limits: a_lim,
      mount_slot: Some(mount_a),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-b-16",
      tenant_id: "tenant-b",
      workspace_id: "ws-b",
      registered_uid: 1002,
      initial_holder_id: "coord-b",
      initial_holder_spki_sha256: ts_test_hex("coord-b"),
      tenant_limits: b_lim,
      mount_slot: Some(mount_b),
      ssd_only: false,
      origin_dir: None,
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  // 3. RB-16: Leaf limited to max_pinned_generations=1 CANNOT hold 2 pinned generations!
  let leaf_pin1 = ts_make_caller(
    "tenant-a",
    @contracts.canonical_tenant_namespace("tenant-a", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "leaf-pin1",
    session_id="shared-sess",
    limits=ts_test_limits(
      max_bytes=400_000L,
      max_inodes=32L,
      max_pinned_generations=1,
    ),
  )
  // Mismatched free session_id argument MUST be rejected!
  match
    store.pin_kg_reader(
      leaf_pin1,
      "tenant-a",
      "ws-a",
      "forged-other-session",
      5_001_000L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "SESSION_ID_MISMATCH")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      abort("mismatched session_id argument must be rejected")
    }
  }
  let p1 = match
    store.pin_kg_reader(leaf_pin1, "tenant-a", "ws-a", "shared-sess", 5_001_000L) {
    Ok(r) => r
    Err(e) => abort("first pin failed: " + e.code + " " + e.message)
  }
  match
    store.pin_kg_reader(leaf_pin1, "tenant-a", "ws-a", "shared-sess", 5_001_000L) {
    Err(e) => {
      assert_eq(e.exit_code(), 4)
      assert_eq(e.code, "SESSION_PINNED_GEN_QUOTA_EXCEEDED")
    }
    Ok(r) => {
      store.release_kg_reader(r)
      store.release_kg_reader(p1)
      abort("leaf limited to 1 pinned generation must NOT hold 2")
    }
  }

  // 4. RB-16: Tenant-B using the EXACT same session_id `"shared-sess"` is NOT locked out!
  let leaf_b_shared = ts_make_caller(
    "tenant-b",
    @contracts.canonical_tenant_namespace("tenant-b", Some("ws-b")),
    1002,
    @contracts.SessionLeaf,
    @contracts.CAP_READER_PROFILE_MASK,
    "leaf-b-shared",
    session_id="shared-sess",
    limits=ts_test_limits(
      max_bytes=400_000L,
      max_inodes=32L,
      max_pinned_generations=2,
    ),
  )
  let pb1 = match
    store.pin_kg_reader(
      leaf_b_shared,
      "tenant-b",
      "ws-b",
      "shared-sess",
      5_001_000L,
    ) {
    Ok(r) => r
    Err(e) => abort("tenant-b using same session_id must NOT be locked out: " + e.code)
  }
  store.release_kg_reader(pb1)
  store.release_kg_reader(p1)

  // 5. Ingest a generation that exceeds remaining headroom -> fail-closed with zero bytes left on disk!
  let broker_a = match
    TenantLeaseBroker::open(
      @ramdisk.path_join(state_dir, "tenants/tenant-a/lease_broker.sqlite"),
      test_instance_hex,
      "tenant-a",
      "boot-1",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_a.close()
  let wa_lctx = ts_issue_writer_lease(
    broker_a,
    writer_a,
    "ws-a",
    1001,
    a_lim,
    0L,
    5_001_000L,
  )
  // 300 nodes > 250 KB * 2 (SSD + tmpfs) > 450 KB tenant ceiling -> DENIED (exit 4)!
  match
    store.kg_ingest_hydrate(
      writer_a,
      "tenant-a",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 300, "too-big"),
      "shared-sess",
      5_002L,
      wa_lctx,
    ) {
    Err(e) => assert_eq(e.exit_code(), 4)
    Ok(_) => abort("oversized KG ingest must fail-closed with exit 4")
  }
  let ws_a_dir = match workspace_ssd_dir(state_dir, "tenant-a", "ws-a") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  assert_false(@ramdisk.path_exists(@ramdisk.path_join(ws_a_dir, "kg_gen1.sqlite")))

  // 6. Note 10 + RB-16: Revoke `leaf_pin1`, record pre-restart bytes, close & reopen TenantStore!
  let bytes_before_reopen = store.quota_ledger().tenant_usage_of("tenant-a").bytes
  assert_true(bytes_before_reopen > 0L)
  assert_true(
    store.revoke_cert(leaf_pin1.cert_der_sha256, now_utc_s=5_003L) is Ok(_),
  )
  store.close()

  let store_reopened = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store_reopened.close()

  // Quotas did NOT reset to 0 across restart!
  assert_eq(
    store_reopened.quota_ledger().tenant_usage_of("tenant-a").bytes,
    bytes_before_reopen,
  )
  // Note 10: revoked cert STILL denied after restart!
  match
    store_reopened.pin_kg_reader(
      leaf_pin1,
      "tenant-a",
      "ws-a",
      "shared-sess",
      5_004_000L,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "CERT_REVOKED")
    }
    Ok(r) => {
      store_reopened.release_kg_reader(r)
      abort("revoked cert must remain revoked across TenantStore restart")
    }
  }
}

///|
test "N-1 / probe RB-06: foreign-path TenantLeaseBroker bypass is denied on checkpoint, ingest, and holder transfer" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("n1_probe_rb06")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let master = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "n1-master",
  )
  let mount_a = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(scratch_mnt, "tenant-alpha", 1001),
  )
  let origin_a = @ramdisk.path_join(tmp_base, "origin_alpha")
  ignore(@ramdisk.mkdir_p(origin_a, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(@ramdisk.path_join(origin_a, "state.txt"), "v1"),
  )

  let holder = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "n1-holder",
    session_id="sess-n1",
  )
  let next_holder = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "n1-holder2",
    session_id="sess-n1-2",
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-n1",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-a",
      registered_uid: 1001,
      initial_holder_id: "holder-0",
      initial_holder_spki_sha256: holder.spki_sha256,
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_a),
      ssd_only: false,
      origin_dir: Some(origin_a),
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  // 1. Open canonical broker A at `store.canonical_broker_db_path("tenant-alpha")`.
  let canon_path = match store.canonical_broker_db_path("tenant-alpha") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let broker_a = match
    TenantLeaseBroker::open(
      canon_path,
      test_instance_hex,
      "tenant-alpha",
      "boot-a",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_a.close()
  assert_eq(broker_a.db_path(), canon_path)

  // Issue valid lease in canonical broker A and confirm checkpoint succeeds.
  let lctx_a = ts_issue_writer_lease(
    broker_a,
    holder,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_001_000L,
  )
  assert_true(
    store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_001L, lctx_a)
    is Ok(_),
  )

  // 2. Fence holder via PreCompact AND revoke its leaf cert in canonical broker A.
  assert_true(
    broker_a.apply_lifecycle_event("sess-n1", @contracts.PreCompact) is Ok(_),
  )
  assert_true(
    broker_a.revoke_leaf_cert(holder.cert_der_sha256) is Ok(_),
  )
  match
    store.checkpoint_workspace(
      holder,
      "tenant-alpha",
      "ws-a",
      5_002L,
      { ..lctx_a, observed_turns: 2L, observed_tokens: 200L },
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "CERT_REVOKED")
    }
    Ok(_) => abort("revoked holder must be denied on canonical broker A")
  }

  // 3. Reproduce Fable's `probe RB-06`: holder opens a PRIVATE foreign-path
  //    TenantLeaseBroker B for the same (tenant-alpha, instance_id_hex) and
  //    self-issues a fresh lease in B!
  let foreign_path = @ramdisk.path_join(tmp_base, "private_broker_b.sqlite")
  let broker_b = match
    TenantLeaseBroker::open(
      foreign_path,
      test_instance_hex,
      "tenant-alpha",
      "boot-evil",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_b.close()
  let lctx_b = ts_issue_writer_lease(
    broker_b,
    holder,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_003_000L,
  )

  // Foreign broker B MUST be rejected on checkpoint_workspace (LEASE_BROKER_PATH_MISMATCH, exit 5)!
  match
    store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_003L, lctx_b) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("N-1 probe RB-06: foreign-path broker bypass on checkpoint must be denied")
  }
  // Foreign broker B MUST be rejected on kg_ingest_hydrate (LEASE_BROKER_PATH_MISMATCH, exit 5)!
  match
    store.kg_ingest_hydrate(
      holder,
      "tenant-alpha",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 6, "n1-evil"),
      "sess-n1",
      5_003L,
      lctx_b,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("N-1 probe RB-06: foreign-path broker bypass on ingest must be denied")
  }
  // Active KG generation MUST remain 0 (unchanged)!
  match store.get_active_kg_generation("tenant-alpha", "ws-a") {
    Ok(rec) => assert_eq(rec.generation, 0L)
    Err(e) => abort(e.message)
  }
  // Foreign broker B MUST also be rejected on advance_holder_epoch (LEASE_BROKER_PATH_MISMATCH, exit 5)!
  match
    store.advance_holder_epoch(
      master,
      "tenant-alpha",
      "ws-a",
      0L,
      "holder-1",
      next_holder.spki_sha256,
      5_004L,
      broker_b,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("N-1: foreign-path broker on advance_holder_epoch must be denied")
  }
}

///|
test "N-1 Round-3 blocker #6 regression: post-open mv + symlink retarget of private broker dir is denied by (dev, ino) binding" {
  let (tmp_base, state_dir, scratch_mnt) = ts_mk_test_root("n1_r3_retarget")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)

  let store = match TenantStore::open(state_dir, test_instance_hex) {
    Ok(s) => s
    Err(e) => abort(e.message)
  }
  defer store.close()

  let master = ts_make_caller(
    "",
    "",
    0,
    @contracts.MasterCa,
    ts_all_tenant_caps(),
    "n1r3-master",
  )
  let mount_a = ts_provision_mount(
    store,
    master,
    ts_make_mount_slot_in(scratch_mnt, "tenant-alpha", 1001),
  )
  let origin_a = @ramdisk.path_join(tmp_base, "origin_alpha")
  ignore(@ramdisk.mkdir_p(origin_a, mode=0o700))
  ignore(
    @ramdisk.write_file_atomic(@ramdisk.path_join(origin_a, "state.txt"), "v1"),
  )

  let holder = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "n1r3-holder",
    session_id="sess-n1",
  )
  let next_holder = ts_make_caller(
    "tenant-alpha",
    @contracts.canonical_tenant_namespace("tenant-alpha", Some("ws-a")),
    1001,
    @contracts.SessionLeaf,
    ts_all_tenant_caps(),
    "n1r3-holder2",
    session_id="sess-n1-2",
  )
  assert_true(
    store.bootstrap_tenant_workspace(master, {
      intent_id: "bs-n1r3",
      tenant_id: "tenant-alpha",
      workspace_id: "ws-a",
      registered_uid: 1001,
      initial_holder_id: "holder-0",
      initial_holder_spki_sha256: holder.spki_sha256,
      tenant_limits: ts_test_limits(),
      mount_slot: Some(mount_a),
      ssd_only: false,
      origin_dir: Some(origin_a),
      now_utc_s: 5_000L,
    })
    is Ok(_),
  )

  // Open canonical broker `a` and private broker `b` in `priv_dir`.
  let canon_path = match store.canonical_broker_db_path("tenant-alpha") {
    Ok(p) => p
    Err(e) => abort(e.message)
  }
  let broker_a = match
    TenantLeaseBroker::open(
      canon_path,
      test_instance_hex,
      "tenant-alpha",
      "boot-a",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_a.close()
  let priv_dir = @ramdisk.path_join(tmp_base, "priv")
  let priv_db = @ramdisk.path_join(priv_dir, "lease_broker.sqlite")
  let broker_b = match
    TenantLeaseBroker::open(
      priv_db,
      test_instance_hex,
      "tenant-alpha",
      "boot-evil",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  defer broker_b.close()

  // Both brokers recorded positive `(dev_id, ino)` with distinct inodes!
  assert_true(broker_a.opened_dev_id() > 0L)
  assert_true(broker_a.opened_ino() > 0L)
  assert_true(broker_b.opened_dev_id() > 0L)
  assert_true(broker_b.opened_ino() > 0L)
  assert_true(broker_a.opened_ino() != broker_b.opened_ino())

  let lctx_a = ts_issue_writer_lease(
    broker_a,
    holder,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_001_000L,
  )
  // Fence & revoke holder on canonical broker `a`.
  assert_true(
    broker_a.apply_lifecycle_event("sess-n1", @contracts.PreCompact) is Ok(_),
  )
  assert_true(broker_a.revoke_leaf_cert(holder.cert_der_sha256) is Ok(_))
  match
    store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_002L, lctx_a) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "CERT_REVOKED")
    }
    Ok(_) => abort("revoked holder on canonical broker a must be denied")
  }

  let lctx_b = ts_issue_writer_lease(
    broker_b,
    holder,
    "ws-a",
    1001,
    ts_test_limits(),
    0L,
    5_003_000L,
  )
  match
    store.checkpoint_workspace(holder, "tenant-alpha", "ws-a", 5_003L, lctx_b) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("private broker b must be denied before symlink retarget")
  }

  // Exact Round-3 Blocker #6 retarget attack:
  //   mv priv priv_moved && ln -s <state_dir>/tenants/tenant-alpha priv
  let priv_moved = @ramdisk.path_join(tmp_base, "priv_moved")
  let tenant_alpha_dir = @ramdisk.path_join(
    store.state_dir(),
    "tenants/tenant-alpha",
  )
  assert_true(
    @ramdisk.run_argv_absolute(["/bin/mv", priv_dir, priv_moved]) is Ok(_),
  )
  assert_true(
    @ramdisk.run_argv_absolute(["/bin/ln", "-s", tenant_alpha_dir, priv_dir])
    is Ok(_),
  )
  // Confirm naive path canonicalization WOULD now resolve `broker_b.db_path()` to `canon_path`:
  match @ramdisk.canonicalize_path(broker_b.db_path()) {
    Ok(retargeted) => assert_eq(retargeted, canon_path)
    Err(e) => abort("expected symlink retarget to resolve to canon_path: " + e.message())
  }

  // BOTH checkpoint_workspace AND kg_ingest_hydrate MUST STILL BE DENIED with LEASE_BROKER_PATH_MISMATCH (exit 5)!
  match
    store.checkpoint_workspace(
      holder,
      "tenant-alpha",
      "ws-a",
      5_004L,
      { ..lctx_b, observed_turns: 2L, observed_tokens: 200L },
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("retargeted private broker bypass on checkpoint_workspace must be denied")
  }
  match
    store.kg_ingest_hydrate(
      holder,
      "tenant-alpha",
      "ws-a",
      ts_build_crypto_kg_fixture("ws-a", 6, "evil-retarget"),
      "sess-n1",
      5_005L,
      { ..lctx_b, observed_turns: 3L, observed_tokens: 300L },
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("retargeted private broker bypass on kg_ingest_hydrate must be denied")
  }
  match store.get_active_kg_generation("tenant-alpha", "ws-a") {
    Ok(rec) => assert_eq(rec.generation, 0L)
    Err(e) => abort(e.message)
  }
  match
    store.advance_holder_epoch(
      master,
      "tenant-alpha",
      "ws-a",
      0L,
      "holder-1",
      next_holder.spki_sha256,
      5_005L,
      broker_b,
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 5)
      assert_eq(e.code, "LEASE_BROKER_PATH_MISMATCH")
    }
    Ok(_) => abort("retargeted private broker on advance_holder_epoch must be denied")
  }

  // Opening a broker directly through a symlinked parent directory MUST be rejected at open time!
  match
    TenantLeaseBroker::open(
      priv_db,
      test_instance_hex,
      "tenant-alpha",
      "boot-symlink-open",
    ) {
    Err(e) => {
      assert_eq(e.exit_code(), 3)
      assert_eq(e.code, "SYMLINK_ESCAPE_DENIED")
    }
    Ok(b) => {
      b.close()
      abort("opening TenantLeaseBroker through a symlinked parent dir must be denied")
    }
  }
}

///|
test "n1_sql_open_nofollow_bound_binds_live_sqlite_handle_and_rejects_symlinks" {
  let (tmp_base, _state_dir, scratch_mnt) = ts_mk_test_root("n1_bound_handle")
  defer ts_cleanup_dir(tmp_base)
  defer ts_cleanup_dir(scratch_mnt)
  let real_dir = @ramdisk.path_join(tmp_base, "real")
  ignore(@ramdisk.mkdir_p(real_dir, mode=0o700))
  let db_path = @ramdisk.path_join(real_dir, "lease_broker.sqlite")

  // 1. Live bound open binds exact (st_dev, st_ino) directly onto SqlDb handle.
  let bound_db = match @ramdisk.sql_open_nofollow_bound(db_path) {
    Ok(d) => d
    Err(e) => abort("sql_open_nofollow_bound failed: " + e.message())
  }
  let (bdev, bino) = match bound_db.bound_file_dev_ino() {
    Ok(pair) => pair
    Err(e) => {
      bound_db.close()
      abort("bound_file_dev_ino failed: " + e.message())
    }
  }
  let (sdev, sino) = match stat_regular_dev_ino_nofollow(db_path) {
    Ok(pair) => pair
    Err(e) => {
      bound_db.close()
      abort(e.message)
    }
  }
  assert_eq(bdev, sdev)
  assert_eq(bino, sino)
  bound_db.close()

  // 2. Plain unbound sql_open MUST fail closed on bound_file_dev_ino().
  let plain_db = match @ramdisk.sql_open(db_path, read_only=false) {
    Ok(d) => d
    Err(e) => abort("sql_open failed: " + e.message())
  }
  match plain_db.bound_file_dev_ino() {
    Err(_) => ()
    Ok(_) => {
      plain_db.close()
      abort("unbound sql_open handle must not report bound_file_dev_ino")
    }
  }
  plain_db.close()

  // 3. Leaf symlink MUST be rejected by sql_open_nofollow_bound.
  let leaf_sym = @ramdisk.path_join(real_dir, "sym_broker.sqlite")
  assert_true(
    @ramdisk.run_argv_absolute(["/bin/ln", "-s", db_path, leaf_sym]) is Ok(_),
  )
  match @ramdisk.sql_open_nofollow_bound(leaf_sym) {
    Err(_) => ()
    Ok(d) => {
      d.close()
      abort("sql_open_nofollow_bound must reject leaf symlink")
    }
  }

  // 4. Parent-directory symlink MUST be rejected by sql_open_nofollow_bound.
  let parent_sym = @ramdisk.path_join(tmp_base, "sym_parent")
  assert_true(
    @ramdisk.run_argv_absolute(["/bin/ln", "-s", real_dir, parent_sym]) is Ok(_),
  )
  let via_parent_sym = @ramdisk.path_join(parent_sym, "lease_broker.sqlite")
  match @ramdisk.sql_open_nofollow_bound(via_parent_sym) {
    Err(_) => ()
    Ok(d) => {
      d.close()
      abort("sql_open_nofollow_bound must reject symlinked parent directory")
    }
  }

  // 5. TenantLeaseBroker::open uses bound handle directly and matches inode.
  let broker = match
    TenantLeaseBroker::open(
      db_path,
      test_instance_hex,
      "tenant-alpha",
      "boot-bound-check",
    ) {
    Ok(b) => b
    Err(e) => abort(e.message)
  }
  assert_eq(broker.opened_dev_id(), sdev)
  assert_eq(broker.opened_ino(), sino)
  broker.close()
}
