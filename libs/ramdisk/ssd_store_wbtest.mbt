///|
/// Exhaustive Whitebox Tests for Durable SSD Authority, Bounded Memory Budgets,
/// Atomic Projection Visibility, Online Backups, Recovery & 80% Cutover Fallback
/// (`SRC-011`–`SRC-015`, `SRC-018`).

///|
fn ssd_test_dir(tag : String) -> String {
  let dir = "/tmp/selune-ssd-wbtest-" +
    tag +
    "-" +
    getpid().to_string() +
    "-" +
    clock_monotonic_ns().to_string()
  let _ = mkdir_p(dir, mode=0o700).unwrap()
  dir
}

///|
fn ssd_test_cleanup_dir(dir : String) -> Unit {
  match list_dir(dir) {
    Ok(entries) =>
      for name in entries {
        let child = path_join(dir, name)
        if is_dir(child) {
          ssd_test_cleanup_dir(child)
        } else {
          ignore(remove_file(child))
        }
      }
    Err(_) => ()
  }
  ignore(remove_file(dir))
}

///|
fn ssd_test_write_raw_bytes(path : String, data : Bytes) -> Unit {
  let pb = str_to_utf8(path)
  let rc = ffi_ds_write_file_sync(pb, pb.length(), data, data.length(), 0o600)
  if rc != 0 {
    abort("failed to write test fixture bytes to " + path)
  }
}

///|
fn ssd_test_read_raw_bytes(path : String) -> Bytes {
  let sz = file_size(path).to_int()
  let buf : FixedArray[Byte] = FixedArray::make(sz, b'\x00')
  let pb = str_to_utf8(path)
  let n = ffi_ds_read_file(pb, pb.length(), buf, sz)
  Bytes::makei(n, fn(i) { buf[i] })
}

///|
const SSD_TEST_OWNER_KEY : String = "ssd-wbtest-owner-hmac-verifier-key-0123456789"

///|
fn ssd_test_sign_owner(
  workspace : String,
  op_id : String,
  rec : AuthorityRecordInput,
) -> AuthorityMutationCaller {
  sign_owner_caller(
    SSD_TEST_OWNER_KEY,
    {
      owner_id: "owner-charles",
      authenticated: true,
      auth_method: "fido2_owner_session",
    },
    workspace,
    op_id,
    rec,
  ).unwrap()
}

///|
fn ssd_test_mk_record(
  record_id : String,
  tier : ContextTier,
  revision : Int64,
  trust_class : TrustClass,
  title : String,
  body : String,
  superseded_by? : String? = None,
) -> AuthorityRecordInput {
  { record_id, tier, revision, superseded_by, trust_class, title, body }
}

///|
fn ssd_test_tmpfs_stat(
  total_bytes : Int64,
  used_bytes : Int64,
  total_inodes : Int64,
  used_inodes : Int64,
  dev_id : Int64,
) -> MountStat {
  {
    total_bytes,
    free_bytes: total_bytes - used_bytes,
    used_bytes,
    total_inodes,
    free_inodes: total_inodes - used_inodes,
    used_inodes,
    fs_magic: TMPFS_MAGIC,
    dev_id,
    is_tmpfs: true,
  }
}

// ============================================================================
// SRC-011: Workspace Isolation & Trusted Scope Enforcement
// ============================================================================

///|
test "ssd_src011_workspace_isolation_and_unregistered_rejection" {
  let dir = ssd_test_dir("src011")
  defer ssd_test_cleanup_dir(dir)

  let alpha_path = path_join(dir, "alpha/authority.db")
  let beta_path = path_join(dir, "beta/authority.db")
  let rogue_path = path_join(dir, "rogue/authority.db")

  let reg = WorkspaceRegistry::new()
  let _ = reg
    .register({
      workspace_id: "ws-alpha",
      trusted_scope: "scope-alpha-secret",
      ssd_db_path: alpha_path,
      ram_mirror_dir: path_join(dir, "ram/alpha"),
      backup_dir: path_join(dir, "backup/alpha"),
      registered_ms: 1000L,
      active: true,
    })
    .unwrap()
  let _ = reg
    .register({
      workspace_id: "ws-beta",
      trusted_scope: "scope-beta-secret",
      ssd_db_path: beta_path,
      ram_mirror_dir: path_join(dir, "ram/beta"),
      backup_dir: path_join(dir, "backup/beta"),
      registered_ms: 1001L,
      active: true,
    })
    .unwrap()
  assert_eq(reg.count(), 2)

  // Duplicate workspace registration rejected.
  match
    reg.register({
      workspace_id: "ws-alpha",
      trusted_scope: "other",
      ssd_db_path: rogue_path,
      ram_mirror_dir: "",
      backup_dir: "",
      registered_ms: 1002L,
      active: true,
    }) {
    Err(WorkspaceScopeError(_)) => ()
    Err(e) => fail("unexpected error " + e.code() + ": " + e.message())
    Ok(_) => fail("expected error, got Ok")
  }

  // Sharing an SSD DB path across two distinct workspaces rejected.
  match
    reg.register({
      workspace_id: "ws-gamma",
      trusted_scope: "scope-gamma",
      ssd_db_path: alpha_path,
      ram_mirror_dir: "",
      backup_dir: "",
      registered_ms: 1003L,
      active: true,
    }) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError on shared ssd_db_path")
  }

  // Unregistered workspace rejected BEFORE opening DB or write tx.
  match reg.open_authority_db("ws-unregistered", "any-scope") {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError for unregistered ws")
  }
  assert_false(path_exists(rogue_path))

  // Mismatched trusted scope rejected BEFORE opening DB.
  match reg.open_authority_db("ws-alpha", "wrong-scope") {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError for wrong scope")
  }
  assert_false(path_exists(alpha_path))

  // Open isolated private SSD DBs for both workspaces.
  let db_alpha = reg
    .open_authority_db(
      "ws-alpha",
      "scope-alpha-secret",
      owner_verifier_key=SSD_TEST_OWNER_KEY,
    )
    .unwrap()
  defer db_alpha.close()
  let db_beta = reg
    .open_authority_db(
      "ws-beta",
      "scope-beta-secret",
      owner_verifier_key=SSD_TEST_OWNER_KEY,
    )
    .unwrap()
  defer db_beta.close()

  // Identical record_id ("doc-1") in both workspaces stays completely isolated.
  let rec_alpha = ssd_test_mk_record(
    "doc-1",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Alpha Plan",
    "Alpha authoritative ruling",
  )
  let rec_beta = ssd_test_mk_record(
    "doc-1",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Beta Plan",
    "Beta authoritative ruling",
  )
  let r_a1 = reg
    .authorized_commit(
      db_alpha,
      "ws-alpha",
      "scope-alpha-secret",
      "op-shared-id",
      0L,
      rec_alpha,
      caller=ssd_test_sign_owner("ws-alpha", "op-shared-id", rec_alpha),
    )
    .unwrap()
  assert_eq(r_a1.workspace_id, "ws-alpha")
  assert_eq(r_a1.result_generation, 1L)

  let r_b1 = reg
    .authorized_commit(
      db_beta,
      "ws-beta",
      "scope-beta-secret",
      "op-shared-id",
      0L,
      rec_beta,
      caller=ssd_test_sign_owner("ws-beta", "op-shared-id", rec_beta),
    )
    .unwrap()
  assert_eq(r_b1.workspace_id, "ws-beta")
  assert_eq(r_b1.result_generation, 1L)

  // Advance only alpha to gen 2; beta must stay at gen 1.
  let r_a2 = reg
    .authorized_commit(
      db_alpha,
      "ws-alpha",
      "scope-alpha-secret",
      "op-alpha-2",
      1L,
      ssd_test_mk_record(
        "doc-2",
        Tier1Workflow,
        1L,
        VerifiedReceipt,
        "Alpha Blocker",
        "Only in alpha",
      ),
    )
    .unwrap()
  assert_eq(r_a2.result_generation, 2L)
  assert_eq(db_alpha.current_generation("ws-alpha").unwrap(), 2L)
  assert_eq(db_beta.current_generation("ws-beta").unwrap(), 1L)

  let alpha_rows = db_alpha.list_records("ws-alpha").unwrap()
  let beta_rows = db_beta.list_records("ws-beta").unwrap()
  assert_eq(alpha_rows.length(), 2)
  assert_eq(beta_rows.length(), 1)
  assert_eq(alpha_rows[0].body, "Alpha authoritative ruling")
  assert_eq(beta_rows[0].body, "Beta authoritative ruling")

  // Cross-workspace commit rejected BEFORE opening write tx.
  match
    reg.authorized_commit(
      db_alpha,
      "ws-beta",
      "scope-beta-secret",
      "op-cross",
      1L,
      rec_beta,
    ) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError on cross-workspace db commit")
  }
  match db_alpha.commit_authority_mutation("ws-beta", "op-direct-cross", 2L, rec_beta) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError on direct mismatched commit")
  }
  assert_eq(db_alpha.current_generation("ws-alpha").unwrap(), 2L)

  // Opening alpha's physical DB file as ws-beta rejected at DB-level check.
  match AuthorityDb::open("ws-beta", "scope-beta-secret", alpha_path) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError opening another workspace db")
  }

  // Deactivated workspace rejected before any write tx.
  let _ = reg.deactivate("ws-beta").unwrap()
  match
    reg.authorized_commit(
      db_beta,
      "ws-beta",
      "scope-beta-secret",
      "op-after-deactivate",
      1L,
      ssd_test_mk_record("doc-3", Tier1Workflow, 1L, VerifiedReceipt, "T", "B"),
    ) {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError after deactivate")
  }
  assert_eq(db_beta.current_generation("ws-beta").unwrap(), 1L)
}

// ============================================================================
// SRC-012: Bounded Context Memory & Pressure Contraction
// ============================================================================

///|
test "ssd_src012_budget_derivation_and_combined_accounting" {
  // Exact SRC-012 default ceiling check: 128 GiB MemTotal, 16 GiB mount -> 512 MiB / 64 MiB.
  let caps_128_16 = derive_context_memory_caps(128L * GIB, 16L * GIB)
  assert_eq(caps_128_16.aggregate_cap, 512L * MIB)
  assert_eq(caps_128_16.per_workspace_cap, 64L * MIB)

  // Smaller host memory constrains aggregate cap: 32 GiB / 128 = 256 MiB.
  let caps_32_16 = derive_context_memory_caps(32L * GIB, 16L * GIB)
  assert_eq(caps_32_16.aggregate_cap, 256L * MIB)
  assert_eq(caps_32_16.per_workspace_cap, 64L * MIB)

  // Smaller mount clamps BOTH aggregate_cap and per_workspace_cap: 1 GiB / 32 = 32 MiB.
  let caps_128_1 = derive_context_memory_caps(128L * GIB, 1L * GIB)
  assert_eq(caps_128_1.aggregate_cap, 32L * MIB)
  assert_eq(caps_128_1.per_workspace_cap, 32L * MIB)

  // Non-positive host/mount sizes clamp cleanly to 0.
  let caps_zero = derive_context_memory_caps(0L, 16L * GIB)
  assert_eq(caps_zero.aggregate_cap, 0L)
  assert_eq(caps_zero.per_workspace_cap, 0L)

  // Combined accounting across DB, WAL, SHM, candidate mirror, readers, and transient buffers.
  let mgr = ContextMemoryBudgetManager::new(128L * GIB, 16L * GIB)
  assert_eq(mgr.aggregate_cap(), 512L * MIB)
  assert_eq(mgr.per_workspace_cap(), 64L * MIB)

  let avail = 16L * GIB
  let gpu_res = 2L * GIB

  let _ = mgr
    .reserve("w0-db", "ws-0", DbFile, 20L * MIB, avail, gpu_res, tier=Tier1Workflow)
    .unwrap()
  let _ = mgr
    .reserve("w0-wal", "ws-0", WalFile, 12L * MIB, avail, gpu_res, tier=Tier1Workflow)
    .unwrap()
  let _ = mgr
    .reserve("w0-shm", "ws-0", ShmFile, 2L * MIB, avail, gpu_res, tier=Tier1Workflow)
    .unwrap()
  let _ = mgr
    .reserve(
      "w0-cand",
      "ws-0",
      CandidateMirrorBuild,
      16L * MIB,
      avail,
      gpu_res,
      tier=Tier2Compaction,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "w0-reader",
      "ws-0",
      ActiveReader,
      8L * MIB,
      avail,
      gpu_res,
      tier=Tier1Workflow,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "w0-buf",
      "ws-0",
      TransientBuffer,
      6L * MIB,
      avail,
      gpu_res,
      tier=Tier3Evidence,
    )
    .unwrap()

  assert_eq(mgr.workspace_reserved_bytes("ws-0"), 64L * MIB)
  assert_eq(mgr.total_reserved(), 64L * MIB)
  assert_eq(mgr.reserved_bytes_by_kind(WalFile, workspace_id="ws-0"), 12L * MIB)

  // +1 byte for ws-0 must fail per-workspace cap before growth.
  match mgr.reserve("w0-over", "ws-0", TransientBuffer, 1L, avail, gpu_res) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("expected per-workspace CapacityExceeded")
  }
  assert_eq(mgr.workspace_reserved_bytes("ws-0"), 64L * MIB)
  assert_eq(mgr.total_reserved(), 64L * MIB)

  // Fill remaining 7 workspaces (total = 8 * 64 MiB = 512 MiB).
  for i = 1; i < 8; i = i + 1 {
    let ws = "ws-\{i}"
    let _ = mgr
      .reserve("fill-\{i}", ws, DbFile, 64L * MIB, avail, gpu_res, tier=Tier1Workflow)
      .unwrap()
  }
  assert_eq(mgr.total_reserved(), 512L * MIB)

  // 9th workspace cannot grow beyond 512 MiB aggregate cap.
  match mgr.reserve("w8-over", "ws-8", DbFile, 1L * MIB, avail, gpu_res) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("expected aggregate CapacityExceeded")
  }

  // Release 64 MiB, then test narrowing GPU headroom rejects growth even under quota.
  let freed = mgr.release("fill-7").unwrap()
  assert_eq(freed, 64L * MIB)
  assert_eq(mgr.total_reserved(), 448L * MIB)

  // Only 10 MiB left above GPU reserve -> requesting 16 MiB fails before growth.
  match
    mgr.reserve(
      "gpu-squeeze",
      "ws-8",
      CandidateMirrorBuild,
      16L * MIB,
      100L * MIB,
      90L * MIB,
    ) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("expected GPU headroom CapacityExceeded")
  }
  assert_eq(mgr.total_reserved(), 448L * MIB)
}

///|
test "ssd_src012_pressure_contraction_drops_tier3_first_preserves_ssd_authority" {
  let dir = ssd_test_dir("src012-contract")
  defer ssd_test_cleanup_dir(dir)

  let db = AuthorityDb::open(
    "ws-pin",
    "scope-pin",
    path_join(dir, "authority.db"),
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  // Persist authoritative Tier 0 record on SSD.
  let pin_rec = ssd_test_mk_record(
    "ruling-01",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Owner Ruling",
    "Never drop Tier 0 authority",
  )
  let _ = db
    .commit_authority_mutation(
      "ws-pin",
      "op-pin-1",
      0L,
      pin_rec,
      caller=ssd_test_sign_owner("ws-pin", "op-pin-1", pin_rec),
    )
    .unwrap()

  let mgr = ContextMemoryBudgetManager::new(128L * GIB, 16L * GIB)
  let avail = 16L * GIB
  let gpu_res = 1L * GIB

  // Reserve pinned Tier 0 metadata (4 MiB), active reader (8 MiB), candidate (12 MiB),
  // derived Tier 2 cache (10 MiB), and two derived Tier 3 caches (16 MiB + 12 MiB) = 62 MiB.
  let _ = mgr
    .reserve(
      "res-t0-pinned",
      "ws-pin",
      DbFile,
      4L * MIB,
      avail,
      gpu_res,
      tier=Tier0Authority,
      pinned_ssd_backed=true,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "res-reader",
      "ws-pin",
      ActiveReader,
      8L * MIB,
      avail,
      gpu_res,
      tier=Tier1Workflow,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "res-cand",
      "ws-pin",
      CandidateMirrorBuild,
      12L * MIB,
      avail,
      gpu_res,
      tier=Tier2Compaction,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "res-t2-cache",
      "ws-pin",
      DerivedTier2Cache,
      10L * MIB,
      avail,
      gpu_res,
      tier=Tier2Compaction,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "res-t3-a",
      "ws-pin",
      DerivedTier3Cache,
      16L * MIB,
      avail,
      gpu_res,
      tier=Tier3Evidence,
    )
    .unwrap()
  let _ = mgr
    .reserve(
      "res-t3-b",
      "ws-pin",
      DerivedTier3Cache,
      12L * MIB,
      avail,
      gpu_res,
      tier=Tier3Evidence,
    )
    .unwrap()
  assert_eq(mgr.total_reserved(), 62L * MIB)

  // Step 1: Lower volatile cap to 36 MiB -> MUST drop DerivedTier3Cache FIRST (28 MiB -> 34 MiB).
  let rep1 = mgr.contract_pressure(36L * MIB).unwrap()
  assert_true(rep1.ssd_authority_intact)
  assert_eq(rep1.new_aggregate_cap, 36L * MIB)
  assert_eq(rep1.new_per_workspace_cap, 36L * MIB)
  assert_eq(rep1.dropped_reservation_ids, ["res-t3-a", "res-t3-b"])
  assert_eq(rep1.dropped_tier3_bytes, 28L * MIB)
  assert_eq(rep1.bytes_freed, 28L * MIB)
  assert_eq(rep1.remaining_reserved, 34L * MIB)
  assert_true(mgr.get_reservation("res-t0-pinned") is Some(_))
  assert_true(mgr.get_reservation("res-t2-cache") is Some(_))
  assert_true(mgr.get_reservation("res-cand") is Some(_))

  // Step 2: Extreme pressure down to 4 MiB -> drops Tier 2, candidate, reader,
  // but NEVER evicts pinned Tier 0!
  let rep2 = mgr.contract_pressure(4L * MIB).unwrap()
  assert_true(rep2.ssd_authority_intact)
  assert_eq(
    rep2.dropped_reservation_ids,
    ["res-t2-cache", "res-cand", "res-reader"],
  )
  assert_eq(rep2.remaining_reserved, 4L * MIB)
  assert_true(mgr.get_reservation("res-t0-pinned") is Some(_))

  // Authoritative Tier 0 record remains intact and readable on SSD.
  let snap = db.read_snapshot("ws-pin").unwrap()
  assert_eq(snap.generation, 1L)
  assert_eq(snap.records.length(), 1)
  assert_eq(snap.records[0].record_id, "ruling-01")
  assert_eq(snap.records[0].body, "Never drop Tier 0 authority")
}

// ============================================================================
// SRC-013: Durable Generation Commit, Competing Writers, Idempotency & Conflict
// ============================================================================

///|
test "ssd_src013_pragmas_competing_writers_idempotent_retry_and_receipt_conflict" {
  let dir = ssd_test_dir("src013")
  defer ssd_test_cleanup_dir(dir)

  let db_path = path_join(dir, "authority.db")
  let writer_a = AuthorityDb::open(
    "ws-main",
    "scope-main",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer writer_a.close()
  let writer_b = AuthorityDb::open(
    "ws-main",
    "scope-main",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer writer_b.close()

  // Verify SQLite runtime & durability pragmas.
  assert_true(sql_libversion_num() >= MIN_SQLITE_VERSION_NUM)
  assert_true(sql_has_fts5())
  assert_true(writer_a.foreign_keys_enabled().unwrap())
  assert_eq(ssd_ascii_lower(writer_a.journal_mode().unwrap()), "wal")
  assert_eq(writer_a.synchronous_mode().unwrap(), 2L) // FULL

  let base_gen = writer_a.current_generation("ws-main").unwrap()
  assert_eq(base_gen, 0L)
  assert_eq(writer_b.current_generation("ws-main").unwrap(), 0L)

  let rec_a = ssd_test_mk_record(
    "pin-1",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Masterplan",
    "Initial plan body",
  )
  let rec_b = ssd_test_mk_record(
    "pin-2",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Competing Pin",
    "Competing body",
  )

  // Writer A commits at expected_generation = 0 -> gen becomes 1.
  let rcpt_a = writer_a
    .commit_authority_mutation(
      "ws-main",
      "op-a-1",
      base_gen,
      rec_a,
      caller=ssd_test_sign_owner("ws-main", "op-a-1", rec_a),
    )
    .unwrap()
  assert_eq(rcpt_a.result_generation, 1L)
  assert_eq(rcpt_a.authority_view_rev, 1L)
  assert_false(rcpt_a.replayed)

  // Writer B arrives with stale expected_generation = 0 -> StaleGeneration!
  match
    writer_b.commit_authority_mutation(
      "ws-main",
      "op-b-1",
      base_gen,
      rec_b,
      caller=ssd_test_sign_owner("ws-main", "op-b-1", rec_b),
    ) {
    Err(StaleGeneration(_)) => ()
    _ => fail("expected StaleGeneration for competing writer")
  }
  assert_eq(writer_a.current_generation("ws-main").unwrap(), 1L)
  assert_eq(writer_a.list_records("ws-main").unwrap().length(), 1)
  assert_true(writer_a.get_receipt("ws-main", "op-b-1").unwrap() is None)

  // Uncertain reply: Writer A retries exact same (op_id, payload, expected_generation=0)
  // -> idempotently returns original verified CommitReceipt without incrementing gen!
  let replay_a = writer_a
    .commit_authority_mutation(
      "ws-main",
      "op-a-1",
      base_gen,
      rec_a,
      caller=ssd_test_sign_owner("ws-main", "op-a-1", rec_a),
    )
    .unwrap()
  assert_true(replay_a.replayed)
  assert_eq(replay_a.result_generation, rcpt_a.result_generation)
  assert_eq(replay_a.payload_digest, rcpt_a.payload_digest)
  assert_eq(replay_a.committed_ms, rcpt_a.committed_ms)
  assert_eq(writer_a.current_generation("ws-main").unwrap(), 1L)
  assert_eq(writer_a.list_records("ws-main").unwrap().length(), 1)

  // Receipt identity conflict: same op_id ("op-a-1") with DIFFERENT payload
  // -> ReceiptConflict, preserving committed generation and record!
  let mutated_payload = ssd_test_mk_record(
    "pin-1",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Masterplan",
    "TAMPERED plan body",
  )
  match
    writer_a.commit_authority_mutation(
      "ws-main",
      "op-a-1",
      base_gen,
      mutated_payload,
      caller=ssd_test_sign_owner("ws-main", "op-a-1", mutated_payload),
    ) {
    Err(ReceiptConflict(_)) => ()
    _ => fail("expected ReceiptConflict on payload mismatch")
  }
  assert_eq(writer_a.current_generation("ws-main").unwrap(), 1L)
  let rows_after_conflict = writer_a.list_records("ws-main").unwrap()
  assert_eq(rows_after_conflict.length(), 1)
  assert_eq(rows_after_conflict[0].body, "Initial plan body")

  // Writer B refreshes generation (1L) and commits Tier 3 evidence:
  // physical generation advances 1 -> 2, while authority_view_rev remains 1!
  let rec_t3 = ssd_test_mk_record(
    "chunk-99",
    Tier3Evidence,
    1L,
    UntrustedEvidence,
    "Symbol Chunk",
    "fn helper() -> Unit",
  )
  let rcpt_b = writer_b
    .commit_authority_mutation("ws-main", "op-b-2", 1L, rec_t3)
    .unwrap()
  assert_eq(rcpt_b.result_generation, 2L)
  assert_eq(rcpt_b.authority_view_rev, 1L)
  assert_false(rcpt_b.replayed)

  // Duplicate primary key (record_id, revision) under new op_id rolls back atomically.
  match
    writer_a.commit_authority_mutation(
      "ws-main",
      "op-dup-rec",
      2L,
      rec_a,
      caller=ssd_test_sign_owner("ws-main", "op-dup-rec", rec_a),
    ) {
    Err(AuthorityConflict(_)) => ()
    _ => fail("expected AuthorityConflict on duplicate (record_id, rev)")
  }
  assert_eq(writer_a.current_generation("ws-main").unwrap(), 2L)
  assert_true(writer_a.get_receipt("ws-main", "op-dup-rec").unwrap() is None)
}

// ============================================================================
// SRC-014: Atomic Context Visibility & Stale Mirror Rejection
// ============================================================================

///|
test "ssd_src014_atomic_visibility_and_late_stale_mirror_rejection" {
  let dir = ssd_test_dir("src014")
  defer ssd_test_cleanup_dir(dir)

  let db = AuthorityDb::open(
    "ws-vis",
    "scope-vis",
    path_join(dir, "auth.db"),
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  let coord = ProjectionCoordinator::new("ws-vis")
  let healthy_mount = Some(
    ssd_test_tmpfs_stat(16L * GIB, 2L * GIB, 1_000_000L, 10_000L, 77L),
  )

  // Commit gen 1 on SSD.
  let vis_r1 = ssd_test_mk_record("r1", Tier0Authority, 1L, OwnerAuthenticated, "R1", "v1")
  let _ = db
    .commit_authority_mutation(
      "ws-vis",
      "op-1",
      0L,
      vis_r1,
      caller=ssd_test_sign_owner("ws-vis", "op-1", vis_r1),
    )
    .unwrap()

  // Begin async RAM mirror build at gen 1 (candidate_1).
  let cand_1 = coord
    .begin_candidate_build(db, "/mnt/ai-scratch/ws-vis/gen1.db")
    .unwrap()
  assert_eq(cand_1.generation, 1L)
  assert_eq(cand_1.records.length(), 1)

  // While candidate_1 is still building, authority advances to gen 2!
  let vis_r2 = ssd_test_mk_record("r2", Tier0Authority, 1L, OwnerAuthenticated, "R2", "v2")
  let _ = db
    .commit_authority_mutation(
      "ws-vis",
      "op-2",
      1L,
      vis_r2,
      caller=ssd_test_sign_owner("ws-vis", "op-2", vis_r2),
    )
    .unwrap()

  // Recall before any gen-2 mirror is published -> exact atomic SSD snapshot at gen 2.
  let recall_pre = coord.serve_recall(db, "ws-vis", healthy_mount, 77L).unwrap()
  assert_eq(recall_pre.origin, SsdAuthoritativeFallback)
  assert_false(recall_pre.used_ram_mirror)
  assert_eq(recall_pre.fallback_reason, Some(RamProjectionAbsent))
  assert_eq(recall_pre.snapshot.generation, 2L)
  assert_eq(recall_pre.snapshot.records.length(), 2)

  // Build & publish candidate_2 at gen 2.
  let cand_2 = coord
    .begin_candidate_build(db, "/mnt/ai-scratch/ws-vis/gen2.db")
    .unwrap()
  assert_eq(cand_2.generation, 2L)
  assert_true(cand_2.projection_seq > cand_1.projection_seq)
  let pub_2 = coord.publish_candidate(db, cand_2).unwrap()
  assert_eq(pub_2.generation, 2L)
  assert_eq(coord.published_generation(), Some(2L))

  // Older candidate_1 finishes LAST and attempts publication -> MUST BE REJECTED!
  match coord.publish_candidate(db, cand_1) {
    Err(StaleGeneration(_)) => ()
    _ => fail("expected StaleGeneration rejecting late candidate_1")
  }
  assert_eq(coord.published_generation(), Some(2L))

  // Matching gen-2 recall on healthy tmpfs serves from RAM mirror!
  let recall_ram = coord.serve_recall(db, "ws-vis", healthy_mount, 77L).unwrap()
  assert_eq(recall_ram.origin, RamTmpfsProjection)
  assert_true(recall_ram.used_ram_mirror)
  assert_eq(recall_ram.fallback_reason, None)
  assert_eq(recall_ram.snapshot.generation, 2L)
  assert_eq(recall_ram.snapshot.records.length(), 2)

  // Pin an active reader at gen 2, then advance SSD to gen 3 (leaving RAM mirror stale at gen 2).
  coord.pin_reader("reader-1", 2L)
  let _ = db
    .commit_authority_mutation(
      "ws-vis",
      "op-3",
      2L,
      ssd_test_mk_record("r3", Tier1Workflow, 1L, VerifiedReceipt, "R3", "v3"),
    )
    .unwrap()

  // Recall detects RAM gen (2) != SSD gen (3) -> serves exact gen 3 SSD snapshot (never mixes!).
  let recall_stale = coord.serve_recall(db, "ws-vis", healthy_mount, 77L).unwrap()
  assert_eq(recall_stale.origin, SsdAuthoritativeFallback)
  assert_false(recall_stale.used_ram_mirror)
  assert_false(recall_stale.suspend_volatile_growth)
  assert_eq(recall_stale.fallback_reason, Some(RamGenerationMismatch))
  assert_eq(recall_stale.snapshot.generation, 3L)
  assert_eq(recall_stale.snapshot.records.length(), 3)

  // Active reader pinned at gen 2 is flagged stale against current SSD gen 3.
  assert_eq(coord.stale_reader_ids(), ["reader-1"])
  coord.unpin_reader("reader-1")
  assert_eq(coord.active_reader_count(), 0)
}

// ============================================================================
// SRC-015: Portable Online SSD Backups, Interrupted Replacement & Corruption
// ============================================================================

///|
test "ssd_src015_portable_online_backup_interrupted_replacement_and_corruption" {
  let dir = ssd_test_dir("src015")
  defer ssd_test_cleanup_dir(dir)

  let ssd_path = path_join(dir, "live/authority.db")
  let backup_path = path_join(dir, "backups/authority-backup.db")

  let db = AuthorityDb::open(
    "ws-bk",
    "scope-bk",
    ssd_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  let bk_p1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "P1", "Body 1")
  let _ = db
    .commit_authority_mutation(
      "ws-bk",
      "op-1",
      0L,
      bk_p1,
      caller=ssd_test_sign_owner("ws-bk", "op-1", bk_p1),
    )
    .unwrap()
  let _ = db
    .commit_authority_mutation(
      "ws-bk",
      "op-2",
      1L,
      ssd_test_mk_record("p2", Tier2Compaction, 1L, SystemCheckpoint, "CP1", "Cursor 1"),
    )
    .unwrap()

  // Live WAL DB -> publish portable standalone backup without closing DB.
  let bm1 = publish_portable_ssd_backup(db, backup_path).unwrap()
  assert_eq(bm1.workspace_id, "ws-bk")
  assert_eq(bm1.generation, 2L)
  assert_eq(bm1.authority_view_rev, 2L)
  assert_eq(bm1.record_count, 2)
  assert_eq(bm1.receipt_count, 2)
  assert_true(bm1.integrity_ok)
  assert_true(bm1.file_bytes > 0L)
  assert_false(path_exists(backup_path + "-wal"))
  assert_false(path_exists(backup_path + "-shm"))

  // Copy/open backup independently read-only to prove portability!
  let verified_bk1 = verify_backup_integrity(backup_path, expected_workspace_id="ws-bk").unwrap()
  assert_eq(verified_bk1.generation, 2L)
  assert_eq(verified_bk1.record_count, 2)

  // Advance live DB to gen 3.
  let _ = db
    .commit_authority_mutation(
      "ws-bk",
      "op-3",
      2L,
      ssd_test_mk_record("p3", Tier1Workflow, 1L, VerifiedReceipt, "P3", "Body 3"),
    )
    .unwrap()

  // Simulate an interrupted replacement (corrupt/truncated staged temp file):
  // MUST fail with CorruptStorage, remove corrupt staged file, and keep prior gen-2 backup intact!
  let broken_tmp = backup_path + ".tmp.interrupted"
  ssd_test_write_raw_bytes(broken_tmp, str_to_utf8("PARTIAL_TRUNCATED_BACKUP"))
  match publish_portable_ssd_backup_from_staged(broken_tmp, backup_path, "ws-bk") {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage on interrupted backup replacement")
  }
  assert_false(path_exists(broken_tmp))
  let preserved_bk1 = verify_backup_integrity(backup_path, expected_workspace_id="ws-bk").unwrap()
  assert_eq(preserved_bk1.generation, 2L)
  assert_eq(preserved_bk1.record_count, 2)

  // Valid replacement atomically updates backup to gen 3.
  let bm2 = publish_portable_ssd_backup(db, backup_path).unwrap()
  assert_eq(bm2.generation, 3L)
  assert_eq(bm2.record_count, 3)

  // Close live DB and verify clean crash recovery from SSD + verified backup.
  db.close()
  let rec_ok = verify_and_recover_authority(ssd_path, backup_path=Some(backup_path)).unwrap()
  assert_eq(rec_ok.status, VerifiedPrimary)
  assert_eq(rec_ok.workspace_id, "ws-bk")
  assert_eq(rec_ok.generation, 3L)
  assert_eq(rec_ok.record_count, 3)
  assert_eq(rec_ok.receipt_count, 3)
  assert_true(rec_ok.backup_verified)
  assert_eq(rec_ok.backup_generation, Some(3L))
  assert_false(rec_ok.protected_ops_fenced)
  assert_true(rec_ok.needs_ram_rebuild)

  // Corruption Mode A: Corrupted SQLite header -> Err(CorruptStorage),
  // corrupt file preserved untouched AND backup preserved & readable!
  let hdr_corrupt_path = path_join(dir, "corrupt_hdr.db")
  let garbage = str_to_utf8("CORRUPTED_PRIMARY_AUTHORITY_BYTES_DO_NOT_DELETE")
  ssd_test_write_raw_bytes(hdr_corrupt_path, garbage)
  match verify_and_recover_authority(hdr_corrupt_path, backup_path=Some(backup_path)) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage on corrupted header")
  }
  // Corrupt source file preserved byte-for-byte; backup still intact!
  assert_eq(ssd_test_read_raw_bytes(hdr_corrupt_path), garbage)
  assert_eq(
    verify_backup_integrity(backup_path, expected_workspace_id="ws-bk").unwrap().generation,
    3L,
  )

  // Corruption Mode B: Valid SQLite header but corrupted interior B-tree page.
  let page_corrupt_path = path_join(dir, "corrupt_page.db")
  let raw_good = ssd_test_read_raw_bytes(backup_path)
  assert_true(raw_good.length() >= 8192)
  let raw_mut : FixedArray[Byte] = FixedArray::makei(raw_good.length(), fn(i) {
    raw_good[i]
  })
  // Flip bytes inside page 2 (offset 4096..4608) while preserving page 1 SQLite header.
  for i = 4096; i < 4608; i = i + 1 {
    raw_mut[i] = (raw_mut[i].to_int() ^ 0xFF).to_byte()
  }
  let page_corrupt_bytes = Bytes::makei(raw_mut.length(), fn(i) { raw_mut[i] })
  ssd_test_write_raw_bytes(page_corrupt_path, page_corrupt_bytes)
  match verify_and_recover_authority(page_corrupt_path, backup_path=Some(backup_path)) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage on corrupted B-tree page")
  }
  assert_true(is_file(page_corrupt_path))
  assert_eq(
    verify_backup_integrity(backup_path, expected_workspace_id="ws-bk").unwrap().generation,
    3L,
  )

  // Corruption Mode C: Logical tampering of stored record body without matching content_digest,
  // plus fencing of an open AuthorityDb handle blocking protected operations!
  let tampered_path = path_join(dir, "tampered.db")
  ssd_test_write_raw_bytes(tampered_path, raw_good)
  let db_tampered = AuthorityDb::open("ws-bk", "scope-bk", tampered_path).unwrap()
  defer db_tampered.close()
  let _ = db_tampered.db
    .exec("UPDATE authority_records SET body = 'SILENT_BITFLIP' WHERE record_id = 'p1';")
    .unwrap()
  match verify_authority_db_or_fence(db_tampered, backup_path=Some(backup_path)) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage on tampered digest")
  }
  assert_true(db_tampered.is_fenced())

  // Protected operations on fenced AuthorityDb are blocked with CorruptStorage.
  match
    db_tampered.commit_authority_mutation(
      "ws-bk",
      "op-blocked",
      3L,
      ssd_test_mk_record("p4", Tier0Authority, 1L, OwnerAuthenticated, "P4", "Blocked"),
    ) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage blocking commit on fenced db")
  }
  match publish_portable_ssd_backup(db_tampered, path_join(dir, "backups/blocked.db")) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage blocking backup on fenced db")
  }
  // Backup file remains verified & intact at gen 3!
  assert_eq(
    verify_backup_integrity(backup_path, expected_workspace_id="ws-bk").unwrap().generation,
    3L,
  )
}

// ============================================================================
// SRC-018: 80% Block/Inode Cutover, Non-Tmpfs, Replaced Mount & SSD Fallback
// ============================================================================

///|
test "ssd_src018_cutover_80pct_block_inode_non_tmpfs_and_replaced_mount" {
  // 1. Healthy tmpfs below 80% on BOTH bytes and inodes + matching dev_id + matching gen -> RAM.
  let ok_stat = ssd_test_tmpfs_stat(10_000L, 7_999L, 1_000L, 799L, 42L)
  let d_ok = select_read_origin(Some(ok_stat), 42L, Some(5L), 5L)
  assert_eq(d_ok.origin, RamTmpfsProjection)
  assert_eq(d_ok.target_generation, 5L)
  assert_false(d_ok.suspend_volatile_growth)
  assert_eq(d_ok.fallback_reason, None)
  assert_true(can_admit_volatile_write(Some(ok_stat), 42L))

  // 2. Exact 80% block byte occupancy (8000 / 10000) -> SSD fallback & suspend volatile growth!
  let bytes_80 = ssd_test_tmpfs_stat(10_000L, 8_000L, 1_000L, 100L, 42L)
  let d_b80 = select_read_origin(Some(bytes_80), 42L, Some(5L), 5L)
  assert_eq(d_b80.origin, SsdAuthoritativeFallback)
  assert_eq(d_b80.target_generation, 5L)
  assert_true(d_b80.suspend_volatile_growth)
  assert_eq(d_b80.fallback_reason, Some(ScratchBytesAtCutover))
  assert_false(can_admit_volatile_write(Some(bytes_80), 42L))

  // 2b. Exact 16 GiB boundary check without overflow: threshold = 16 GiB - floor(16 GiB / 5).
  let cap_16g = 16L * GIB
  let thresh_16g = cap_16g - cap_16g / 5L
  let just_below = ssd_test_tmpfs_stat(cap_16g, thresh_16g - 1L, 100_000L, 100L, 42L)
  let exact_at = ssd_test_tmpfs_stat(cap_16g, thresh_16g, 100_000L, 100L, 42L)
  assert_eq(
    select_read_origin(Some(just_below), 42L, Some(5L), 5L).origin,
    RamTmpfsProjection,
  )
  assert_eq(
    select_read_origin(Some(exact_at), 42L, Some(5L), 5L).origin,
    SsdAuthoritativeFallback,
  )

  // 3. Exact 80% inode occupancy (800 / 1000) even with low byte usage (10%) -> SSD fallback!
  let inodes_80 = ssd_test_tmpfs_stat(10_000L, 1_000L, 1_000L, 800L, 42L)
  let d_i80 = select_read_origin(Some(inodes_80), 42L, Some(5L), 5L)
  assert_eq(d_i80.origin, SsdAuthoritativeFallback)
  assert_eq(d_i80.target_generation, 5L)
  assert_true(d_i80.suspend_volatile_growth)
  assert_eq(d_i80.fallback_reason, Some(ScratchInodesAtCutover))
  assert_false(can_admit_volatile_write(Some(inodes_80), 42L))

  // 4. Non-tmpfs (ordinary SSD directory, e.g. btrfs magic) -> SSD fallback & no volatile writes!
  let non_tmpfs : MountStat = {
    total_bytes: 1_000L * GIB,
    free_bytes: 900L * GIB,
    used_bytes: 100L * GIB,
    total_inodes: 10_000_000L,
    free_inodes: 9_900_000L,
    used_inodes: 100_000L,
    fs_magic: 0x9123683EL,
    dev_id: 42L,
    is_tmpfs: false,
  }
  let d_ssd = select_read_origin(Some(non_tmpfs), 42L, Some(5L), 5L)
  assert_eq(d_ssd.origin, SsdAuthoritativeFallback)
  assert_true(d_ssd.suspend_volatile_growth)
  assert_eq(d_ssd.fallback_reason, Some(ScratchNotTmpfs))
  assert_false(can_admit_volatile_write(Some(non_tmpfs), 42L))

  // 5. Replaced mount (dev_id changed from 42 to 99 during use) -> SSD fallback!
  let replaced = ssd_test_tmpfs_stat(10_000L, 1_000L, 1_000L, 100L, 99L)
  let d_rep = select_read_origin(Some(replaced), 42L, Some(5L), 5L)
  assert_eq(d_rep.origin, SsdAuthoritativeFallback)
  assert_true(d_rep.suspend_volatile_growth)
  assert_eq(d_rep.fallback_reason, Some(MountIdentityChanged))
  assert_false(can_admit_volatile_write(Some(replaced), 42L))

  // 6. Absent mount (None) -> SSD fallback!
  let d_none = select_read_origin(None, 42L, Some(5L), 5L)
  assert_eq(d_none.origin, SsdAuthoritativeFallback)
  assert_true(d_none.suspend_volatile_growth)
  assert_eq(d_none.fallback_reason, Some(ScratchAbsent))
  assert_false(can_admit_volatile_write(None, 42L))

  // 7. End-to-end ProjectionCoordinator recall switches seamlessly to SSD at the same generation
  // when scratch hits 80% or changes mount identity!
  let dir = ssd_test_dir("src018-e2e")
  defer ssd_test_cleanup_dir(dir)

  let db = AuthorityDb::open(
    "ws-fb",
    "scope-fb",
    path_join(dir, "auth.db"),
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let fb_r1 = ssd_test_mk_record("r-fb", Tier0Authority, 1L, OwnerAuthenticated, "FB", "Live")
  let _ = db
    .commit_authority_mutation(
      "ws-fb",
      "op-fb-1",
      0L,
      fb_r1,
      caller=ssd_test_sign_owner("ws-fb", "op-fb-1", fb_r1),
    )
    .unwrap()

  let coord = ProjectionCoordinator::new("ws-fb")
  let cand = coord.begin_candidate_build(db, "/mnt/ai-scratch/ws-fb/gen1.db").unwrap()
  let _ = coord.publish_candidate(db, cand).unwrap()

  // Healthy tmpfs serves from RAM at gen 1.
  let r_ram = coord.serve_recall(db, "ws-fb", Some(ok_stat), 42L).unwrap()
  assert_eq(r_ram.origin, RamTmpfsProjection)
  assert_eq(r_ram.snapshot.generation, 1L)

  // Same published gen 1 with 80% inodes -> serves exact gen 1 from SSD with growth suspended.
  let r_i80 = coord.serve_recall(db, "ws-fb", Some(inodes_80), 42L).unwrap()
  assert_eq(r_i80.origin, SsdAuthoritativeFallback)
  assert_false(r_i80.used_ram_mirror)
  assert_true(r_i80.suspend_volatile_growth)
  assert_eq(r_i80.fallback_reason, Some(ScratchInodesAtCutover))
  assert_eq(r_i80.snapshot.generation, 1L)
  assert_eq(r_i80.snapshot.records.length(), 1)

  // Replaced mount -> serves exact gen 1 from SSD with growth suspended.
  let r_rep = coord.serve_recall(db, "ws-fb", Some(replaced), 42L).unwrap()
  assert_eq(r_rep.origin, SsdAuthoritativeFallback)
  assert_true(r_rep.suspend_volatile_growth)
  assert_eq(r_rep.fallback_reason, Some(MountIdentityChanged))
  assert_eq(r_rep.snapshot.generation, 1L)
}

///|
test "ssd_src011_authorized_read_snapshot_and_cas_boundary_guards" {
  let dir = ssd_test_dir("src011-read-cas")
  defer ssd_test_cleanup_dir(dir)

  let db_path = path_join(dir, "ws.db")
  let reg = WorkspaceRegistry::new()
  let _ = reg
    .register({
      workspace_id: "ws-edge",
      trusted_scope: "scope-edge",
      ssd_db_path: db_path,
      ram_mirror_dir: "",
      backup_dir: "",
      registered_ms: 1L,
      active: true,
    })
    .unwrap()

  let db = reg
    .open_authority_db(
      "ws-edge",
      "scope-edge",
      owner_verifier_key=SSD_TEST_OWNER_KEY,
    )
    .unwrap()
  defer db.close()

  // Authorized read succeeds on trusted scope and rejects wrong scope / unregistered workspace.
  let snap0 = reg.authorized_read_snapshot(db, "ws-edge", "scope-edge").unwrap()
  assert_eq(snap0.generation, 0L)
  assert_eq(snap0.records.length(), 0)
  match reg.authorized_read_snapshot(db, "ws-edge", "bad-scope") {
    Err(WorkspaceScopeError(_)) => ()
    _ => fail("expected WorkspaceScopeError on unauthorized read")
  }

  // Negative and future expected_generation rejected cleanly by @proofs.next_generation_if_current.
  let rec = ssd_test_mk_record(
    "r-cas",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "CAS",
    "Guard check",
  )
  match
    db.commit_authority_mutation(
      "ws-edge",
      "op-neg",
      -1L,
      rec,
      caller=ssd_test_sign_owner("ws-edge", "op-neg", rec),
    ) {
    Err(StaleGeneration(_)) => ()
    _ => fail("expected StaleGeneration for negative expected_generation")
  }
  match
    db.commit_authority_mutation(
      "ws-edge",
      "op-future",
      99L,
      rec,
      caller=ssd_test_sign_owner("ws-edge", "op-future", rec),
    ) {
    Err(StaleGeneration(_)) => ()
    _ => fail("expected StaleGeneration for future expected_generation")
  }
  assert_eq(db.current_generation("ws-edge").unwrap(), 0L)
  assert_true(db.get_receipt("ws-edge", "op-neg").unwrap() is None)
  assert_true(db.get_receipt("ws-edge", "op-future").unwrap() is None)

  // Commit with superseded_by populated round-trips cleanly through SQLite.
  let sup_rec = ssd_test_mk_record(
    "r-sup",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Old Ruling",
    "Superseded body",
    superseded_by=Some("r-sup-v2"),
  )
  let _ = db
    .commit_authority_mutation(
      "ws-edge",
      "op-sup",
      0L,
      sup_rec,
      caller=ssd_test_sign_owner("ws-edge", "op-sup", sup_rec),
    )
    .unwrap()
  let snap1 = reg.authorized_read_snapshot(db, "ws-edge", "scope-edge").unwrap()
  assert_eq(snap1.generation, 1L)
  assert_eq(snap1.records[0].superseded_by, Some("r-sup-v2"))
}

///|
test "ssd_src015_live_wal_crash_copy_recovery_and_fenced_recall" {
  let dir = ssd_test_dir("src015-wal-crash")
  defer ssd_test_cleanup_dir(dir)

  let live_path = path_join(dir, "live.db")
  let crash_copy_path = path_join(dir, "crash_copy.db")
  let backup_path = path_join(dir, "backup.db")

  let db = AuthorityDb::open(
    "ws-crash",
    "scope-crash",
    live_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  let c1_rec = ssd_test_mk_record("pin-c1", Tier0Authority, 1L, OwnerAuthenticated, "Pin 1", "Durable 1")
  let _ = db
    .commit_authority_mutation(
      "ws-crash",
      "op-c1",
      0L,
      c1_rec,
      caller=ssd_test_sign_owner("ws-crash", "op-c1", c1_rec),
    )
    .unwrap()
  let _ = db
    .commit_authority_mutation(
      "ws-crash",
      "op-c2",
      1L,
      ssd_test_mk_record("cp-c2", Tier2Compaction, 1L, SystemCheckpoint, "CP 2", "Cursor 2"),
    )
    .unwrap()
  let _ = publish_portable_ssd_backup(db, backup_path).unwrap()

  // Simulate abrupt process loss while WAL frames are still uncheckpointed:
  // copy raw .db and .db-wal while live handle remains open!
  ssd_test_write_raw_bytes(crash_copy_path, ssd_test_read_raw_bytes(live_path))
  let live_wal = live_path + "-wal"
  if is_file(live_wal) && file_size(live_wal) > 0L {
    ssd_test_write_raw_bytes(crash_copy_path + "-wal", ssd_test_read_raw_bytes(live_wal))
  }

  // Recovery replays WAL cleanly and exposes complete committed generation 2.
  let recovered = verify_and_recover_authority(
    crash_copy_path,
    backup_path=Some(backup_path),
  ).unwrap()
  assert_eq(recovered.status, VerifiedPrimary)
  assert_eq(recovered.workspace_id, "ws-crash")
  assert_eq(recovered.generation, 2L)
  assert_eq(recovered.record_count, 2)
  assert_eq(recovered.receipt_count, 2)
  assert_true(recovered.backup_verified)
  assert_eq(recovered.backup_generation, Some(2L))

  // Verify fenced AuthorityDb also blocks ProjectionCoordinator::serve_recall
  // even if a RAM mirror was previously published!
  let coord = ProjectionCoordinator::new("ws-crash")
  let cand = coord.begin_candidate_build(db, "/mnt/ai-scratch/ws-crash/g2.db").unwrap()
  let _ = coord.publish_candidate(db, cand).unwrap()
  db.fence("simulated disk sync error")
  let ok_stat = ssd_test_tmpfs_stat(16L * GIB, 1L * GIB, 100_000L, 1_000L, 55L)
  match coord.serve_recall(db, "ws-crash", Some(ok_stat), 55L) {
    Err(CorruptStorage(_)) => ()
    _ => fail("expected CorruptStorage blocking recall while authority db is fenced")
  }
}

///|
test "ssd_src018_spoofed_magic_zero_capacity_and_post_contraction_cap" {
  // Spoofed is_tmpfs=true with non-tmpfs fs_magic must STILL fail closed to SSD!
  let spoofed : MountStat = {
    total_bytes: 16L * GIB,
    free_bytes: 15L * GIB,
    used_bytes: 1L * GIB,
    total_inodes: 100_000L,
    free_inodes: 99_000L,
    used_inodes: 1_000L,
    fs_magic: 0xEF53L, // ext4 magic, not TMPFS_MAGIC
    dev_id: 42L,
    is_tmpfs: true,
  }
  let d_spoof = select_read_origin(Some(spoofed), 42L, Some(3L), 3L)
  assert_eq(d_spoof.origin, SsdAuthoritativeFallback)
  assert_true(d_spoof.suspend_volatile_growth)
  assert_eq(d_spoof.fallback_reason, Some(ScratchNotTmpfs))

  // Zero-byte capacity triggers @proofs.scratch_cutover fallback.
  let zero_bytes = ssd_test_tmpfs_stat(0L, 0L, 1000L, 10L, 42L)
  let d_zb = select_read_origin(Some(zero_bytes), 42L, Some(3L), 3L)
  assert_eq(d_zb.origin, SsdAuthoritativeFallback)
  assert_true(d_zb.suspend_volatile_growth)
  assert_eq(d_zb.fallback_reason, Some(ScratchBytesAtCutover))

  // tmpfs mounted with nr_inodes=0 reports total_inodes == 0 (unlimited inodes)
  // and MUST NOT trigger ScratchInodesAtCutover (Fable #21).
  let unlimited_inodes = ssd_test_tmpfs_stat(10_000L, 100L, 0L, 0L, 42L)
  let d_ui = select_read_origin(Some(unlimited_inodes), 42L, Some(3L), 3L)
  assert_eq(d_ui.origin, RamTmpfsProjection)
  assert_false(d_ui.suspend_volatile_growth)
  assert_eq(d_ui.fallback_reason, None)

  // Negative total_inodes still fails closed to ScratchInodesAtCutover.
  let neg_inodes = ssd_test_tmpfs_stat(10_000L, 100L, -1L, 0L, 42L)
  let d_ni = select_read_origin(Some(neg_inodes), 42L, Some(3L), 3L)
  assert_eq(d_ni.origin, SsdAuthoritativeFallback)
  assert_true(d_ni.suspend_volatile_growth)
  assert_eq(d_ni.fallback_reason, Some(ScratchInodesAtCutover))

  // Verify post-contraction budget manager enforces lowered ceiling and never exceeds derived max.
  let mgr = ContextMemoryBudgetManager::new(128L * GIB, 16L * GIB)
  let _ = mgr.contract_pressure(20L * MIB).unwrap()
  assert_eq(mgr.aggregate_cap(), 20L * MIB)
  assert_eq(mgr.per_workspace_cap(), 20L * MIB)
  match mgr.reserve("too-big", "ws-1", DbFile, 21L * MIB, 16L * GIB, 1L * GIB) {
    Err(CapacityExceeded(_)) => ()
    _ => fail("expected CapacityExceeded against contracted 20 MiB cap")
  }
  // Attempting to raise cap above derived 512 MiB ceiling stays clamped at 512 MiB.
  let rep = mgr.contract_pressure(2L * GIB).unwrap()
  assert_eq(rep.new_aggregate_cap, 512L * MIB)
  assert_eq(rep.new_per_workspace_cap, 64L * MIB)
}

// ============================================================================
// Audit Hardening Regression Tests (Sol High #3, #8, Med #3; Fable #19, #21)
// ============================================================================

///|
test "ssd_audit_reject_backup_source_destination_aliasing_and_propagate_sidecar_err" {
  let dir = ssd_test_dir("audit-alias")
  defer ssd_test_cleanup_dir(dir)

  let db_path = path_join(dir, "live.db")
  let sub_dir = path_join(dir, "sub")
  let _ = mkdir_p(sub_dir, mode=0o700).unwrap()
  let db = AuthorityDb::open(
    "ws-alias",
    "scope-alias",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  let alias_p1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "Pin", "Live data")
  let _ = db
    .commit_authority_mutation(
      "ws-alias",
      "op-1",
      0L,
      alias_p1,
      caller=ssd_test_sign_owner("ws-alias", "op-1", alias_p1),
    )
    .unwrap()

  // Direct source == destination alias MUST be rejected without overwriting live DB.
  match publish_portable_ssd_backup(db, db_path) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput rejecting direct live-DB backup alias")
  }

  // Canonical .. traversal alias MUST be rejected.
  let dotdot_alias = path_join(sub_dir, "../live.db")
  match publish_portable_ssd_backup(db, dotdot_alias) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput rejecting canonical .. live-DB alias")
  }

  // Sidecar alias (targeting live DB's -wal) MUST be rejected.
  match publish_portable_ssd_backup(db, db_path + "-wal") {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput rejecting live-DB WAL sidecar alias")
  }

  // Symlink pointing at live DB MUST be rejected.
  let symlink_alias = path_join(dir, "link-to-live.db")
  let ln_res = run_argv(["ln", "-s", db_path, symlink_alias]).unwrap()
  assert_eq(ln_res.returncode, 0)
  match publish_portable_ssd_backup(db, symlink_alias) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput rejecting symlink backup destination")
  }

  // Live DB remains completely intact and usable after all rejected alias attempts!
  assert_eq(db.current_generation("ws-alias").unwrap(), 1L)
  assert_eq(db.list_records("ws-alias").unwrap().length(), 1)

  // Pre-existing sidecar entry at backup_path + "-wal" (file or directory) MUST fail closed
  // BEFORE publication without creating bad_backup or modifying/unlinking the sidecar (`Sol H8`)!
  let bad_backup = path_join(dir, "blocked_backup.db")
  let blocker_dir = bad_backup + "-wal"
  let _ = mkdir_p(blocker_dir, mode=0o700).unwrap()
  ssd_test_write_raw_bytes(path_join(blocker_dir, "keep"), str_to_utf8("x"))
  match publish_portable_ssd_backup(db, bad_backup) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput refusing publication when destination -wal sidecar exists")
  }
  assert_false(path_exists(bad_backup))
  assert_eq(read_file_text(path_join(blocker_dir, "keep")).unwrap(), "x")
}

///|
test "ssd_audit_idempotent_retry_preserves_original_authority_view_rev" {
  let dir = ssd_test_dir("audit-receipt-rev")
  defer ssd_test_cleanup_dir(dir)

  let db = AuthorityDb::open(
    "ws-rev",
    "scope-rev",
    path_join(dir, "auth.db"),
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  let rec1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "Pin 1", "v1")
  let rec2 = ssd_test_mk_record("d1", Tier1Workflow, 1L, VerifiedReceipt, "Dec 1", "v2")
  let rec3 = ssd_test_mk_record("p2", Tier0Authority, 1L, OwnerAuthenticated, "Pin 2", "v3")

  let r1 = db
    .commit_authority_mutation(
      "ws-rev",
      "op-1",
      0L,
      rec1,
      caller=ssd_test_sign_owner("ws-rev", "op-1", rec1),
    )
    .unwrap()
  assert_eq(r1.result_generation, 1L)
  assert_eq(r1.authority_view_rev, 1L)
  assert_false(r1.replayed)

  let r2 = db.commit_authority_mutation("ws-rev", "op-2", 1L, rec2).unwrap()
  assert_eq(r2.result_generation, 2L)
  assert_eq(r2.authority_view_rev, 2L)

  let r3 = db
    .commit_authority_mutation(
      "ws-rev",
      "op-3",
      2L,
      rec3,
      caller=ssd_test_sign_owner("ws-rev", "op-3", rec3),
    )
    .unwrap()
  assert_eq(r3.result_generation, 3L)
  assert_eq(r3.authority_view_rev, 3L)

  // Retry op-1 AFTER later mutations advanced authority_view_rev to 3:
  // must return exact original (generation=1, authority_view_rev=1), NOT current view_rev=3!
  let retry1 = db
    .commit_authority_mutation(
      "ws-rev",
      "op-1",
      0L,
      rec1,
      caller=ssd_test_sign_owner("ws-rev", "op-1", rec1),
    )
    .unwrap()
  assert_true(retry1.replayed)
  assert_eq(retry1.result_generation, 1L)
  assert_eq(retry1.authority_view_rev, 1L)
  assert_eq(retry1.payload_digest, r1.payload_digest)
  assert_eq(retry1.committed_ms, r1.committed_ms)

  // get_receipt must ALSO return the persisted original result_authority_view_rev!
  let fetched1 = db.get_receipt("ws-rev", "op-1").unwrap().unwrap()
  assert_eq(fetched1.result_generation, 1L)
  assert_eq(fetched1.authority_view_rev, 1L)
  let fetched2 = db.get_receipt("ws-rev", "op-2").unwrap().unwrap()
  assert_eq(fetched2.result_generation, 2L)
  assert_eq(fetched2.authority_view_rev, 2L)
}

///|
test "ssd_audit_readonly_recovery_preserves_wal_and_validates_pinned_snapshot" {
  let dir = ssd_test_dir("audit-ro-recovery")
  defer ssd_test_cleanup_dir(dir)

  let live_path = path_join(dir, "live.db")
  let suspect_path = path_join(dir, "suspect.db")
  let backup_path = path_join(dir, "backup.db")

  let db = AuthorityDb::open(
    "ws-ro",
    "scope-ro",
    live_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let _ = db.db.exec("PRAGMA wal_autocheckpoint=0;").unwrap()

  let ro_p1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "Pin 1", "Body 1")
  let _ = db
    .commit_authority_mutation(
      "ws-ro",
      "op-1",
      0L,
      ro_p1,
      caller=ssd_test_sign_owner("ws-ro", "op-1", ro_p1),
    )
    .unwrap()
  let _ = db
    .commit_authority_mutation(
      "ws-ro",
      "op-2",
      1L,
      ssd_test_mk_record("d1", Tier1Workflow, 1L, VerifiedReceipt, "Dec 1", "Body 2"),
    )
    .unwrap()
  let _ = publish_portable_ssd_backup(db, backup_path).unwrap()

  // Live concurrent check while writer stays open in WAL mode succeeds cleanly
  // inside ONE pinned BEGIN DEFERRED read transaction.
  let live_rec = verify_and_recover_authority(live_path, backup_path=Some(backup_path)).unwrap()
  assert_eq(live_rec.generation, 2L)
  assert_eq(live_rec.authority_view_rev, 2L)
  assert_eq(live_rec.receipt_count, 2)

  // Copy uncheckpointed primary + WAL to suspect_path, then verify read-only recovery
  // NEVER checkpoints or mutates primary OR WAL bytes!
  let raw_db = ssd_test_read_raw_bytes(live_path)
  let raw_wal = ssd_test_read_raw_bytes(live_path + "-wal")
  assert_true(raw_wal.length() > 0)
  ssd_test_write_raw_bytes(suspect_path, raw_db)
  ssd_test_write_raw_bytes(suspect_path + "-wal", raw_wal)

  let ro_rec = verify_and_recover_authority(suspect_path, backup_path=Some(backup_path)).unwrap()
  assert_eq(ro_rec.generation, 2L)
  assert_eq(ssd_test_read_raw_bytes(suspect_path), raw_db)
  assert_eq(ssd_test_read_raw_bytes(suspect_path + "-wal"), raw_wal)

  // Corrupt the WAL frames alongside the uncheckpointed WAL-mode primary DB:
  // recovery MUST fail with CorruptStorage and preserve BOTH primary and WAL
  // byte-for-byte untouched (never checkpointing or truncating the suspect WAL!).
  let corrupt_path = path_join(dir, "corrupt_wal_case.db")
  assert_true(raw_wal.length() >= 256)
  let mut_wal : FixedArray[Byte] = FixedArray::makei(raw_wal.length(), fn(i) {
    raw_wal[i]
  })
  // Flip bytes inside the WAL header/first frame so WAL replay fails closed.
  for i = 32; i < 200; i = i + 1 {
    mut_wal[i] = (mut_wal[i].to_int() ^ 0xFF).to_byte()
  }
  let corrupt_wal = Bytes::makei(mut_wal.length(), fn(i) { mut_wal[i] })
  ssd_test_write_raw_bytes(corrupt_path, raw_db)
  ssd_test_write_raw_bytes(corrupt_path + "-wal", corrupt_wal)

  match verify_and_recover_authority(corrupt_path, backup_path=Some(backup_path)) {
    Err(CorruptStorage(_)) => ()
    Err(other) =>
      fail("expected CorruptStorage on corrupt WAL, got: " + other.code() + " " + other.message())
    Ok(rep) =>
      fail(
        "expected CorruptStorage on corrupt WAL, got Ok gen=" +
          rep.generation.to_string(),
      )
  }
  assert_eq(ssd_test_read_raw_bytes(corrupt_path), raw_db)
  assert_eq(ssd_test_read_raw_bytes(corrupt_path + "-wal"), corrupt_wal)
}

///|
test "ssd_audit_storage_boundary_requires_owner_auth_for_tier0_and_owner_trust" {
  let dir = ssd_test_dir("audit-owner-auth")
  defer ssd_test_cleanup_dir(dir)

  // 0. AuthorityDb opened WITHOUT an owner_verifier_key MUST reject Tier 0 even with a signed caller (`Sol H3`)!
  let db_no_key = AuthorityDb::open("ws-auth", "scope-auth", path_join(dir, "auth_nokey.db")).unwrap()
  defer db_no_key.close()
  let t0_rec = ssd_test_mk_record(
    "pin-secret",
    Tier0Authority,
    1L,
    OwnerAuthenticated,
    "Pin",
    "Must require owner auth proof",
  )
  match
    db_no_key.commit_authority_mutation(
      "ws-auth",
      "op-nokey",
      0L,
      t0_rec,
      caller=ssd_test_sign_owner("ws-auth", "op-nokey", t0_rec),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied when AuthorityDb has no owner_verifier_key")
  }

  let db = AuthorityDb::open(
    "ws-auth",
    "scope-auth",
    path_join(dir, "auth.db"),
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()

  // 1. Default unauthenticated caller rejected for Tier 0!
  match db.commit_authority_mutation("ws-auth", "op-unauth", 0L, t0_rec) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for unauthenticated Tier 0 write")
  }

  // 2. Non-owner SystemWorkflowCaller rejected for Tier 0!
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-sys",
      0L,
      t0_rec,
      caller=SystemWorkflowCaller("agent-worker"),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for SystemWorkflowCaller Tier 0 write")
  }

  // 3. Invalid PinOwnerAuth (authenticated=false) or blank token rejected!
  let bad_auth : PinOwnerAuth = {
    owner_id: "owner-charles",
    authenticated: false,
    auth_method: "fido2",
  }
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-bad-auth",
      0L,
      t0_rec,
      caller=OwnerAuthenticatedCaller(bad_auth, "tok-123"),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for authenticated=false owner proof")
  }
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-blank-tok",
      0L,
      t0_rec,
      caller=OwnerAuthenticatedCaller(
        { owner_id: "owner-charles", authenticated: true, auth_method: "fido2" },
        "   ",
      ),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for blank owner auth token")
  }

  // 4. Unauthenticated caller attempting OwnerAuthenticated trust on non-Tier-0 rejected!
  let forged_trust = ssd_test_mk_record(
    "dec-forged",
    Tier1Workflow,
    1L,
    OwnerAuthenticated,
    "Forged Trust",
    "Escalation attempt",
  )
  match db.commit_authority_mutation("ws-auth", "op-forged", 0L, forged_trust) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for unauthenticated OwnerAuthenticated trust")
  }

  // 5. Self-asserted / forged / wrong-key / mismatched-op / mismatched-record owner callers
  //    MUST ALL be rejected cryptographically (`Sol H3`)!
  let valid_auth : PinOwnerAuth = {
    owner_id: "owner-charles",
    authenticated: true,
    auth_method: "fido2_owner_session",
  }
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-self-asserted",
      0L,
      t0_rec,
      caller=OwnerAuthenticatedCaller(valid_auth, "self-asserted-nonempty-token"),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for self-asserted non-MAC token")
  }
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-forged-hex",
      0L,
      t0_rec,
      caller=OwnerAuthenticatedCaller(
        valid_auth,
        "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      ),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for forged 64-hex MAC")
  }
  let wrong_key_caller = sign_owner_caller(
    "wrong-attacker-key-0123456789abcdef",
    valid_auth,
    "ws-auth",
    "op-wrong-key",
    t0_rec,
  ).unwrap()
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-wrong-key",
      0L,
      t0_rec,
      caller=wrong_key_caller,
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for wrong-key HMAC caller")
  }
  // MAC signed for op-other-id MUST NOT authorize op-rebound-id!
  let wrong_op_caller = ssd_test_sign_owner("ws-auth", "op-other-id", t0_rec)
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-rebound-id",
      0L,
      t0_rec,
      caller=wrong_op_caller,
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for MAC rebound to different op_id")
  }
  // MAC signed for another body MUST NOT authorize tampered body!
  let tampered_rec = { ..t0_rec, body: "TAMPERED BODY" }
  let body_mismatch_caller = ssd_test_sign_owner("ws-auth", "op-body-tamper", t0_rec)
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-body-tamper",
      0L,
      tampered_rec,
      caller=body_mismatch_caller,
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for MAC rebound to tampered body")
  }

  // 5b. Even authenticated owner cannot put non-OwnerAuthenticated trust class in Tier 0!
  let bad_t0_trust = ssd_test_mk_record(
    "pin-untrusted",
    Tier0Authority,
    1L,
    UntrustedEvidence,
    "Untrusted Pin",
    "Must be rejected",
  )
  match
    db.commit_authority_mutation(
      "ws-auth",
      "op-t0-untrusted",
      0L,
      bad_t0_trust,
      caller=ssd_test_sign_owner("ws-auth", "op-t0-untrusted", bad_t0_trust),
    ) {
    Err(AuthorizationDenied(_)) => ()
    _ => fail("expected AuthorizationDenied for Tier0 with non-OwnerAuthenticated trust")
  }

  // Zero writes leaked through any rejected call!
  assert_eq(db.current_generation("ws-auth").unwrap(), 0L)
  assert_eq(db.list_records("ws-auth").unwrap().length(), 0)

  // 6. Cryptographically signed owner caller succeeds for Tier 0 + OwnerAuthenticated!
  let ok_t0 = db
    .commit_authority_mutation(
      "ws-auth",
      "op-valid-t0",
      0L,
      t0_rec,
      caller=ssd_test_sign_owner("ws-auth", "op-valid-t0", t0_rec),
    )
    .unwrap()
  assert_eq(ok_t0.result_generation, 1L)

  // 7. Ordinary Tier 1/2/3 mutations still work without owner proof!
  let ok_t1 = db
    .commit_authority_mutation(
      "ws-auth",
      "op-valid-t1",
      1L,
      ssd_test_mk_record("d1", Tier1Workflow, 1L, VerifiedReceipt, "D1", "ok"),
    )
    .unwrap()
  assert_eq(ok_t1.result_generation, 2L)
}

///|
test "ssd_r2b_backup_fail_closed_canonicalization_and_exclusive_destination_ownership" {
  let dir = ssd_test_dir("r2b-h8-backup")
  defer ssd_test_cleanup_dir(dir)

  // 1. Native FFI canonicalization (zero /usr/bin/realpath subprocess) and strict fail-closed validation.
  let canon_dir = canonicalize_path(dir).unwrap()
  assert_eq(
    ssd_canonicalize_path(path_join(dir, "any.db")).unwrap(),
    path_join(canon_dir, "any.db"),
  )
  assert_eq(
    ssd_canonicalize_path(path_join(dir, "nested/sub/any.db")).unwrap(),
    path_join(canon_dir, "nested/sub/any.db"),
  )
  assert_true(ssd_canonicalize_path("") is Err(InvalidInput(_)))
  assert_true(
    ssd_canonicalize_path(path_join(dir, "uncreated/../escape.db"))
    is Err(InvalidInput(_)),
  )
  let dangling_link = path_join(dir, "dangling_link")
  let ln_dangling = run_argv(["ln", "-s", path_join(dir, "missing_target"), dangling_link]).unwrap()
  assert_eq(ln_dangling.returncode, 0)
  assert_true(
    ssd_canonicalize_path(dangling_link) is Err(WorkspaceScopeError(_)),
  )
  assert_true(
    ssd_canonicalize_path(path_join(dangling_link, "child.db"))
    is Err(WorkspaceScopeError(_)),
  )

  // 2. Create live authority DB for ws-src.
  let src_path = path_join(dir, "src_live.db")
  let db = AuthorityDb::open(
    "ws-src",
    "scope-src",
    src_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let src_p1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "Pin", "Src")
  let _ = db
    .commit_authority_mutation(
      "ws-src",
      "op-1",
      0L,
      src_p1,
      caller=ssd_test_sign_owner("ws-src", "op-1", src_p1),
    )
    .unwrap()

  // 3. Another live authority DB (different workspace) + its sidecars MUST NEVER be overwritten!
  let other_live_path = path_join(dir, "other_live.db")
  let other_db = AuthorityDb::open("ws-other", "scope-other", other_live_path).unwrap()
  let _ = other_db
    .commit_authority_mutation(
      "ws-other",
      "op-other-1",
      0L,
      ssd_test_mk_record("o1", Tier1Workflow, 1L, VerifiedReceipt, "Other", "Keep"),
    )
    .unwrap()
  match publish_portable_ssd_backup(db, other_live_path) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput refusing to overwrite another live authority DB")
  }
  assert_eq(other_db.current_generation("ws-other").unwrap(), 1L)
  assert_eq(other_db.list_records("ws-other").unwrap().length(), 1)
  other_db.close()

  // 4. Even a closed live authority DB of the SAME workspace (lacking managed backup marker)
  //    MUST be refused!
  let same_ws_live = path_join(dir, "same_ws_live.db")
  let db2 = AuthorityDb::open("ws-src", "scope-src2", same_ws_live).unwrap()
  let _ = db2
    .commit_authority_mutation(
      "ws-src",
      "op-keep",
      0L,
      ssd_test_mk_record("k1", Tier1Workflow, 1L, VerifiedReceipt, "Keep", "Live copy"),
    )
    .unwrap()
  db2.close()
  match publish_portable_ssd_backup(db, same_ws_live) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput refusing to overwrite un-marked live DB of same workspace")
  }
  let check_same = AuthorityDb::open("ws-src", "scope-src2", same_ws_live).unwrap()
  assert_eq(check_same.list_records("ws-src").unwrap()[0].record_id, "k1")
  check_same.close()

  // 5. Unrelated SQLite DB and unrelated plain user file MUST be refused and preserved byte-for-byte!
  let unrelated_sql_path = path_join(dir, "unrelated.sqlite")
  let udb = sql_open(unrelated_sql_path).unwrap()
  udb.exec("CREATE TABLE notes(id INTEGER PRIMARY KEY, body TEXT); INSERT INTO notes VALUES (1, 'important');").unwrap()
  udb.close()
  let raw_unrelated = ssd_test_read_raw_bytes(unrelated_sql_path)
  match publish_portable_ssd_backup(db, unrelated_sql_path) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput refusing to overwrite unrelated SQLite DB")
  }
  assert_eq(ssd_test_read_raw_bytes(unrelated_sql_path), raw_unrelated)

  let user_file = path_join(dir, "config.json")
  let user_bytes = str_to_utf8("{\"keep\":true}")
  ssd_test_write_raw_bytes(user_file, user_bytes)
  match publish_portable_ssd_backup(db, user_file) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput refusing to overwrite existing non-SQLite file")
  }
  assert_eq(ssd_test_read_raw_bytes(user_file), user_bytes)

  // 6. Symlink sidecar at destination MUST be rejected before unlink!
  let symlink_sc_dst = path_join(dir, "sym_sc_dst.db")
  let victim = path_join(dir, "victim.txt")
  ssd_test_write_raw_bytes(victim, str_to_utf8("DO_NOT_DELETE"))
  let ln_r = run_argv(["ln", "-s", victim, symlink_sc_dst + "-wal"]).unwrap()
  assert_eq(ln_r.returncode, 0)
  match publish_portable_ssd_backup(db, symlink_sc_dst) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput rejecting symlink sidecar at backup destination")
  }
  assert_eq(ssd_test_read_raw_bytes(victim), str_to_utf8("DO_NOT_DELETE"))

  // 7. New destination succeeds, marks backup managed; allow_overwrite_managed=false refuses overwrite,
  //    default allow_overwrite_managed=true updates ONLY that verified managed backup!
  let managed_bk = path_join(dir, "backups/ws_src_managed.db")
  let bm1 = publish_portable_ssd_backup(db, managed_bk).unwrap()
  assert_eq(bm1.generation, 1L)
  match publish_portable_ssd_backup(db, managed_bk, allow_overwrite_managed=false) {
    Err(InvalidInput(_)) => ()
    _ => fail("expected InvalidInput when allow_overwrite_managed=false on existing managed backup")
  }
  let _ = db
    .commit_authority_mutation(
      "ws-src",
      "op-2",
      1L,
      ssd_test_mk_record("p2", Tier1Workflow, 1L, VerifiedReceipt, "D2", "Second"),
    )
    .unwrap()
  let bm2 = publish_portable_ssd_backup(db, managed_bk).unwrap()
  assert_eq(bm2.generation, 2L)
}

///|
test "ssd_r2b_legacy_unmigrated_readonly_recovery_and_sentinel_upgrade" {
  let dir = ssd_test_dir("r2b-m3-legacy")
  defer ssd_test_cleanup_dir(dir)

  // Case A: Mixed legacy DB (gen=3, authority_view_rev=2) WITHOUT result_authority_view_rev column.
  let legacy_mixed_path = path_join(dir, "legacy_mixed.db")
  let ldb = sql_open(legacy_mixed_path).unwrap()
  ldb
    .exec(
      (
        #|CREATE TABLE workspace_meta (
        #|  workspace_id TEXT PRIMARY KEY,
        #|  generation INTEGER NOT NULL,
        #|  authority_view_rev INTEGER NOT NULL,
        #|  schema_version INTEGER NOT NULL,
        #|  updated_ms INTEGER NOT NULL
        #|);
        #|CREATE TABLE op_receipts (
        #|  workspace_id TEXT NOT NULL,
        #|  op_id TEXT NOT NULL,
        #|  payload_digest TEXT NOT NULL,
        #|  result_generation INTEGER NOT NULL,
        #|  committed_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, op_id)
        #|);
        #|CREATE TABLE authority_records (
        #|  workspace_id TEXT NOT NULL,
        #|  record_id TEXT NOT NULL,
        #|  tier INTEGER NOT NULL,
        #|  revision INTEGER NOT NULL,
        #|  superseded_by TEXT,
        #|  trust_class TEXT NOT NULL,
        #|  title TEXT NOT NULL,
        #|  body TEXT NOT NULL,
        #|  content_digest TEXT NOT NULL,
        #|  created_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, record_id, revision)
        #|);
      ),
    )
    .unwrap()
  ldb
    .exec(
      "INSERT INTO workspace_meta VALUES ('ws-legacy', 3, 2, 1, 1000);",
    )
    .unwrap()
  let r1 = ssd_test_mk_record("rec-1", Tier0Authority, 1L, OwnerAuthenticated, "T0", "B0")
  let r2 = ssd_test_mk_record("rec-2", Tier3Evidence, 1L, UntrustedEvidence, "T3", "B3")
  let r3 = ssd_test_mk_record("rec-3", Tier1Workflow, 1L, VerifiedReceipt, "T1", "B1")
  let d1 = ssd_compute_content_digest(r1.record_id, r1.tier, r1.revision, r1.superseded_by, r1.trust_class, r1.title, r1.body)
  let d2 = ssd_compute_content_digest(r2.record_id, r2.tier, r2.revision, r2.superseded_by, r2.trust_class, r2.title, r2.body)
  let d3 = ssd_compute_content_digest(r3.record_id, r3.tier, r3.revision, r3.superseded_by, r3.trust_class, r3.title, r3.body)
  let p1 = ssd_compute_payload_digest("ws-legacy", r1, d1)
  let p2 = ssd_compute_payload_digest("ws-legacy", r2, d2)
  let p3 = ssd_compute_payload_digest("ws-legacy", r3, d3)
  ssd_insert_record_tx(ldb, "ws-legacy", r1, d1, 1001L).unwrap()
  ssd_insert_record_tx(ldb, "ws-legacy", r2, d2, 1002L).unwrap()
  ssd_insert_record_tx(ldb, "ws-legacy", r3, d3, 1003L).unwrap()
  ldb
    .exec(
      "INSERT INTO op_receipts VALUES ('ws-legacy', 'op-1', '" + p1 + "', 1, 1001);" +
      "INSERT INTO op_receipts VALUES ('ws-legacy', 'op-2', '" + p2 + "', 2, 1002);" +
      "INSERT INTO op_receipts VALUES ('ws-legacy', 'op-3', '" + p3 + "', 3, 1003);",
    )
    .unwrap()
  ldb.close()

  let raw_before_ro = ssd_test_read_raw_bytes(legacy_mixed_path)

  // Read-only recovery of unmigrated legacy DB MUST succeed cleanly and flag legacy_schema_migration_needed!
  let ro_rep = verify_and_recover_authority(legacy_mixed_path).unwrap()
  assert_eq(ro_rep.status, VerifiedPrimary)
  assert_eq(ro_rep.workspace_id, "ws-legacy")
  assert_eq(ro_rep.generation, 3L)
  assert_eq(ro_rep.authority_view_rev, 2L)
  assert_eq(ro_rep.record_count, 3)
  assert_eq(ro_rep.receipt_count, 3)
  assert_true(ro_rep.legacy_schema_migration_needed)
  assert_eq(ssd_test_read_raw_bytes(legacy_mixed_path), raw_before_ro)

  // Keyed AuthorityDb::open on an existing legacy/unbound DB MUST fail closed (`Sol Confirm5 H3`)!
  assert_true(
    AuthorityDb::open(
      "ws-legacy",
      "scope-legacy",
      legacy_mixed_path,
      owner_verifier_key=SSD_TEST_OWNER_KEY,
    )
    is Err(AuthorizationDenied(_)),
  )

  // Live unkeyed upgrade via AuthorityDb::open migrates op_receipts cleanly while
  // keeping `owner_key_fingerprint == ""` unbound (never auto-binding a caller key):
  // latest receipt (gen 3 == meta.generation) gets exact rev 2, while ambiguous earlier
  // legacy receipts get explicit sentinel -1 (LEGACY_UNKNOWN_AUTHORITY_VIEW_REV), NOT bogus 0!
  let upgraded = AuthorityDb::open(
    "ws-legacy",
    "scope-legacy",
    legacy_mixed_path,
  ).unwrap()
  defer upgraded.close()
  assert_eq(upgraded.owner_key_fingerprint, "")
  let rcpt1 = upgraded.get_receipt("ws-legacy", "op-1").unwrap().unwrap()
  assert_eq(rcpt1.result_generation, 1L)
  assert_eq(rcpt1.authority_view_rev, LEGACY_UNKNOWN_AUTHORITY_VIEW_REV)
  let rcpt2 = upgraded.get_receipt("ws-legacy", "op-2").unwrap().unwrap()
  assert_eq(rcpt2.result_generation, 2L)
  assert_eq(rcpt2.authority_view_rev, LEGACY_UNKNOWN_AUTHORITY_VIEW_REV)
  let rcpt3 = upgraded.get_receipt("ws-legacy", "op-3").unwrap().unwrap()
  assert_eq(rcpt3.result_generation, 3L)
  assert_eq(rcpt3.authority_view_rev, 2L)

  // Tier 0 / OwnerAuthenticated replay on an unbound legacy DB remains rejected fail-closed.
  assert_true(
    upgraded.commit_authority_mutation(
      "ws-legacy",
      "op-1",
      0L,
      r1,
      caller=ssd_test_sign_owner("ws-legacy", "op-1", r1),
    )
    is Err(AuthorizationDenied(_)),
  )

  // Non-Tier-0 idempotent retry of op-2 preserves explicit unknown sentinel -1 (never bogus 0).
  let replay2 = upgraded
    .commit_authority_mutation("ws-legacy", "op-2", 0L, r2)
    .unwrap()
  assert_true(replay2.replayed)
  assert_eq(replay2.authority_view_rev, LEGACY_UNKNOWN_AUTHORITY_VIEW_REV)

  // Post-upgrade recovery succeeds with legacy_schema_migration_needed == false!
  let post_rep = verify_and_recover_authority(legacy_mixed_path).unwrap()
  assert_false(post_rep.legacy_schema_migration_needed)
  assert_eq(post_rep.receipt_count, 3)

  // Case B: Deterministic legacy DB (gen == authority_view_rev == 2) initializes ALL receipts accurately!
  let legacy_det_path = path_join(dir, "legacy_det.db")
  let ddb = sql_open(legacy_det_path).unwrap()
  ddb
    .exec(
      (
        #|CREATE TABLE workspace_meta (
        #|  workspace_id TEXT PRIMARY KEY,
        #|  generation INTEGER NOT NULL,
        #|  authority_view_rev INTEGER NOT NULL,
        #|  schema_version INTEGER NOT NULL,
        #|  updated_ms INTEGER NOT NULL
        #|);
        #|CREATE TABLE op_receipts (
        #|  workspace_id TEXT NOT NULL,
        #|  op_id TEXT NOT NULL,
        #|  payload_digest TEXT NOT NULL,
        #|  result_generation INTEGER NOT NULL,
        #|  committed_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, op_id)
        #|);
        #|CREATE TABLE authority_records (
        #|  workspace_id TEXT NOT NULL,
        #|  record_id TEXT NOT NULL,
        #|  tier INTEGER NOT NULL,
        #|  revision INTEGER NOT NULL,
        #|  superseded_by TEXT,
        #|  trust_class TEXT NOT NULL,
        #|  title TEXT NOT NULL,
        #|  body TEXT NOT NULL,
        #|  content_digest TEXT NOT NULL,
        #|  created_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, record_id, revision)
        #|);
        #|INSERT INTO workspace_meta VALUES ('ws-det', 2, 2, 1, 2000);
        #|INSERT INTO op_receipts VALUES ('ws-det', 'd-op-1', 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 1, 2001);
        #|INSERT INTO op_receipts VALUES ('ws-det', 'd-op-2', 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 2, 2002);
      ),
    )
    .unwrap()
  ddb.close()
  let det_up = AuthorityDb::open("ws-det", "scope-det", legacy_det_path).unwrap()
  defer det_up.close()
  assert_eq(det_up.get_receipt("ws-det", "d-op-1").unwrap().unwrap().authority_view_rev, 1L)
  assert_eq(det_up.get_receipt("ws-det", "d-op-2").unwrap().unwrap().authority_view_rev, 2L)
}

///|
test "ssd_r3a_fable_b2_confined_rename_unlink_and_sql_file_dev_id" {
  let dir = ssd_test_dir("r3a-b2")
  let outside = ssd_test_dir("r3a-b2-outside")
  defer {
    ssd_test_cleanup_dir(dir)
    ssd_test_cleanup_dir(outside)
  }

  // 1. Confined rename & unlink inside base_dir
  mkdir_confined(dir, "ctx/ws1", mode=0o700).unwrap()
  write_file_confined(dir, "ctx/ws1/stage.tmp", str_to_utf8("payload-v1"), mode=0o600).unwrap()
  rename_confined(dir, "ctx/ws1/stage.tmp", "ctx/ws1/final.db").unwrap()
  assert_false(path_exists(path_join(dir, "ctx/ws1/stage.tmp")))
  assert_eq(
    @utf8.decode_lossy(read_file_confined(dir, "ctx/ws1/final.db").unwrap()[:]),
    "payload-v1",
  )

  // Reject path traversal escapes
  assert_true(
    rename_confined(dir, "ctx/ws1/final.db", "../escape.db")
    is Err(WorkspaceScopeError(_)),
  )
  assert_true(
    unlink_confined(dir, "../escape.db") is Err(WorkspaceScopeError(_)),
  )

  // Unlink existing file, missing file with ignore_missing=true vs false
  unlink_confined(dir, "ctx/ws1/final.db", ignore_missing=false).unwrap()
  assert_false(path_exists(path_join(dir, "ctx/ws1/final.db")))
  unlink_confined(dir, "ctx/ws1/final.db", ignore_missing=true).unwrap()
  assert_true(
    unlink_confined(dir, "ctx/ws1/final.db", ignore_missing=false)
    is Err(StorageError(_)),
  )

  // Symlink parent & symlink leaf MUST be rejected with WorkspaceScopeError
  let victim = path_join(outside, "victim.txt")
  write_file_atomic(victim, "keep-me").unwrap()
  let link_dir = path_join(dir, "ctx/link_ws")
  let ln_dir = run_argv_absolute(["/bin/ln", "-s", outside, link_dir]).unwrap()
  assert_eq(ln_dir.returncode, 0)
  write_file_confined(dir, "ctx/ws1/src.tmp", str_to_utf8("overwrite"), mode=0o600).unwrap()
  assert_true(
    rename_confined(dir, "ctx/ws1/src.tmp", "ctx/link_ws/victim.txt")
    is Err(WorkspaceScopeError(_)),
  )
  assert_true(
    unlink_confined(dir, "ctx/link_ws/victim.txt", ignore_missing=true)
    is Err(WorkspaceScopeError(_)),
  )
  let link_leaf = path_join(dir, "ctx/ws1/leaf_link")
  let ln_leaf = run_argv_absolute(["/bin/ln", "-s", victim, link_leaf]).unwrap()
  assert_eq(ln_leaf.returncode, 0)
  assert_true(
    unlink_confined(dir, "ctx/ws1/leaf_link", ignore_missing=true)
    is Err(WorkspaceScopeError(_)),
  )
  assert_true(
    rename_confined(dir, "ctx/ws1/src.tmp", "ctx/ws1/leaf_link")
    is Err(WorkspaceScopeError(_)),
  )
  assert_eq(read_file_text(victim).unwrap(), "keep-me")

  // 2. Pinned mount dirfd (`statx` mnt_id) + `sqlite3_deserialize` read-only
  //    SQLite open + immutable verified `SqlDb::file_dev_id()` / `file_mnt_id()` (`Sol H10`, `Fable C1`)!
  let db_path = path_join(dir, "dev_check.db")
  let rw = sql_open(db_path, read_only=false).unwrap()
  rw.exec("CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (42);").unwrap()
  // Unpinned path-based `sql_open` has no pinned OS fd -> `file_dev_id()` MUST fail closed!
  assert_true(rw.file_dev_id() is Err(_))
  assert_true(rw.file_mnt_id() is Err(_))
  rw.close()

  let dir_dev = stat_mount(dir).unwrap().dev_id
  let dir_mnt = stat_mount_id(dir).unwrap()
  assert_true(dir_mnt > 0L)

  // Mismatched `expected_mnt_id` MUST be rejected (distinguishes same-device bind mounts)!
  assert_true(
    open_mount_dirfd(
      dir,
      expected_dev_id=dir_dev,
      expected_mnt_id=dir_mnt + 9999L,
      require_tmpfs=false,
    )
    is Err(MountInvalid(_)),
  )
  // Non-tmpfs dir (current workspace dir on persistent SSD) rejected when `require_tmpfs=true`!
  let ssd_cwd_st = stat_mount(".").unwrap()
  assert_false(ssd_cwd_st.is_tmpfs)
  let ssd_cwd_mnt = stat_mount_id(".").unwrap()
  assert_true(
    open_mount_dirfd(
      ".",
      expected_dev_id=ssd_cwd_st.dev_id,
      expected_mnt_id=ssd_cwd_mnt,
      require_tmpfs=true,
    )
    is Err(MountInvalid(_)),
  )

  let pinned_dir = open_mount_dirfd(
    dir,
    expected_dev_id=dir_dev,
    expected_mnt_id=dir_mnt,
    require_tmpfs=false,
  ).unwrap()
  defer pinned_dir.close()
  assert_eq(pinned_dir.dev_id, dir_dev)
  assert_eq(pinned_dir.mnt_id, dir_mnt)

  let pinned_ro = sql_open_readonly_at_dirfd(
    pinned_dir,
    "dev_check.db",
    expected_dev_id=dir_dev,
    expected_mnt_id=dir_mnt,
    require_tmpfs=false,
  ).unwrap()
  assert_eq(pinned_ro.file_dev_id().unwrap(), dir_dev)
  assert_eq(pinned_ro.file_mnt_id().unwrap(), dir_mnt)
  // H10: Zero pathname is ever passed to SQLite (`sqlite3_db_filename` is empty/in-memory)
  // and `SQLITE_DESERIALIZE_READONLY` rejects all write attempts with `SQLITE_READONLY`!
  assert_eq(pinned_ro.db_filename(), "")
  match pinned_ro.exec("INSERT INTO t VALUES (123);") {
    Err(StorageError(msg)) =>
      assert_true(
        ssd_str_contains_sub(msg, "readonly") || ssd_str_contains_sub(msg, "(8)"),
        msg="expected SQLITE_READONLY, got: " + msg,
      )
    _ => fail("expected SQLITE_READONLY on write to deserialized handle")
  }
  assert_true(pinned_ro.exec("CREATE TABLE evil(y INTEGER);") is Err(StorageError(_)))

  // Even if an attacker replaces `dev_check.db` on disk after open (or deletes it),
  // the deserialized `:memory:` handle STILL reads the exact original verified bytes (`42`),
  // and `file_dev_id`/`file_mnt_id` remain bound to the immutable verified mount metadata!
  let swap_tmp = path_join(dir, "swap_other.db")
  let other = sql_open(swap_tmp, read_only=false).unwrap()
  other.exec("CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (999);").unwrap()
  other.close()
  atomic_rename(swap_tmp, db_path).unwrap()
  assert_eq(pinned_ro.file_dev_id().unwrap(), dir_dev)
  assert_eq(pinned_ro.file_mnt_id().unwrap(), dir_mnt)
  let qst = pinned_ro.prepare("SELECT x FROM t;").unwrap()
  assert_eq(qst.step(), SQLITE_ROW)
  assert_eq(qst.col_int64(0), 42L)
  qst.finalize()
  pinned_ro.close()

  // Unpinned on-disk handle has non-empty db_filename and fails closed on file_dev_id/file_mnt_id!
  let unpinned_disk = sql_open(db_path, read_only=true).unwrap()
  assert_true(unpinned_disk.db_filename().length() > 0)
  assert_true(unpinned_disk.file_dev_id() is Err(_))
  assert_true(unpinned_disk.file_mnt_id() is Err(_))
  unpinned_disk.close()

  // Tampered WAL-mode database MUST be rejected fail-closed by `sql_open_readonly_at_dirfd`!
  let wal_path = path_join(dir, "wal_proj.db")
  let wal_db = sql_open(wal_path, read_only=false).unwrap()
  ignore(ssd_query_pragma_text(wal_db, "PRAGMA journal_mode = WAL;").unwrap())
  wal_db.exec("CREATE TABLE w(x INTEGER); INSERT INTO w VALUES (1);").unwrap()
  wal_db.close()
  assert_true(
    sql_open_readonly_at_dirfd(
      pinned_dir,
      "wal_proj.db",
      expected_dev_id=dir_dev,
      expected_mnt_id=dir_mnt,
      require_tmpfs=false,
    )
    is Err(MountInvalid(_)),
  )

  // :memory: DB is not a pinned deserialized handle -> file_dev_id & file_mnt_id return Err
  let mem = sql_open(":memory:", read_only=false).unwrap()
  assert_eq(mem.db_filename(), "")
  assert_true(mem.file_dev_id() is Err(_))
  assert_true(mem.file_mnt_id() is Err(_))
  mem.close()

  // 3. C streaming sha256_file_hex matches MoonBit sha256_hex bit-for-bit
  let hash_file = path_join(dir, "hash_check.txt")
  let payload = "Dreamscape R3-A SHA-256 verification payload!"
  write_file_atomic(hash_file, payload).unwrap()
  assert_eq(sha256_file_hex(hash_file).unwrap(), sha256_hex(payload))
  let self_sha = self_binary_sha256_hex().unwrap()
  assert_eq(self_sha.length(), 64)
}

///|
test "ssd_r3a_sol_m7_deadline_clamps_busy_timeout_and_restores_15s" {
  let dir = ssd_test_dir("r3a-m7-busy")
  defer ssd_test_cleanup_dir(dir)
  let db_path = path_join(dir, "busy.db")

  let db1 = sql_open(db_path, read_only=false).unwrap()
  defer db1.close()
  db1.exec("CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT);").unwrap()

  // Default busy_timeout is 15000 ms
  assert_eq(ssd_query_pragma_int64(db1, "PRAGMA busy_timeout;").unwrap(), 15000L)

  // Tight future deadline clamps busy_timeout to remaining ms (<= 20 ms)
  let now = clock_monotonic_ms()
  db1.set_deadline_ms(now + 20L)
  let t_tight = ssd_query_pragma_int64(db1, "PRAGMA busy_timeout;").unwrap()
  assert_true(t_tight >= 1L && t_tight <= 25L)

  // Far future deadline clamps busy_timeout to at most 250 ms
  db1.set_deadline_ms(now + 60_000L)
  assert_eq(ssd_query_pragma_int64(db1, "PRAGMA busy_timeout;").unwrap(), 250L)

  // Already-expired deadline clamps busy_timeout to 1 ms
  db1.set_deadline_ms(now - 100L)
  assert_eq(ssd_query_pragma_int64(db1, "PRAGMA busy_timeout;").unwrap(), 1L)

  // clear_deadline restores 15000 ms
  db1.clear_deadline()
  assert_eq(ssd_query_pragma_int64(db1, "PRAGMA busy_timeout;").unwrap(), 15000L)

  // Real write-lock contention: conn2 with tight 15 ms deadline fails fast (< 500 ms),
  // never blocking for SQLite's separate 15-second busy timeout!
  let db2 = sql_open(db_path, read_only=false).unwrap()
  defer db2.close()
  db1.exec("BEGIN EXCLUSIVE;").unwrap()
  db1.exec("INSERT INTO kv VALUES ('a', '1');").unwrap()
  let t0 = clock_monotonic_ns()
  db2.set_deadline_ms(clock_monotonic_ms() + 15L)
  let contended = db2.exec("BEGIN IMMEDIATE;")
  let elapsed_ms = (clock_monotonic_ns() - t0) / 1_000_000L
  db2.clear_deadline()
  ignore(db1.exec("ROLLBACK;"))
  assert_true(contended is Err(_))
  assert_true(elapsed_ms < 500L)
  assert_eq(ssd_query_pragma_int64(db2, "PRAGMA busy_timeout;").unwrap(), 15000L)
}

///|
test "ssd_r3a_sol_h8_backup_holds_exclusive_flock_across_preflight_and_publish" {
  let dir = ssd_test_dir("r3a-h8-flock")
  defer ssd_test_cleanup_dir(dir)

  let live_path = path_join(dir, "live/authority.db")
  let backup_dir = path_join(dir, "backups")
  mkdir_p(backup_dir, mode=0o700).unwrap()
  let backup_path = path_join(backup_dir, "managed.db")
  let canon_backup_dir = canonicalize_path(backup_dir).unwrap()
  let lock_path = path_join(canon_backup_dir, ".dreamscape-backup.lock")

  let db = AuthorityDb::open(
    "ws-h8-lock",
    "scope-h8",
    live_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let h8_r1 = ssd_test_mk_record("r1", Tier0Authority, 1L, OwnerAuthenticated, "T", "B")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-lock",
      "op-h8-1",
      0L,
      h8_r1,
      caller=ssd_test_sign_owner("ws-h8-lock", "op-h8-1", h8_r1),
    )
    .unwrap(),
  )

  // Initial publish succeeds and releases lock afterwards
  let m1 = publish_portable_ssd_backup(db, backup_path).unwrap()
  assert_eq(m1.generation, 1L)
  assert_true(path_exists(lock_path))

  // Holding `.dreamscape-backup.lock` externally MUST block BOTH publish_portable_ssd_backup
  // and publish_portable_ssd_backup_from_staged fail-closed with AuthorityConflict!
  let held_fd = flock_acquire(lock_path).unwrap()
  assert_true(
    publish_portable_ssd_backup(db, backup_path) is Err(AuthorityConflict(_)),
  )
  let staged_path = path_join(backup_dir, "staged.tmp")
  db.db.backup_to_file(staged_path).unwrap()
  assert_true(
    publish_portable_ssd_backup_from_staged(staged_path, backup_path, "ws-h8-lock")
    is Err(AuthorityConflict(_)),
  )
  flock_release(held_fd).unwrap()

  // Once lock is released, staged publish succeeds cleanly and releases lock again!
  let m2 = publish_portable_ssd_backup_from_staged(
    staged_path,
    backup_path,
    "ws-h8-lock",
  ).unwrap()
  assert_eq(m2.generation, 1L)
  let recheck_fd = flock_acquire(lock_path).unwrap()
  flock_release(recheck_fd).unwrap()

  // Refusing to use the lock file itself as backup destination
  assert_true(
    publish_portable_ssd_backup(db, lock_path) is Err(InvalidInput(_)),
  )
}

///|
test "ssd_r3a_sol_m3_repairs_confirm1_zero_view_revs_and_enforces_ge_1" {
  let dir = ssd_test_dir("r3a-m3-confirm1")
  defer ssd_test_cleanup_dir(dir)

  // Case 1: Confirm1-migrated DB where op_receipts ALREADY has result_authority_view_rev
  // column populated with fabricated 0s while workspace_meta.authority_view_rev > 0.
  let c1_path = path_join(dir, "confirm1_migrated.db")
  let c1 = sql_open(c1_path).unwrap()
  c1
    .exec(
      (
        #|CREATE TABLE workspace_meta (
        #|  workspace_id TEXT PRIMARY KEY,
        #|  generation INTEGER NOT NULL CHECK (generation >= 0),
        #|  authority_view_rev INTEGER NOT NULL CHECK (authority_view_rev >= 0),
        #|  schema_version INTEGER NOT NULL CHECK (schema_version >= 1),
        #|  updated_ms INTEGER NOT NULL
        #|);
        #|CREATE TABLE op_receipts (
        #|  workspace_id TEXT NOT NULL,
        #|  op_id TEXT NOT NULL,
        #|  payload_digest TEXT NOT NULL,
        #|  result_generation INTEGER NOT NULL CHECK (result_generation >= 1),
        #|  result_authority_view_rev INTEGER NOT NULL CHECK (result_authority_view_rev >= 0),
        #|  committed_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, op_id)
        #|);
        #|CREATE TABLE authority_records (
        #|  workspace_id TEXT NOT NULL,
        #|  record_id TEXT NOT NULL,
        #|  tier INTEGER NOT NULL,
        #|  revision INTEGER NOT NULL,
        #|  superseded_by TEXT,
        #|  trust_class TEXT NOT NULL,
        #|  title TEXT NOT NULL,
        #|  body TEXT NOT NULL,
        #|  content_digest TEXT NOT NULL,
        #|  created_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, record_id, revision)
        #|);
        #|INSERT INTO workspace_meta VALUES ('ws-c1', 3, 2, 1, 1000);
        #|INSERT INTO op_receipts VALUES ('ws-c1', 'c1-op-1', '1111111111111111111111111111111111111111111111111111111111111111', 1, 0, 1001);
        #|INSERT INTO op_receipts VALUES ('ws-c1', 'c1-op-2', '2222222222222222222222222222222222222222222222222222222222222222', 2, 0, 1002);
        #|INSERT INTO op_receipts VALUES ('ws-c1', 'c1-op-3', '3333333333333333333333333333333333333333333333333333333333333333', 3, 2, 1003);
      ),
    )
    .unwrap()
  c1.close()

  // Read-only recovery flags pending Confirm1 repair before open
  let pre_rep = verify_and_recover_authority(c1_path).unwrap()
  assert_true(pre_rep.legacy_schema_migration_needed)

  // AuthorityDb::open repairs ambiguous 0s -> LEGACY_UNKNOWN_AUTHORITY_VIEW_REV (-1),
  // upgrading the restrictive CHECK (>= 0) constraint atomically!
  let repaired = AuthorityDb::open("ws-c1", "scope-c1", c1_path).unwrap()
  assert_eq(
    repaired.get_receipt("ws-c1", "c1-op-1").unwrap().unwrap().authority_view_rev,
    LEGACY_UNKNOWN_AUTHORITY_VIEW_REV,
  )
  assert_eq(
    repaired.get_receipt("ws-c1", "c1-op-2").unwrap().unwrap().authority_view_rev,
    LEGACY_UNKNOWN_AUTHORITY_VIEW_REV,
  )
  assert_eq(
    repaired.get_receipt("ws-c1", "c1-op-3").unwrap().unwrap().authority_view_rev,
    2L,
  )
  repaired.close()

  // Re-opening is idempotent and read-only recovery reports clean state!
  let reopened = AuthorityDb::open("ws-c1", "scope-c1", c1_path).unwrap()
  assert_eq(
    reopened.get_receipt("ws-c1", "c1-op-1").unwrap().unwrap().authority_view_rev,
    LEGACY_UNKNOWN_AUTHORITY_VIEW_REV,
  )
  reopened.close()
  let post_rep = verify_and_recover_authority(c1_path).unwrap()
  assert_false(post_rep.legacy_schema_migration_needed)

  // Case 2: New valid commits (even Tier 3 on a brand new workspace) ALWAYS record
  // authority_view_rev >= 1, never 0!
  let fresh_path = path_join(dir, "fresh_ge1.db")
  let fresh = AuthorityDb::open("ws-fresh", "scope-fresh", fresh_path).unwrap()
  defer fresh.close()
  let r_t3_first = fresh
    .commit_authority_mutation(
      "ws-fresh",
      "op-t3-1",
      0L,
      ssd_test_mk_record("c1", Tier3Evidence, 1L, UntrustedEvidence, "C1", "B1"),
    )
    .unwrap()
  assert_eq(r_t3_first.result_generation, 1L)
  assert_true(r_t3_first.authority_view_rev >= 1L)
  assert_eq(r_t3_first.authority_view_rev, 1L)
  let r_t3_second = fresh
    .commit_authority_mutation(
      "ws-fresh",
      "op-t3-2",
      1L,
      ssd_test_mk_record("c2", Tier3Evidence, 1L, UntrustedEvidence, "C2", "B2"),
    )
    .unwrap()
  assert_eq(r_t3_second.result_generation, 2L)
  assert_eq(r_t3_second.authority_view_rev, 1L)
}

///|
test "ssd_r4_h8_destination_race_aborts_fail_closed_preserving_modified_dest_and_sidecars" {
  // Sol H8:
  // 1. Concurrent modification/replacement of an existing managed backup destination
  //    between verification and publish MUST abort fail-closed (AuthorityConflict)
  //    WITHOUT unlinking the live destination's -wal/-shm sidecars!
  // 2. Concurrent creation of a previously non-existent destination between verify
  //    and publish MUST abort via kernel renameat2(RENAME_NOREPLACE) WITHOUT clobbering
  //    the newly created file or deleting its sidecars!
  // 3. An externally held flock on the existing destination DB file itself MUST
  //    block publication fail-closed with AuthorityConflict!
  let dir = ssd_test_dir("r4-h8-dest-race")
  defer ssd_test_cleanup_dir(dir)
  let prev_hook = ssd_backup_pre_publish_hook.val
  defer {
    ssd_backup_pre_publish_hook.val = prev_hook
  }

  let live_path = path_join(dir, "live/authority.db")
  let backup_dir = path_join(dir, "backups")
  mkdir_p(backup_dir, mode=0o700).unwrap()
  let db = AuthorityDb::open(
    "ws-h8-race",
    "scope-h8-race",
    live_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let rec1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "P1", "V1")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-race",
      "op-1",
      0L,
      rec1,
      caller=ssd_test_sign_owner("ws-h8-race", "op-1", rec1),
    )
    .unwrap(),
  )

  // Case 1: New destination created concurrently before publish -> RENAME_NOREPLACE rejects!
  let new_dst = path_join(backup_dir, "new_raced.db")
  let new_wal = new_dst + "-wal"
  let new_shm = new_dst + "-shm"
  ssd_backup_pre_publish_hook.val = Some(fn() {
    ssd_backup_pre_publish_hook.val = None
    write_file_atomic(new_dst, "CONCURRENT_NEW_WRITER_DB", mode=0o600).unwrap()
    write_file_atomic(new_wal, "LIVE_NEW_WAL", mode=0o600).unwrap()
    write_file_atomic(new_shm, "LIVE_NEW_SHM", mode=0o600).unwrap()
  })
  assert_true(
    publish_portable_ssd_backup(db, new_dst) is Err(AuthorityConflict(_)),
  )
  ssd_backup_pre_publish_hook.val = None
  assert_eq(read_file_text(new_dst).unwrap(), "CONCURRENT_NEW_WRITER_DB")
  assert_eq(read_file_text(new_wal).unwrap(), "LIVE_NEW_WAL")
  assert_eq(read_file_text(new_shm).unwrap(), "LIVE_NEW_SHM")

  // Case 2: Existing managed backup modified concurrently between verify and publish ->
  // fingerprint mismatch rejects BEFORE renameat AND preserves live destination + sidecars!
  let existing_dst = path_join(backup_dir, "existing_managed.db")
  ignore(publish_portable_ssd_backup(db, existing_dst).unwrap())
  let ex_wal = existing_dst + "-wal"
  let ex_shm = existing_dst + "-shm"
  ssd_backup_pre_publish_hook.val = Some(fn() {
    ssd_backup_pre_publish_hook.val = None
    // Simulate a non-flock concurrent writer replacing destination & creating live WAL/SHM.
    let repl_tmp = path_join(backup_dir, "concurrent_repl.tmp")
    write_file_atomic(repl_tmp, "MODIFIED_LIVE_DESTINATION_DB", mode=0o600).unwrap()
    atomic_rename(repl_tmp, existing_dst).unwrap()
    write_file_atomic(ex_wal, "MODIFIED_LIVE_WAL", mode=0o600).unwrap()
    write_file_atomic(ex_shm, "MODIFIED_LIVE_SHM", mode=0o600).unwrap()
  })
  assert_true(
    publish_portable_ssd_backup(db, existing_dst) is Err(AuthorityConflict(_)),
  )
  ssd_backup_pre_publish_hook.val = None
  assert_eq(read_file_text(existing_dst).unwrap(), "MODIFIED_LIVE_DESTINATION_DB")
  assert_eq(read_file_text(ex_wal).unwrap(), "MODIFIED_LIVE_WAL")
  assert_eq(read_file_text(ex_shm).unwrap(), "MODIFIED_LIVE_SHM")

  // Case 3: External exclusive flock held on destination DB file itself blocks publish!
  let locked_dst = path_join(backup_dir, "locked_managed.db")
  ignore(publish_portable_ssd_backup(db, locked_dst).unwrap())
  let held_dst_fd = flock_acquire(locked_dst).unwrap()
  assert_true(
    publish_portable_ssd_backup(db, locked_dst) is Err(AuthorityConflict(_)),
  )
  ignore(flock_release(held_dst_fd))
  assert_true(publish_portable_ssd_backup(db, locked_dst) is Ok(_))

  // Case 4 (`Sol Confirm4 H8` sidecar-only race): Existing managed backup untouched,
  // concurrent writer ONLY creates `<dest>-wal` and `<dest>-shm` between verify and publish ->
  // MUST abort fail-closed with AuthorityConflict AND preserve both sidecars + dest intact!
  let sc_race_dst = path_join(backup_dir, "sidecar_only_race.db")
  ignore(publish_portable_ssd_backup(db, sc_race_dst).unwrap())
  let sc_before = ssd_test_read_raw_bytes(sc_race_dst)
  let sc_wal = sc_race_dst + "-wal"
  let sc_shm = sc_race_dst + "-shm"
  ssd_backup_pre_publish_hook.val = Some(fn() {
    ssd_backup_pre_publish_hook.val = None
    write_file_atomic(sc_wal, "SIDECAR_ONLY_RACE_WAL", mode=0o600).unwrap()
    write_file_atomic(sc_shm, "SIDECAR_ONLY_RACE_SHM", mode=0o600).unwrap()
  })
  assert_true(
    publish_portable_ssd_backup(db, sc_race_dst) is Err(AuthorityConflict(_)),
  )
  ssd_backup_pre_publish_hook.val = None
  assert_eq(ssd_test_read_raw_bytes(sc_race_dst), sc_before)
  assert_eq(read_file_text(sc_wal).unwrap(), "SIDECAR_ONLY_RACE_WAL")
  assert_eq(read_file_text(sc_shm).unwrap(), "SIDECAR_ONLY_RACE_SHM")

  // Case 5 (`Sol Confirm4 H8` fresh-dest sidecar race): Fresh destination where a concurrent
  // writer creates ONLY `<dest>-wal` between verify and publish -> MUST abort fail-closed
  // without creating `<dest>` or unlinking `<dest>-wal`!
  let fresh_sc_dst = path_join(backup_dir, "fresh_sidecar_race.db")
  let fresh_sc_wal = fresh_sc_dst + "-wal"
  ssd_backup_pre_publish_hook.val = Some(fn() {
    ssd_backup_pre_publish_hook.val = None
    write_file_atomic(fresh_sc_wal, "FRESH_RACE_WAL", mode=0o600).unwrap()
  })
  assert_true(
    publish_portable_ssd_backup(db, fresh_sc_dst) is Err(AuthorityConflict(_)),
  )
  ssd_backup_pre_publish_hook.val = None
  assert_false(path_exists(fresh_sc_dst))
  assert_eq(read_file_text(fresh_sc_wal).unwrap(), "FRESH_RACE_WAL")

  // Case 6 (`Sol Confirm4 H8` SQLite BEGIN EXCLUSIVE): Active SQLite reader/writer lock on
  // existing managed backup blocks overwrite fail-closed with AuthorityConflict!
  let sql_busy_dst = path_join(backup_dir, "sqlite_busy_managed.db")
  ignore(publish_portable_ssd_backup(db, sql_busy_dst).unwrap())
  let active_conn = sql_open(sql_busy_dst, read_only=false).unwrap()
  active_conn.exec("BEGIN IMMEDIATE;").unwrap()
  assert_true(
    publish_portable_ssd_backup(db, sql_busy_dst) is Err(AuthorityConflict(_)),
  )
  active_conn.exec("ROLLBACK;").unwrap()
  active_conn.close()
  assert_true(publish_portable_ssd_backup(db, sql_busy_dst) is Ok(_))
}

///|
test "ssd_r5_sol_h3_persistent_owner_key_fingerprint_and_d2_len_prefix_mac" {
  let dir = ssd_test_dir("r5-h3-key-bind")
  defer ssd_test_cleanup_dir(dir)
  let db_path = path_join(dir, "bound_authority.db")
  let attacker_key = "attacker-forged-owner-verifier-key-32b"

  // 1. Create DB with authentic owner verifier key; binds persistent owner_key_fingerprint.
  let db1 = AuthorityDb::open(
    "ws-h3-bind",
    "scope-h3-bind",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  let expected_fp = ssd_owner_key_fingerprint(SSD_TEST_OWNER_KEY)
  assert_eq(db1.owner_key_fingerprint, expected_fp)
  let r1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "Pin1", "Body1")
  ignore(
    db1
    .commit_authority_mutation(
      "ws-h3-bind",
      "op-1",
      0L,
      r1,
      caller=ssd_test_sign_owner("ws-h3-bind", "op-1", r1),
    )
    .unwrap(),
  )
  // SQLite immutability trigger MUST block overwriting owner_key_fingerprint once bound!
  let forged_fp = ssd_owner_key_fingerprint(attacker_key)
  assert_true(
    db1.db.exec(
      "UPDATE workspace_meta SET owner_key_fingerprint = '" +
      forged_fp +
      "' WHERE workspace_id = 'ws-h3-bind';",
    )
    is Err(StorageError(_)),
  )
  db1.close()

  // 2. Reopening with an attacker-chosen verifier key MUST fail closed with AuthorizationDenied!
  assert_true(
    AuthorityDb::open(
      "ws-h3-bind",
      "scope-h3-bind",
      db_path,
      owner_verifier_key=attacker_key,
    )
    is Err(AuthorizationDenied(_)),
  )

  // 3. Reopening read-only (empty owner_verifier_key) still allows reads/recall,
  //    preserves owner_key_fingerprint untouched, and blocks ANY Tier 0 / OwnerAuthenticated mutation!
  let db_ro = AuthorityDb::open("ws-h3-bind", "scope-h3-bind", db_path).unwrap()
  assert_eq(db_ro.owner_key_fingerprint, expected_fp)
  assert_eq(db_ro.list_records("ws-h3-bind").unwrap().length(), 1)
  assert_eq(db_ro.read_meta("ws-h3-bind").unwrap().generation, 1L)
  let r2 = ssd_test_mk_record("p2", Tier0Authority, 1L, OwnerAuthenticated, "Pin2", "Blocked")
  assert_true(
    db_ro.commit_authority_mutation(
      "ws-h3-bind",
      "op-2-ro",
      1L,
      r2,
      caller=ssd_test_sign_owner("ws-h3-bind", "op-2-ro", r2),
    )
    is Err(AuthorizationDenied(_)),
  )
  db_ro.close()

  // 4. Reopening with the authentic key still succeeds and admits authentic Tier 0 writes!
  let db2 = AuthorityDb::open(
    "ws-h3-bind",
    "scope-h3-bind",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  assert_eq(db2.owner_key_fingerprint, expected_fp)
  let rcpt2 = db2
    .commit_authority_mutation(
      "ws-h3-bind",
      "op-2-ok",
      1L,
      r2,
      caller=ssd_test_sign_owner("ws-h3-bind", "op-2-ok", r2),
    )
    .unwrap()
  assert_eq(rcpt2.result_generation, 2L)
  db2.close()

  // 5. Existing unbound / legacy DB MUST reject any keyed open fail-closed (`Sol Confirm5 H3`),
  //    leave `owner_key_fingerprint == ""`, allow unkeyed read-only/non-Tier-0 operations,
  //    block raw-SQL fingerprint updates via trigger, and reject Tier 0 mutations!
  let unbound_path = path_join(dir, "existing_unbound.db")
  let ub0 = AuthorityDb::open("ws-ub", "scope-ub", unbound_path).unwrap()
  assert_eq(ub0.owner_key_fingerprint, "")
  let t3_rec = ssd_test_mk_record("ev-1", Tier3Evidence, 1L, UntrustedEvidence, "Ev", "Body")
  ignore(ub0.commit_authority_mutation("ws-ub", "op-ev-1", 0L, t3_rec).unwrap())
  ub0.close()

  // Public keyed open on existing unbound DB MUST fail closed with AuthorizationDenied!
  assert_true(
    AuthorityDb::open(
      "ws-ub",
      "scope-ub",
      unbound_path,
      owner_verifier_key=SSD_TEST_OWNER_KEY,
    )
    is Err(AuthorizationDenied(_)),
  )
  assert_true(
    AuthorityDb::open(
      "ws-ub",
      "scope-ub",
      unbound_path,
      owner_verifier_key=attacker_key,
    )
    is Err(AuthorizationDenied(_)),
  )
  // Unkeyed reopen still succeeds, confirms persisted `owner_key_fingerprint == ""`,
  // blocks raw-SQL trigger bypass, and rejects Tier 0 / OwnerAuthenticated mutations!
  let ub1 = AuthorityDb::open("ws-ub", "scope-ub", unbound_path).unwrap()
  assert_eq(ub1.owner_key_fingerprint, "")
  assert_eq(ub1.list_records("ws-ub").unwrap().length(), 1)
  assert_true(
    ub1.db.exec(
      "UPDATE workspace_meta SET owner_key_fingerprint = '" +
      forged_fp +
      "' WHERE workspace_id = 'ws-ub';",
    )
    is Err(StorageError(_)),
  )
  let ub_t0 = ssd_test_mk_record("p-ub", Tier0Authority, 1L, OwnerAuthenticated, "PinUB", "Denied")
  assert_true(
    ub1.commit_authority_mutation(
      "ws-ub",
      "op-ub-t0",
      1L,
      ub_t0,
      caller=ssd_test_sign_owner("ws-ub", "op-ub-t0", ub_t0),
    )
    is Err(AuthorizationDenied(_)),
  )
  ub1.close()

  // Legacy DB (pre-H3 schema without `owner_key_fingerprint` column) MUST ALSO reject
  // a public keyed open with AuthorizationDenied and leave `owner_key_fingerprint == ""`!
  let legacy_h3_path = path_join(dir, "legacy_no_fp_col.db")
  let ldb = sql_open(legacy_h3_path).unwrap()
  ldb
    .exec(
      (
        #|CREATE TABLE workspace_meta (
        #|  workspace_id TEXT PRIMARY KEY,
        #|  generation INTEGER NOT NULL,
        #|  authority_view_rev INTEGER NOT NULL,
        #|  schema_version INTEGER NOT NULL,
        #|  updated_ms INTEGER NOT NULL
        #|);
        #|CREATE TABLE op_receipts (
        #|  workspace_id TEXT NOT NULL,
        #|  op_id TEXT NOT NULL,
        #|  payload_digest TEXT NOT NULL,
        #|  result_generation INTEGER NOT NULL,
        #|  result_authority_view_rev INTEGER NOT NULL,
        #|  committed_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, op_id)
        #|);
        #|CREATE TABLE authority_records (
        #|  workspace_id TEXT NOT NULL,
        #|  record_id TEXT NOT NULL,
        #|  tier INTEGER NOT NULL,
        #|  revision INTEGER NOT NULL,
        #|  superseded_by TEXT,
        #|  trust_class TEXT NOT NULL,
        #|  title TEXT NOT NULL,
        #|  body TEXT NOT NULL,
        #|  content_digest TEXT NOT NULL,
        #|  created_ms INTEGER NOT NULL,
        #|  PRIMARY KEY (workspace_id, record_id, revision)
        #|);
        #|INSERT INTO workspace_meta VALUES ('ws-legacy-h3', 0, 0, 1, 1000);
      ),
    )
    .unwrap()
  ldb.close()
  assert_true(
    AuthorityDb::open(
      "ws-legacy-h3",
      "scope-legacy-h3",
      legacy_h3_path,
      owner_verifier_key=attacker_key,
    )
    is Err(AuthorizationDenied(_)),
  )
  let legacy_ro = AuthorityDb::open("ws-legacy-h3", "scope-legacy-h3", legacy_h3_path).unwrap()
  assert_eq(legacy_ro.owner_key_fingerprint, "")
  assert_true(
    legacy_ro.commit_authority_mutation(
      "ws-legacy-h3",
      "op-leg-t0",
      0L,
      ub_t0,
      caller=ssd_test_sign_owner("ws-legacy-h3", "op-leg-t0", ub_t0),
    )
    is Err(AuthorizationDenied(_)),
  )
  legacy_ro.close()

  // 6. Bonus D2: length-prefixed owner proof HMAC prevents newline/delimiter collisions!
  let auth_a : PinOwnerAuth = {
    owner_id: "alice\nmethod=fido2",
    authenticated: true,
    auth_method: "pin",
  }
  let auth_b : PinOwnerAuth = {
    owner_id: "alice",
    authenticated: true,
    auth_method: "fido2\nmethod=pin",
  }
  let tok_a = sign_owner_caller(SSD_TEST_OWNER_KEY, auth_a, "ws-d2", "op-d2", r1).unwrap()
  let tok_b = sign_owner_caller(SSD_TEST_OWNER_KEY, auth_b, "ws-d2", "op-d2", r1).unwrap()
  assert_true(tok_a != tok_b)
  assert_true(tok_a.verify_owner_proof(SSD_TEST_OWNER_KEY, "ws-d2", "op-d2", r1))
  assert_true(tok_b.verify_owner_proof(SSD_TEST_OWNER_KEY, "ws-d2", "op-d2", r1))
}

///|
extern "c" fn ffi_ds_wbtest_arm_post_rename_race(
  mode : Int,
) -> Unit = "ds_wbtest_arm_post_rename_race"

///|
test "ssd_r6_sol_h8_post_noreplace_sidecar_rollback_and_preserve_staged_on_rc_minus5" {
  let dir = ssd_test_dir("r6-h8-post-rename")
  defer ssd_test_cleanup_dir(dir)
  defer ffi_ds_wbtest_arm_post_rename_race(0)

  let live_path = path_join(dir, "live/authority.db")
  let backup_dir = path_join(dir, "backups")
  let stage_dir = path_join(dir, "staging")
  mkdir_p(backup_dir, mode=0o700).unwrap()
  mkdir_p(stage_dir, mode=0o700).unwrap()

  let db = AuthorityDb::open(
    "ws-h8-r6",
    "scope-h8-r6",
    live_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db.close()
  let rec1 = ssd_test_mk_record("p1", Tier0Authority, 1L, OwnerAuthenticated, "P1", "V1")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-r6",
      "op-1",
      0L,
      rec1,
      caller=ssd_test_sign_owner("ws-h8-r6", "op-1", rec1),
    )
    .unwrap(),
  )

  // (a1) Post-RENAME_NOREPLACE sidecar race on CONFINED path (`ds_rename_confined_checked`):
  // sidecar appears right after RENAME_NOREPLACE succeeds -> rolls back dst->src cleanly (-4),
  // preserves concurrent `<dst>-wal` untouched, leaves `dst` absent, and cleans up staged file!
  let nr_conf_dst = path_join(backup_dir, "nr_confined.db")
  let nr_conf_staged = path_join(backup_dir, "nr_confined.staged.tmp")
  db.db.backup_to_file(nr_conf_staged).unwrap()
  ffi_ds_wbtest_arm_post_rename_race(1)
  assert_true(
    publish_portable_ssd_backup_from_staged(
      nr_conf_staged,
      nr_conf_dst,
      "ws-h8-r6",
    )
    is Err(AuthorityConflict(_)),
  )
  assert_false(path_exists(nr_conf_dst))
  assert_false(path_exists(nr_conf_staged))
  assert_eq(read_file_text(nr_conf_dst + "-wal").unwrap(), "POST_RENAME_WAL")

  // (a2) Post-RENAME_NOREPLACE sidecar race on CROSS-DIR path (`ds_rename_path_checked`):
  let nr_path_dst = path_join(backup_dir, "nr_crossdir.db")
  let nr_path_staged = path_join(stage_dir, "nr_crossdir.staged.tmp")
  db.db.backup_to_file(nr_path_staged).unwrap()
  ffi_ds_wbtest_arm_post_rename_race(1)
  assert_true(
    publish_portable_ssd_backup_from_staged(
      nr_path_staged,
      nr_path_dst,
      "ws-h8-r6",
    )
    is Err(AuthorityConflict(_)),
  )
  assert_false(path_exists(nr_path_dst))
  assert_false(path_exists(nr_path_staged))
  assert_eq(read_file_text(nr_path_dst + "-wal").unwrap(), "POST_RENAME_WAL")

  // (a3) Post-RENAME_NOREPLACE rollback FAILURE (-5) when `src` is reoccupied:
  // MUST return distinct rollback-failed StorageError AND NOT delete `staged_tmp_path`!
  let nr_fail_dst = path_join(backup_dir, "nr_rollback_fail.db")
  let nr_fail_staged = path_join(backup_dir, "nr_rollback_fail.staged.tmp")
  db.db.backup_to_file(nr_fail_staged).unwrap()
  ffi_ds_wbtest_arm_post_rename_race(2)
  match
    publish_portable_ssd_backup_from_staged(
      nr_fail_staged,
      nr_fail_dst,
      "ws-h8-r6",
    ) {
    Err(StorageError(msg)) =>
      assert_true(msg.has_prefix(BACKUP_RENAME_ROLLBACK_FAILED_PREFIX))
    _ => fail("expected rollback-failed StorageError (-5) on RENAME_NOREPLACE rollback failure")
  }
  assert_true(path_exists(nr_fail_staged))
  assert_eq(read_file_text(nr_fail_staged).unwrap(), "BLOCKER_AT_SRC")
  assert_eq(read_file_text(nr_fail_dst + "-wal").unwrap(), "POST_RENAME_WAL")

  // (b1) RENAME_EXCHANGE swap-back SUCCESS (-4) on CONFINED path:
  // existing managed backup stays intact at `dst`, `<dst>-wal` preserved, staged file cleaned up!
  let ex_ok_dst = path_join(backup_dir, "ex_ok_confined.db")
  ignore(publish_portable_ssd_backup(db, ex_ok_dst).unwrap())
  let ex_ok_orig_bytes = ssd_test_read_raw_bytes(ex_ok_dst)
  let rec2 = ssd_test_mk_record("p2", Tier0Authority, 1L, OwnerAuthenticated, "P2", "V2")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-r6",
      "op-2",
      1L,
      rec2,
      caller=ssd_test_sign_owner("ws-h8-r6", "op-2", rec2),
    )
    .unwrap(),
  )
  let ex_ok_staged = path_join(backup_dir, "ex_ok_confined.staged.tmp")
  db.db.backup_to_file(ex_ok_staged).unwrap()
  ffi_ds_wbtest_arm_post_rename_race(3)
  assert_true(
    publish_portable_ssd_backup_from_staged(
      ex_ok_staged,
      ex_ok_dst,
      "ws-h8-r6",
    )
    is Err(AuthorityConflict(_)),
  )
  assert_eq(ssd_test_read_raw_bytes(ex_ok_dst), ex_ok_orig_bytes)
  assert_false(path_exists(ex_ok_staged))
  assert_eq(read_file_text(ex_ok_dst + "-wal").unwrap(), "POST_EXCHANGE_WAL")

  // (b2) RENAME_EXCHANGE swap-back FAILURE (-5) on CONFINED path (`ds_rename_confined_checked`):
  // commit a newer generation (gen 3) before staging so displaced gen-2 backup bytes differ
  // from the newly staged gen-3 bytes; `ssd_recovery.mbt` MUST NOT delete `staged_tmp_path`,
  // preserving the displaced gen-2 managed backup byte-for-byte!
  let ex_fail_conf_dst = path_join(backup_dir, "ex_fail_confined.db")
  ignore(publish_portable_ssd_backup(db, ex_fail_conf_dst).unwrap())
  let ex_fail_conf_orig_bytes = ssd_test_read_raw_bytes(ex_fail_conf_dst)
  let rec3 = ssd_test_mk_record("p3", Tier0Authority, 1L, OwnerAuthenticated, "P3", "V3")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-r6",
      "op-3",
      2L,
      rec3,
      caller=ssd_test_sign_owner("ws-h8-r6", "op-3", rec3),
    )
    .unwrap(),
  )
  let ex_fail_conf_staged = path_join(backup_dir, "ex_fail_confined.staged.tmp")
  db.db.backup_to_file(ex_fail_conf_staged).unwrap()
  assert_true(ssd_test_read_raw_bytes(ex_fail_conf_staged) != ex_fail_conf_orig_bytes)
  ffi_ds_wbtest_arm_post_rename_race(4)
  match
    publish_portable_ssd_backup_from_staged(
      ex_fail_conf_staged,
      ex_fail_conf_dst,
      "ws-h8-r6",
    ) {
    Err(StorageError(msg)) =>
      assert_true(msg.has_prefix(BACKUP_RENAME_ROLLBACK_FAILED_PREFIX))
    _ => fail("expected rollback-failed StorageError (-5) on confined RENAME_EXCHANGE swap-back failure")
  }
  assert_true(path_exists(ex_fail_conf_staged))
  assert_eq(ssd_test_read_raw_bytes(ex_fail_conf_staged), ex_fail_conf_orig_bytes)
  let preserved_bm = verify_backup_integrity(
    ex_fail_conf_staged,
    expected_workspace_id="ws-h8-r6",
  ).unwrap()
  assert_eq(preserved_bm.generation, 2L)

  // (b3) RENAME_EXCHANGE swap-back FAILURE (-5) on CROSS-DIR path (`ds_rename_path_checked`):
  // displaced gen-3 backup at `stage_dir/...` MUST likewise be preserved untouched when gen-4 fails!
  let ex_fail_path_dst = path_join(backup_dir, "ex_fail_crossdir.db")
  ignore(publish_portable_ssd_backup(db, ex_fail_path_dst).unwrap())
  let ex_fail_path_orig_bytes = ssd_test_read_raw_bytes(ex_fail_path_dst)
  let rec4 = ssd_test_mk_record("p4", Tier0Authority, 1L, OwnerAuthenticated, "P4", "V4")
  ignore(
    db
    .commit_authority_mutation(
      "ws-h8-r6",
      "op-4",
      3L,
      rec4,
      caller=ssd_test_sign_owner("ws-h8-r6", "op-4", rec4),
    )
    .unwrap(),
  )
  let ex_fail_path_staged = path_join(stage_dir, "ex_fail_crossdir.staged.tmp")
  db.db.backup_to_file(ex_fail_path_staged).unwrap()
  assert_true(ssd_test_read_raw_bytes(ex_fail_path_staged) != ex_fail_path_orig_bytes)
  ffi_ds_wbtest_arm_post_rename_race(4)
  match
    publish_portable_ssd_backup_from_staged(
      ex_fail_path_staged,
      ex_fail_path_dst,
      "ws-h8-r6",
    ) {
    Err(StorageError(msg)) =>
      assert_true(msg.has_prefix(BACKUP_RENAME_ROLLBACK_FAILED_PREFIX))
    _ => fail("expected rollback-failed StorageError (-5) on cross-dir RENAME_EXCHANGE swap-back failure")
  }
  assert_true(path_exists(ex_fail_path_staged))
  assert_eq(ssd_test_read_raw_bytes(ex_fail_path_staged), ex_fail_path_orig_bytes)
  let preserved_bm2 = verify_backup_integrity(
    ex_fail_path_staged,
    expected_workspace_id="ws-h8-r6",
  ).unwrap()
  assert_eq(preserved_bm2.generation, 3L)
}

///|
test "ssd_r7_h3_atomic_v1_to_v2_trigger_upgrade" {
  let root = ssd_test_dir("r7_h3_atomic_trig")
  defer ssd_test_cleanup_dir(root)
  let db_path = path_join(root, "authority.db")
  // Seed an existing bound DB with the legacy v1 trigger (`OLD.owner_key_fingerprint <> ''`)
  let db0 = AuthorityDb::open(
    "ws-r7-trig",
    "scope-r7-trig",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  db0.close()
  let raw = sql_open(db_path).unwrap()
  raw
  .exec(
    (
      #|DROP TRIGGER IF EXISTS trg_workspace_meta_owner_key_fp_immutable;
      #|CREATE TRIGGER trg_workspace_meta_owner_key_fp_immutable
      #|BEFORE UPDATE OF owner_key_fingerprint ON workspace_meta
      #|WHEN OLD.owner_key_fingerprint <> '' AND NEW.owner_key_fingerprint <> OLD.owner_key_fingerprint
      #|BEGIN
      #|  SELECT RAISE(ABORT, 'owner_key_fingerprint is immutable after creation');
      #|END;
    ),
  )
  .unwrap()
  raw.close()

  // Reopen via AuthorityDb::open -> upgrades v1 trigger atomically inside BEGIN IMMEDIATE..COMMIT
  let db1 = AuthorityDb::open(
    "ws-r7-trig",
    "scope-r7-trig",
    db_path,
    owner_verifier_key=SSD_TEST_OWNER_KEY,
  ).unwrap()
  defer db1.close()

  let st = db1.db
  .prepare(
    "SELECT sql FROM sqlite_master WHERE type = 'trigger' AND name = 'trg_workspace_meta_owner_key_fp_immutable';",
  )
  .unwrap()
  defer st.finalize()
  assert_eq(st.step(), SQLITE_ROW)
  let sql_text = st.col_text(0)
  assert_true(
    sql_text.contains(
      "WHEN NEW.owner_key_fingerprint <> OLD.owner_key_fingerprint",
    ),
  )
  assert_false(sql_text.contains("OLD.owner_key_fingerprint <> ''"))
  // Attempt to mutate bound fingerprint MUST be aborted by upgraded trigger
  assert_true(
    db1.db.exec(
      "UPDATE workspace_meta SET owner_key_fingerprint = 'forged' WHERE workspace_id = 'ws-r7-trig';",
    )
    is Err(_),
  )
}
