///|
/// Unified Dreamscape v0.3.0 Multi-Tenant Store (`DMT-010..013`, `DMT-016`,
/// `DMT-025..028`):
/// - Atomic `tenant bootstrap` with fault-injectable prep/pub boundaries,
///   idempotent retry, changed-origin refusal, and optional `--origin` staging
/// - Epoch-0 workspace genesis (valid empty KG + 64-hex K15 genesis anchor +
///   `k15_events.json` + `STAGE_NOT_CONFIGURED` when no origin is set)
/// - Atomic `kg ingest --hydrate` with `0400` read-only tmpfs projection,
///   digest parity, pre-publication rollback, and post-commit same-generation
///   SSD fallback
/// - Pinned tenant graph readers (10+ concurrent readers without writer lock,
///   per-tenant bytes/inodes/pinned-generation accounting, retired-generation
///   retention until release, independent 80% block & inode cutover)

///|
#derive(Eq, Debug)
pub(all) enum StageStatus {
  StageDisabled
  StageEnabled(String)
}

///|
pub fn StageStatus::label(self : StageStatus) -> String {
  match self {
    StageDisabled => "stage=disabled"
    StageEnabled(origin) => "stage=enabled:" + origin
  }
}

///|
/// Fault-injection hook exercising every preparation and publication boundary
/// of `tenant bootstrap` (`DMT-025`).
#derive(Eq, Debug)
pub(all) enum BootstrapFaultPoint {
  NoBootstrapFault
  FailAfterIntentRecord
  FailAfterMountVerify
  FailAfterAuthorityDbPrepare
  FailAfterKgGenesisPrepare
  FailAfterK15GenesisPrepare
  FailAfterStagePrepare
  FailBeforeRegistryPublish
  FailAfterRegistryCommitBeforeReturn
}

///|
/// Fault-injection hook exercising every preparation and publication boundary
/// of `kg ingest --hydrate` (`DMT-027`).
#derive(Eq, Debug)
pub(all) enum IngestFaultPoint {
  NoIngestFault
  FailDuringSsdPrepare
  FailDuringProjectionBuild
  FailDuringProjectionVerify
  FailBeforePublicationCommit
}

///|
#derive(Eq, Debug)
pub(all) struct BootstrapRequest {
  intent_id : String
  tenant_id : String
  workspace_id : String
  registered_uid : Int
  initial_holder_id : String
  initial_holder_spki_sha256 : String
  tenant_limits : @contracts.TenantLimits
  mount_slot : TenantMountRegistration?
  ssd_only : Bool
  origin_dir : String?
  now_utc_s : Int64
}

///|
/// Typed K15 workspace genesis anchor emitted at epoch 0 (`DMT-026`).
#derive(Eq, Debug)
pub(all) struct K15WorkspaceGenesis {
  instance_id_hex : String
  tenant_id : String
  workspace_id : String
  initial_holder_id : String
  initial_holder_spki_sha256 : String
  holder_epoch : Int64
  parent_hash : String
  bootstrap_request_digest_hex : String
  receipt_id : String
  created_utc_s : Int64
  durable_anchor_head_hash : String
}

///|
#derive(Eq, Debug)
pub(all) struct BootstrapResult {
  intent_id : String
  tenant_id : String
  workspace_id : String
  mount_path : String?
  mount_dev_id : Int64
  mount_mnt_id : Int64
  holder_id : String
  holder_spki_sha256 : String
  holder_epoch : Int64
  authority_generation : Int64
  kg_generation : Int64
  kg_graph_digest : String
  durable_anchor_head_hash : String
  stage_status : StageStatus
  receipt_id : String
  idempotent_replay : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceHandoffView {
  tenant_id : String
  workspace_id : String
  holder_id : String
  holder_spki_sha256 : String
  holder_epoch : Int64
  durable_anchor_head_hash : String
  stage_status : StageStatus
  kg_generation : Int64
  kg_graph_digest : String
  checkpoint_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceCheckpointReceipt {
  tenant_id : String
  workspace_id : String
  checkpoint_seq : Int64
  origin_dir : String
  file_count : Int
  manifest_digest_hex : String
  checkpoint_path : String
  receipt_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct KgGenerationRecord {
  tenant_id : String
  workspace_id : String
  generation : Int64
  graph_digest : String
  ssd_path : String
  ssd_sha256 : String
  ram_rel_path : String?
  ram_sha256 : String?
  size_bytes : Int64
  retired : Bool
  reclaimed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct KgIngestHydrateResult {
  tenant_id : String
  workspace_id : String
  generation : Int64
  graph_digest : String
  ssd_path : String
  ssd_sha256 : String
  ram_rel_path : String?
  ram_sha256 : String?
  projection_mode : Int
  storage_origin : @ramdisk.StorageOrigin
  fallback_reason : String
  size_bytes : Int64
  node_count : Int
  edge_count : Int
  receipt_id : String
}

///|
/// Active pinned read-only KG snapshot held by a single tenant leaf session
/// without holding the workspace writer lock (`DMT-028`).
///
/// Holds an active `BEGIN DEFERRED` read transaction on its own read-only
/// SQLite handle (zero idle prepared-statement slots consumed), opening a
/// transient `KgQuerySession(reuse_active_tx=true)` per query so 10..50+
/// concurrent pinned readers run cleanly within `DS_MAX_STMTS`.
pub struct PinnedKgReader {
  reader_id : String
  tenant_id : String
  workspace_id : String
  session_id : String
  quota_reservation_id : String
  generation : Int64
  graph_digest : String
  storage_origin : @ramdisk.StorageOrigin
  fallback_reason : String
  db : @ramdisk.SqlDb
  mut released : Bool
}

///|
pub fn PinnedKgReader::generation(self : PinnedKgReader) -> Int64 {
  self.generation
}

///|
pub fn PinnedKgReader::graph_digest(self : PinnedKgReader) -> String {
  self.graph_digest
}

///|
pub fn PinnedKgReader::storage_origin(
  self : PinnedKgReader,
) -> @ramdisk.StorageOrigin {
  self.storage_origin
}

///|
pub fn PinnedKgReader::fallback_reason(self : PinnedKgReader) -> String {
  self.fallback_reason
}

///|
pub fn PinnedKgReader::is_released(self : PinnedKgReader) -> Bool {
  self.released
}

///|
/// Runs a bounded neighborhood query on this reader's pinned committed KG generation.
pub fn PinnedKgReader::query_neighborhood(
  self : PinnedKgReader,
  start_id : String,
  max_hops? : Int64 = @ramdisk.DEFAULT_HOT_GRAPH_MAX_HOPS,
  max_visited? : Int64 = @ramdisk.DEFAULT_HOT_GRAPH_MAX_VISITED,
  max_edges? : Int64 = @ramdisk.DEFAULT_HOT_GRAPH_MAX_EDGES,
  max_results? : Int = @ramdisk.DEFAULT_HOT_GRAPH_MAX_RESULTS,
) -> Result[@ramdisk.KgNeighborhoodResult, TenantStoreError] {
  if self.released {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "READER_ALREADY_RELEASED",
        "cannot query a released pinned KG reader",
      ),
    )
  }
  let qsess = match
    @ramdisk.KgQuerySession::open(
      self.db,
      self.workspace_id,
      storage_origin=self.storage_origin,
      reuse_active_tx=true,
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer qsess.close()
  match
    qsess.query_neighborhood(
      start_id,
      self.generation,
      max_hops~,
      max_visited~,
      max_edges~,
      max_results~,
    ) {
    Err(e) => Err(ts_from_ramdisk_err(e))
    Ok(r) => Ok(r)
  }
}

///|
/// Runs a bounded typed-entity query on this reader's pinned committed KG generation.
pub fn PinnedKgReader::query_typed_entities(
  self : PinnedKgReader,
  class_id : String,
  max_results? : Int = @ramdisk.DEFAULT_HOT_GRAPH_MAX_RESULTS,
) -> Result[@ramdisk.KgTypedEntitiesResult, TenantStoreError] {
  if self.released {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "READER_ALREADY_RELEASED",
        "cannot query a released pinned KG reader",
      ),
    )
  }
  let qsess = match
    @ramdisk.KgQuerySession::open(
      self.db,
      self.workspace_id,
      storage_origin=self.storage_origin,
      reuse_active_tx=true,
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer qsess.close()
  match
    qsess.query_typed_entities(
      class_id,
      self.generation,
      max_results~,
    ) {
    Err(e) => Err(ts_from_ramdisk_err(e))
    Ok(r) => Ok(r)
  }
}

///|
/// Counts exact `(nodes, edges)` visible in this reader's pinned committed snapshot.
pub fn PinnedKgReader::count_nodes_and_edges(
  self : PinnedKgReader,
) -> Result[(Int64, Int64), TenantStoreError] {
  if self.released {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "READER_ALREADY_RELEASED",
        "cannot query a released pinned KG reader",
      ),
    )
  }
  let nodes = match
    self.db.prepare(
      "SELECT COUNT(*) FROM kg_nodes WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, self.workspace_id)
      let c = if st.step() == @ramdisk.SQLITE_ROW {
        st.col_int64(0)
      } else {
        0L
      }
      st.finalize()
      c
    }
  }
  let edges = match
    self.db.prepare(
      "SELECT COUNT(*) FROM kg_edges WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, self.workspace_id)
      let c = if st.step() == @ramdisk.SQLITE_ROW {
        st.col_int64(0)
      } else {
        0L
      }
      st.finalize()
      c
    }
  }
  Ok((nodes, edges))
}

///|
/// Multi-tenant Dreamscape store backed by one durable service control WAL,
/// per-tenant isolated SSD roots, registered per-tenant tmpfs mounts, dual
/// tenant+session quota ledger, cross-tenant read grant registry, and pinned
/// KG generation tracking.
pub struct TenantStore {
  state_dir : String
  instance_id_hex : String
  control_db : @ramdisk.SqlDb
  quotas : QuotaLedger
  grants : ReadGrantRegistry
  revoked_certs : Map[String, Bool]
  tenant_mounts : Map[String, TenantMountRegistration]
  tenant_uids : Map[String, Int]
  gen_pin_counts : Map[String, Int]
  gen_quota_res : Map[String, String]
  mut next_audit_seq : Int64
  mut next_reader_seq : Int64
}

///|
fn gen_key(tenant_id : String, workspace_id : String, gen : Int64) -> String {
  tenant_id + "/" + workspace_id + "@gen" + gen.to_string()
}

///|
pub fn TenantStore::open(
  state_dir : String,
  instance_id_hex : String,
  host_available_bytes? : Int64 = 16_000_000_000L,
  host_reserve_bytes? : Int64 = 1_000_000_000L,
) -> Result[TenantStore, TenantStoreError] {
  if state_dir.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_STATE_DIR",
        "state_dir must not be empty",
      ),
    )
  }
  match validate_hex64("instance_id_hex", instance_id_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let quotas = match QuotaLedger::new(host_available_bytes, host_reserve_bytes) {
    Err(e) => return Err(e)
    Ok(q) => q
  }
  match @ramdisk.mkdir_p(state_dir, mode=0o700) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let control_path = @ramdisk.path_join(state_dir, "control_wal.sqlite")
  let db = match @ramdisk.sql_open(control_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  match configure_durable_wal_db(db) {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  let schema_sql =
    #|CREATE TABLE IF NOT EXISTS tenants (
    #|  tenant_id TEXT PRIMARY KEY,
    #|  registered_uid INTEGER NOT NULL,
    #|  mount_path TEXT NOT NULL,
    #|  expected_dev_id INTEGER NOT NULL,
    #|  expected_mnt_id INTEGER NOT NULL,
    #|  expected_fs_magic INTEGER NOT NULL,
    #|  require_noswap INTEGER NOT NULL,
    #|  require_tmpfs INTEGER NOT NULL,
    #|  max_bytes INTEGER NOT NULL,
    #|  max_inodes INTEGER NOT NULL,
    #|  max_pinned_generations INTEGER NOT NULL,
    #|  max_lease_turns INTEGER NOT NULL,
    #|  max_lease_tokens INTEGER NOT NULL,
    #|  max_lease_ttl_ms INTEGER NOT NULL,
    #|  created_utc_s INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS workspaces (
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  authority_generation INTEGER NOT NULL,
    #|  kg_generation INTEGER NOT NULL,
    #|  kg_graph_digest TEXT NOT NULL,
    #|  kg_ssd_path TEXT NOT NULL,
    #|  kg_ssd_sha256 TEXT NOT NULL,
    #|  kg_ram_rel_path TEXT NOT NULL,
    #|  kg_ram_sha256 TEXT NOT NULL,
    #|  kg_size_bytes INTEGER NOT NULL,
    #|  holder_id TEXT NOT NULL,
    #|  holder_spki_sha256 TEXT NOT NULL,
    #|  holder_epoch INTEGER NOT NULL,
    #|  durable_anchor_head_hash TEXT NOT NULL,
    #|  stage_enabled INTEGER NOT NULL,
    #|  stage_origin_dir TEXT NOT NULL,
    #|  checkpoint_seq INTEGER NOT NULL,
    #|  ssd_only INTEGER NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  PRIMARY KEY (tenant_id, workspace_id)
    #|);
    #|CREATE TABLE IF NOT EXISTS bootstrap_intents (
    #|  intent_id TEXT PRIMARY KEY,
    #|  immutable_input_digest TEXT NOT NULL,
    #|  status TEXT NOT NULL,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  durable_anchor_head_hash TEXT NOT NULL,
    #|  stage_enabled INTEGER NOT NULL,
    #|  stage_origin_dir TEXT NOT NULL,
    #|  mount_path TEXT NOT NULL,
    #|  mount_dev_id INTEGER NOT NULL,
    #|  mount_mnt_id INTEGER NOT NULL,
    #|  holder_id TEXT NOT NULL,
    #|  holder_spki_sha256 TEXT NOT NULL,
    #|  kg_graph_digest TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS kg_generations (
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  generation INTEGER NOT NULL,
    #|  graph_digest TEXT NOT NULL,
    #|  ssd_path TEXT NOT NULL,
    #|  ssd_sha256 TEXT NOT NULL,
    #|  ram_rel_path TEXT NOT NULL,
    #|  ram_sha256 TEXT NOT NULL,
    #|  size_bytes INTEGER NOT NULL,
    #|  retired INTEGER NOT NULL,
    #|  reclaimed INTEGER NOT NULL,
    #|  PRIMARY KEY (tenant_id, workspace_id, generation)
    #|);
    #|CREATE TABLE IF NOT EXISTS audit_receipts (
    #|  receipt_id TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  sequence INTEGER NOT NULL,
    #|  trust_epoch INTEGER NOT NULL,
    #|  holder_epoch INTEGER NOT NULL,
    #|  revocation_epoch INTEGER NOT NULL,
    #|  action TEXT NOT NULL,
    #|  request_digest_hex TEXT NOT NULL,
    #|  outcome_code INTEGER NOT NULL
    #|);
  match db.exec(schema_sql) {
    Err(e) => {
      db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let store : TenantStore = {
    state_dir,
    instance_id_hex,
    control_db: db,
    quotas,
    grants: ReadGrantRegistry::new(instance_id_hex),
    revoked_certs: Map([]),
    tenant_mounts: Map([]),
    tenant_uids: Map([]),
    gen_pin_counts: Map([]),
    gen_quota_res: Map([]),
    next_audit_seq: 1L,
    next_reader_seq: 1L,
  }
  // Reconcile registered tenants & audit sequence from control WAL on open/restart.
  match store.reload_from_control_wal() {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => Ok(store)
  }
}

///|
pub fn TenantStore::close(self : TenantStore) -> Unit {
  self.control_db.close()
}

///|
pub fn TenantStore::quota_ledger(self : TenantStore) -> QuotaLedger {
  self.quotas
}

///|
pub fn TenantStore::grant_registry(self : TenantStore) -> ReadGrantRegistry {
  self.grants
}

///|
pub fn TenantStore::revoke_cert(
  self : TenantStore,
  cert_der_sha256 : String,
) -> Unit {
  self.revoked_certs.set(cert_der_sha256, true)
  self.grants.revoke_issuer(cert_der_sha256)
}

///|
pub fn TenantStore::tenant_mount_of(
  self : TenantStore,
  tenant_id : String,
) -> TenantMountRegistration? {
  self.tenant_mounts.get(tenant_id)
}

///|
pub fn TenantStore::tenant_uid_of(
  self : TenantStore,
  tenant_id : String,
) -> Int? {
  self.tenant_uids.get(tenant_id)
}

///|
pub fn TenantStore::pinned_reader_count_for(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
  generation : Int64,
) -> Int {
  match self.gen_pin_counts.get(gen_key(tenant_id, workspace_id, generation)) {
    Some(n) => n
    None => 0
  }
}

///|
fn TenantStore::reload_from_control_wal(
  self : TenantStore,
) -> Result[Unit, TenantStoreError] {
  match
    self.control_db.prepare(
      "SELECT tenant_id, registered_uid, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, max_bytes, max_inodes, max_pinned_generations, max_lease_turns, max_lease_tokens, max_lease_ttl_ms FROM tenants;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      while st.step() == @ramdisk.SQLITE_ROW {
        let tid = st.col_text(0)
        let uid = st.col_int64(1).to_int()
        let mpath = st.col_text(2)
        let limits : @contracts.TenantLimits = {
          max_bytes: st.col_int64(8),
          max_inodes: st.col_int64(9),
          max_pinned_generations: st.col_int64(10).to_int(),
          max_lease_turns: st.col_int64(11).to_int(),
          max_lease_tokens: st.col_int64(12),
          max_lease_ttl_ms: st.col_int64(13),
        }
        self.tenant_uids.set(tid, uid)
        match self.quotas.register_tenant(tid, limits) {
          Err(e) => {
            st.finalize()
            return Err(e)
          }
          Ok(_) => ()
        }
        if mpath.length() > 0 {
          self.tenant_mounts.set(tid, {
            tenant_id: tid,
            mount_path: mpath,
            expected_dev_id: st.col_int64(3),
            expected_mnt_id: st.col_int64(4),
            expected_fs_magic: st.col_int64(5),
            require_noswap: st.col_int64(6) != 0L,
            require_tmpfs: st.col_int64(7) != 0L,
            registered_uid: uid,
            max_bytes: limits.max_bytes,
            max_inodes: limits.max_inodes,
          })
        }
      }
      st.finalize()
    }
  }
  match
    self.control_db.prepare(
      "SELECT COALESCE(MAX(sequence), 0) FROM audit_receipts;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      if st.step() == @ramdisk.SQLITE_ROW {
        self.next_audit_seq = st.col_int64(0) + 1L
      }
      st.finalize()
    }
  }
  Ok(())
}

///|
/// Computes canonical SHA-256 over immutable bootstrap inputs so idempotent
/// retries succeed and changed-origin retries are strictly refused (`DMT-025`).
pub fn compute_bootstrap_input_digest(req : BootstrapRequest) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.bootstrap.v1\n")
  write_lp(sb, "tenant_id", req.tenant_id)
  write_lp(sb, "workspace_id", req.workspace_id)
  write_lp(sb, "registered_uid", req.registered_uid.to_string())
  write_lp(sb, "initial_holder_id", req.initial_holder_id)
  write_lp(sb, "initial_holder_spki_sha256", req.initial_holder_spki_sha256)
  write_lp(sb, "ssd_only", if req.ssd_only { "1" } else { "0" })
  let mpath = match req.mount_slot {
    Some(m) => m.mount_path
    None => ""
  }
  write_lp(sb, "mount_path", mpath)
  let orig = match req.origin_dir {
    Some(o) => o
    None => ""
  }
  write_lp(sb, "origin_dir", orig)
  @ramdisk.sha256_hex(sb.to_string())
}

///|
/// Computes the canonical 64-hex SHA-256 `durable_anchor_head_hash` for an
/// epoch-0 K15 workspace genesis entry (`DMT-026`).
pub fn compute_k15_genesis_anchor_hash(
  instance_id_hex : String,
  tenant_id : String,
  workspace_id : String,
  initial_holder_id : String,
  initial_holder_spki_sha256 : String,
  bootstrap_request_digest_hex : String,
  receipt_id : String,
  created_utc_s : Int64,
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.k15.genesis.v1\n")
  write_lp(sb, "instance_id_hex", instance_id_hex)
  write_lp(sb, "tenant_id", tenant_id)
  write_lp(sb, "workspace_id", workspace_id)
  write_lp(sb, "initial_holder_id", initial_holder_id)
  write_lp(sb, "initial_holder_spki_sha256", initial_holder_spki_sha256)
  write_lp(sb, "holder_epoch", "0")
  write_lp(sb, "parent_hash", K15_REPLAY_START_SENTINEL)
  write_lp(sb, "bootstrap_request_digest_hex", bootstrap_request_digest_hex)
  write_lp(sb, "receipt_id", receipt_id)
  write_lp(sb, "created_utc_s", created_utc_s.to_string())
  @ramdisk.sha256_hex(sb.to_string())
}

///|
fn render_k15_genesis_json(gen : K15WorkspaceGenesis) -> String {
  let ev = @ramdisk.json_kv_obj([
    ("seq", "0"),
    ("kind", @ramdisk.json_quote("workspace_genesis")),
    ("instance_id_hex", @ramdisk.json_quote(gen.instance_id_hex)),
    ("tenant_id", @ramdisk.json_quote(gen.tenant_id)),
    ("workspace_id", @ramdisk.json_quote(gen.workspace_id)),
    ("initial_holder_id", @ramdisk.json_quote(gen.initial_holder_id)),
    (
      "initial_holder_spki_sha256",
      @ramdisk.json_quote(gen.initial_holder_spki_sha256),
    ),
    ("holder_epoch", gen.holder_epoch.to_string()),
    ("parent_hash", @ramdisk.json_quote(gen.parent_hash)),
    (
      "bootstrap_request_digest_hex",
      @ramdisk.json_quote(gen.bootstrap_request_digest_hex),
    ),
    ("receipt_id", @ramdisk.json_quote(gen.receipt_id)),
    ("created_utc_s", gen.created_utc_s.to_string()),
    (
      "durable_anchor_head_hash",
      @ramdisk.json_quote(gen.durable_anchor_head_hash),
    ),
  ])
  @ramdisk.json_kv_obj([
    ("schema_version", "1"),
    ("workspace_id", @ramdisk.json_quote(gen.workspace_id)),
    ("holder_epoch", "0"),
    (
      "durable_anchor_head_hash",
      @ramdisk.json_quote(gen.durable_anchor_head_hash),
    ),
    ("events", "[" + ev + "]"),
  ])
}

///|
/// Converts a temporary WAL build database into a standalone rollback-journal
/// SQLite snapshot (`journal_mode=DELETE`, header bytes 18/19 = 1) required by
/// `sql_open_readonly_at_dirfd` (`sqlite3_deserialize`) for sealed `0400` projections.
fn export_standalone_rollback_snapshot(
  work_db : @ramdisk.SqlDb,
  dst_path : String,
) -> Result[Unit, TenantStoreError] {
  match work_db.exec("PRAGMA wal_checkpoint(TRUNCATE);") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match work_db.exec("PRAGMA journal_mode = DELETE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match @ramdisk.kg_export_portable_snapshot(work_db, dst_path) {
    Err(e) => Err(ts_from_ramdisk_err(e))
    Ok(_) => Ok(())
  }
}

///|
/// Creates a valid empty KG database (`generation=0`, canonical empty
/// `graph_digest`) exported as a self-contained portable snapshot (`DMT-026`).
fn prepare_empty_kg_gen0(
  workspace_id : String,
  dst_portable_path : String,
) -> Result[(String, String, Int64), TenantStoreError] {
  let work_path = dst_portable_path +
    ".work." +
    @ramdisk.clock_monotonic_ns().to_string()
  let db = match @ramdisk.sql_open(work_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  let cleanup = fn() {
    db.close()
    ignore(@ramdisk.remove_file(work_path))
    ignore(@ramdisk.remove_file(work_path + "-wal"))
    ignore(@ramdisk.remove_file(work_path + "-shm"))
  }
  match @ramdisk.kg_init_schema(db, mode=@ramdisk.SsdAuthoritative) {
    Err(e) => {
      cleanup()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let empty_digest = match @ramdisk.compute_graph_digest(db, workspace_id) {
    Err(e) => {
      cleanup()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(d) => d
  }
  match
    db.prepare(
      "INSERT OR REPLACE INTO kg_meta(workspace_id, generation, graph_digest, ontology_version, ranking_profile) VALUES (?1, 0, ?2, 1, 'default');",
    ) {
    Err(e) => {
      cleanup()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let _ = st.bind_text(1, workspace_id)
      let _ = st.bind_text(2, empty_digest)
      let res = exec_stmt_done(db, st, "seed empty kg_meta gen0")
      st.finalize()
      match res {
        Err(e) => {
          cleanup()
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match export_standalone_rollback_snapshot(db, dst_portable_path) {
    Err(e) => {
      cleanup()
      return Err(e)
    }
    Ok(_) => ()
  }
  cleanup()
  let file_sha = match @ramdisk.sha256_file_hex(dst_portable_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(h) => h
  }
  let sz = @ramdisk.file_size(dst_portable_path)
  Ok((empty_digest, file_sha, sz))
}

///|
fn TenantStore::lookup_workspace_exists(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
) -> Result[Bool, TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT 1 FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  let _ = st.bind_text(1, tenant_id)
  let _ = st.bind_text(2, workspace_id)
  Ok(st.step() == @ramdisk.SQLITE_ROW)
}

///|
/// Lists all visibly committed tenant IDs (`DMT-025` visibility oracle).
pub fn TenantStore::list_visible_tenants(
  self : TenantStore,
) -> Result[Array[String], TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT tenant_id FROM tenants ORDER BY tenant_id ASC;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  let out : Array[String] = []
  while st.step() == @ramdisk.SQLITE_ROW {
    out.push(st.col_text(0))
  }
  Ok(out)
}

///|
/// Lists all visibly committed workspace IDs for a tenant (`DMT-025` visibility oracle).
pub fn TenantStore::list_visible_workspaces(
  self : TenantStore,
  tenant_id : String,
) -> Result[Array[String], TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT workspace_id FROM workspaces WHERE tenant_id = ?1 ORDER BY workspace_id ASC;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  let _ = st.bind_text(1, tenant_id)
  let out : Array[String] = []
  while st.step() == @ramdisk.SQLITE_ROW {
    out.push(st.col_text(0))
  }
  Ok(out)
}

///|
/// Atomically bootstraps a tenant and workspace (`DMT-025`, `DMT-026`):
/// prepares private SSD authority DB, empty KG generation 0, typed epoch-0
/// K15 genesis anchor (`durable_anchor_head_hash` + `k15_events.json`),
/// verified mount registration (or `--ssd-only`), and optional `--origin`
/// staging, then publishes everything in ONE control-WAL transaction.
pub fn TenantStore::bootstrap_tenant_workspace(
  self : TenantStore,
  caller : CallerIdentity,
  req : BootstrapRequest,
  fault_point? : BootstrapFaultPoint = NoBootstrapFault,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[BootstrapResult, TenantStoreError] {
  // 1. Input & authorization checks before any state mutation.
  match validate_scoped_id("intent_id", req.intent_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("tenant_id", req.tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("workspace_id", req.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("initial_holder_id", req.initial_holder_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    validate_hex64("initial_holder_spki_sha256", req.initial_holder_spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_tenant_limits(req.tenant_limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Provisioning principal requires `CAP_TENANT_BOOTSTRAP` and valid cert window.
  let now_ms = req.now_utc_s * 1000L
  let allow_master_or_tenant = match caller.scope.role {
    @contracts.MasterCa | @contracts.TeamCa => true
    _ => caller.scope.tenant_id == req.tenant_id
  }
  if !allow_master_or_tenant {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CROSS_TENANT_DENIED",
        "provisioning certificate cannot bootstrap another tenant",
      ),
    )
  }
  if self.revoked_certs.get(caller.cert_der_sha256) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_REVOKED",
        "provisioning certificate is revoked",
      ),
    )
  }
  if !@ramdisk.constant_time_eq_str(
      caller.scope.instance_id_hex,
      self.instance_id_hex,
    ) ||
    now_ms < caller.scope.not_before_ms ||
    now_ms >= caller.scope.not_after_ms ||
    (caller.scope.capability_mask & @contracts.CAP_TENANT_BOOTSTRAP) !=
    @contracts.CAP_TENANT_BOOTSTRAP {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "BOOTSTRAP_UNAUTHORIZED",
        "caller lacks valid CAP_TENANT_BOOTSTRAP authority",
      ),
    )
  }

  let input_digest = compute_bootstrap_input_digest(req)

  // 2. Check idempotent retry or conflicting changed-origin repeat (`DMT-025`).
  match
    self.control_db.prepare(
      "SELECT immutable_input_digest, status, tenant_id, workspace_id, receipt_id, durable_anchor_head_hash, stage_enabled, stage_origin_dir, mount_path, mount_dev_id, mount_mnt_id, holder_id, holder_spki_sha256, kg_graph_digest FROM bootstrap_intents WHERE intent_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, req.intent_id)
      if st.step() == @ramdisk.SQLITE_ROW {
        let prev_digest = st.col_text(0)
        let status = st.col_text(1)
        let prev_tid = st.col_text(2)
        let prev_ws = st.col_text(3)
        let prev_rcpt = st.col_text(4)
        let prev_anchor = st.col_text(5)
        let prev_stage_en = st.col_int64(6) != 0L
        let prev_orig = st.col_text(7)
        let prev_mpath = st.col_text(8)
        let prev_dev = st.col_int64(9)
        let prev_mnt = st.col_int64(10)
        let prev_holder = st.col_text(11)
        let prev_spki = st.col_text(12)
        let prev_kg_dig = st.col_text(13)
        st.finalize()
        if !@ramdisk.constant_time_eq_str(prev_digest, input_digest) {
          return Err(
            ts_err(
              @contracts.InvalidInput,
              "BOOTSTRAP_ORIGIN_MISMATCH",
              "retry with intent_id '" +
              req.intent_id +
              "' changed immutable bootstrap inputs (origin/holder/mount)",
            ),
          )
        }
        if status == "committed" {
          return Ok({
            intent_id: req.intent_id,
            tenant_id: prev_tid,
            workspace_id: prev_ws,
            mount_path: if prev_mpath.length() > 0 {
              Some(prev_mpath)
            } else {
              None
            },
            mount_dev_id: prev_dev,
            mount_mnt_id: prev_mnt,
            holder_id: prev_holder,
            holder_spki_sha256: prev_spki,
            holder_epoch: 0L,
            authority_generation: 0L,
            kg_generation: 0L,
            kg_graph_digest: prev_kg_dig,
            durable_anchor_head_hash: prev_anchor,
            stage_status: if prev_stage_en {
              StageEnabled(prev_orig)
            } else {
              StageDisabled
            },
            receipt_id: prev_rcpt,
            idempotent_replay: true,
          })
        }
      } else {
        st.finalize()
      }
    }
  }

  // Refuse re-provisioning an already committed workspace under a different intent.
  match self.lookup_workspace_exists(req.tenant_id, req.workspace_id) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "BOOTSTRAP_ORIGIN_MISMATCH",
          "workspace '" +
          req.workspace_id +
          "' already provisioned under tenant '" +
          req.tenant_id +
          "'; refusing repeat provisioning",
        ),
      )
    Ok(false) => ()
  }

  // Acquire exclusive provisioning lock.
  let lock_path = @ramdisk.path_join(self.state_dir, ".bootstrap.lock")
  let lock_fd = match @ramdisk.flock_acquire(lock_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(fd) => fd
  }
  defer ignore(@ramdisk.flock_release(lock_fd))

  // Record pending intent before side effects.
  match
    self.control_db.prepare(
      "INSERT OR REPLACE INTO bootstrap_intents(intent_id, immutable_input_digest, status, tenant_id, workspace_id, receipt_id, durable_anchor_head_hash, stage_enabled, stage_origin_dir, mount_path, mount_dev_id, mount_mnt_id, holder_id, holder_spki_sha256, kg_graph_digest) VALUES (?1, ?2, 'pending', ?3, ?4, '', '', 0, '', '', 0, 0, ?5, ?6, '');",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, req.intent_id)
      let _ = st.bind_text(2, input_digest)
      let _ = st.bind_text(3, req.tenant_id)
      let _ = st.bind_text(4, req.workspace_id)
      let _ = st.bind_text(5, req.initial_holder_id)
      let _ = st.bind_text(6, req.initial_holder_spki_sha256)
      let res = exec_stmt_done(self.control_db, st, "record pending bootstrap intent")
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  if fault_point == FailAfterIntentRecord {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after bootstrap intent record",
      ),
    )
  }

  // 3. Verify provisioned mount slot unless `--ssd-only`.
  let (verified_mount_opt, mount_dev_id, mount_mnt_id) : (
    TenantMountRegistration?,
    Int64,
    Int64,
  ) = if req.ssd_only {
    (None, 0L, 0L)
  } else {
    match req.mount_slot {
      None =>
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "NO_PROVISIONED_MOUNT_SLOT",
            "tenant bootstrap requires a provisioned tmpfs slot unless ssd_only=true",
          ),
        )
      Some(slot) => {
        if slot.tenant_id != req.tenant_id {
          return Err(
            ts_err(
              @contracts.AuthorizationDenied,
              "CROSS_TENANT_DENIED",
              "mount slot belongs to a different tenant",
            ),
          )
        }
        let snap = match verify_tenant_mount(slot, probe=mount_probe) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        let pinned_reg : TenantMountRegistration = {
          ..slot,
          expected_dev_id: snap.dev_id,
          expected_mnt_id: snap.mnt_id,
          expected_fs_magic: snap.fs_magic,
          registered_uid: req.registered_uid,
        }
        (Some(pinned_reg), snap.dev_id, snap.mnt_id)
      }
    }
  }
  if fault_point == FailAfterMountVerify {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after mount slot verification",
      ),
    )
  }

  // 4. Prepare private staging bundle (ZERO visible state before commit!).
  let stage_root = @ramdisk.path_join(
    @ramdisk.path_join(self.state_dir, ".staging"),
    "bootstrap_" + req.intent_id + "_" + @ramdisk.clock_monotonic_ns().to_string(),
  )
  match @ramdisk.mkdir_p(stage_root, mode=0o700) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let staged_auth_path = @ramdisk.path_join(stage_root, "authority.sqlite")
  match init_workspace_authority_db(staged_auth_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if fault_point == FailAfterAuthorityDbPrepare {
    ignore(@ramdisk.remove_file(staged_auth_path))
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after authority DB prepare",
      ),
    )
  }

  // Prepare empty KG generation 0 (`DMT-026`).
  let staged_kg_path = @ramdisk.path_join(stage_root, "kg_gen0.sqlite")
  let (kg_digest, kg_ssd_sha, kg_size) = match
    prepare_empty_kg_gen0(req.workspace_id, staged_kg_path) {
    Err(e) => return Err(e)
    Ok(triple) => triple
  }
  if fault_point == FailAfterKgGenesisPrepare {
    ignore(@ramdisk.remove_file(staged_kg_path))
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after KG gen0 prepare",
      ),
    )
  }

  // Prepare K15 epoch-0 genesis entry and `k15_events.json` (`DMT-026`).
  let receipt_id = "rcpt_bs_" +
    @ramdisk.sha256_hex(req.intent_id + ":" + input_digest)
  let anchor_hash = compute_k15_genesis_anchor_hash(
    self.instance_id_hex,
    req.tenant_id,
    req.workspace_id,
    req.initial_holder_id,
    req.initial_holder_spki_sha256,
    input_digest,
    receipt_id,
    req.now_utc_s,
  )
  let k15_genesis : K15WorkspaceGenesis = {
    instance_id_hex: self.instance_id_hex,
    tenant_id: req.tenant_id,
    workspace_id: req.workspace_id,
    initial_holder_id: req.initial_holder_id,
    initial_holder_spki_sha256: req.initial_holder_spki_sha256,
    holder_epoch: 0L,
    parent_hash: K15_REPLAY_START_SENTINEL,
    bootstrap_request_digest_hex: input_digest,
    receipt_id,
    created_utc_s: req.now_utc_s,
    durable_anchor_head_hash: anchor_hash,
  }
  let staged_k15_path = @ramdisk.path_join(stage_root, "k15_events.json")
  match
    @ramdisk.write_file_atomic(
      staged_k15_path,
      render_k15_genesis_json(k15_genesis),
      mode=0o600,
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  if fault_point == FailAfterK15GenesisPrepare {
    ignore(@ramdisk.remove_file(staged_k15_path))
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after K15 genesis prepare",
      ),
    )
  }

  // Prepare optional `--origin` staging registration (`DMT-025`, `DMT-026`).
  let (stage_status, staged_reg_json) : (StageStatus, String?) = match
    req.origin_dir {
    None => (StageDisabled, None)
    Some(origin) => {
      if @ramdisk.is_symlink(origin) || !@ramdisk.is_dir(origin) {
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "INVALID_STAGE_ORIGIN",
            "staging origin must be an existing non-symlink directory: " + origin,
          ),
        )
      }
      let manifest = match @ramdisk.scan_directory_manifest(origin) {
        Err(e) => return Err(ts_from_ramdisk_err(e))
        Ok(m) => m
      }
      let reg_json = @ramdisk.json_kv_obj([
        ("tenant_id", @ramdisk.json_quote(req.tenant_id)),
        ("workspace_id", @ramdisk.json_quote(req.workspace_id)),
        ("origin_dir", @ramdisk.json_quote(origin)),
        ("file_count", manifest.entries.length().to_string()),
        ("manifest_digest", @ramdisk.json_quote(manifest.manifest_digest)),
        ("registered_utc_s", req.now_utc_s.to_string()),
      ])
      (StageEnabled(origin), Some(reg_json))
    }
  }
  if fault_point == FailAfterStagePrepare {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after optional stage prepare",
      ),
    )
  }

  // Hydrate empty KG gen0 to tmpfs as `0400` read-only file if not ssd_only.
  let (ram_rel_opt, ram_sha_opt) : (String?, String?) = match verified_mount_opt {
    None => (None, None)
    Some(mreg) => {
      let ctx_rel = match
        tenant_mount_context_rel(req.tenant_id, req.workspace_id) {
        Err(e) => return Err(e)
        Ok(r) => r
      }
      let (dir, _snap) = match open_verified_tenant_mount(mreg, probe=mount_probe) {
        Err(e) => return Err(e)
        Ok(p) => p
      }
      defer dir.close()
      match ensure_mount_rel_dirs(dir, ctx_rel, mode=0o700) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let kg_bytes = match
        @ramdisk.read_file_confined(
          stage_root,
          "kg_gen0.sqlite",
          max_bytes=MAX_TENANT_PROJECTION_BYTES,
        ) {
        Err(e) => return Err(ts_from_ramdisk_err(e))
        Ok(b) => b
      }
      let ram_rel = ctx_rel + "/kg_gen0.sqlite"
      let tmp_rel = ram_rel + ".tmp." + @ramdisk.clock_monotonic_ns().to_string()
      match dir.write_file(tmp_rel, kg_bytes, mode=0o600) {
        Err(e) => return Err(ts_from_ramdisk_err(e))
        Ok(_) => ()
      }
      match dir.chmod_fsync(tmp_rel, PROJECTION_FILE_MODE) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => ()
      }
      match dir.rename(tmp_rel, ram_rel) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => (Some(ram_rel), Some(kg_ssd_sha))
      }
    }
  }

  if fault_point == FailBeforeRegistryPublish {
    // Clean up pending tmpfs gen0 file; ZERO visible workspace published!
    match (verified_mount_opt, ram_rel_opt) {
      (Some(mreg), Some(rrel)) =>
        match open_verified_tenant_mount(mreg, probe=mount_probe) {
          Ok((dir, _)) => {
            ignore(dir.unlink(rrel, ignore_missing=true))
            dir.close()
          }
          Err(_) => ()
        }
      _ => ()
    }
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault immediately before atomic registry publication",
      ),
    )
  }

  // 5. Move verified SSD artifacts into private workspace directory and fsync.
  let ws_dir = match
    workspace_ssd_dir(self.state_dir, req.tenant_id, req.workspace_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  match @ramdisk.mkdir_p(ws_dir, mode=0o700) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let final_auth_path = @ramdisk.path_join(ws_dir, "authority.sqlite")
  let final_kg_path = @ramdisk.path_join(ws_dir, "kg_gen0.sqlite")
  let final_k15_path = @ramdisk.path_join(ws_dir, "k15_events.json")
  match @ramdisk.atomic_rename(staged_auth_path, final_auth_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match @ramdisk.atomic_rename(staged_kg_path, final_kg_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match @ramdisk.atomic_rename(staged_k15_path, final_k15_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match staged_reg_json {
    Some(reg_json) => {
      let staged_dir = @ramdisk.path_join(ws_dir, "staged")
      match @ramdisk.mkdir_p(staged_dir, mode=0o700) {
        Err(e) => return Err(ts_from_ramdisk_err(e))
        Ok(_) => ()
      }
      let reg_path = @ramdisk.path_join(staged_dir, req.workspace_id + ".reg")
      match @ramdisk.write_file_atomic(reg_path, reg_json, mode=0o600) {
        Err(e) => return Err(ts_from_ramdisk_err(e))
        Ok(_) => ()
      }
    }
    None => ()
  }
  ignore(@ramdisk.fsync_path(ws_dir))

  // 6. ONE atomic control-WAL SQLite transaction publishing tenant + workspace + gen0 + receipt!
  let (mpath_s, mdev, mmnt, mmagic, mnoswap, mtmpfs) = match verified_mount_opt {
    Some(m) =>
      (
        m.mount_path,
        m.expected_dev_id,
        m.expected_mnt_id,
        m.expected_fs_magic,
        if m.require_noswap { 1L } else { 0L },
        if m.require_tmpfs { 1L } else { 0L },
      )
    None => ("", 0L, 0L, 0L, 0L, 0L)
  }
  let (st_en_i, st_orig_s) = match stage_status {
    StageDisabled => (0L, "")
    StageEnabled(o) => (1L, o)
  }
  let ram_rel_s = match ram_rel_opt {
    Some(r) => r
    None => ""
  }
  let ram_sha_s = match ram_sha_opt {
    Some(h) => h
    None => ""
  }
  let audit_seq = self.next_audit_seq

  match self.control_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let rb_err = fn(e : TenantStoreError) -> Result[BootstrapResult, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    Err(e)
  }
  match
    self.control_db.prepare(
      "INSERT OR IGNORE INTO tenants(tenant_id, registered_uid, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, max_bytes, max_inodes, max_pinned_generations, max_lease_turns, max_lease_tokens, max_lease_ttl_ms, created_utc_s) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, req.tenant_id)
      let _ = st.bind_int64(2, req.registered_uid.to_int64())
      let _ = st.bind_text(3, mpath_s)
      let _ = st.bind_int64(4, mdev)
      let _ = st.bind_int64(5, mmnt)
      let _ = st.bind_int64(6, mmagic)
      let _ = st.bind_int64(7, mnoswap)
      let _ = st.bind_int64(8, mtmpfs)
      let _ = st.bind_int64(9, req.tenant_limits.max_bytes)
      let _ = st.bind_int64(10, req.tenant_limits.max_inodes)
      let _ = st.bind_int64(
        11,
        req.tenant_limits.max_pinned_generations.to_int64(),
      )
      let _ = st.bind_int64(12, req.tenant_limits.max_lease_turns.to_int64())
      let _ = st.bind_int64(13, req.tenant_limits.max_lease_tokens)
      let _ = st.bind_int64(14, req.tenant_limits.max_lease_ttl_ms)
      let _ = st.bind_int64(15, req.now_utc_s)
      let res = exec_stmt_done(self.control_db, st, "insert tenant")
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO workspaces(tenant_id, workspace_id, authority_generation, kg_generation, kg_graph_digest, kg_ssd_path, kg_ssd_sha256, kg_ram_rel_path, kg_ram_sha256, kg_size_bytes, holder_id, holder_spki_sha256, holder_epoch, durable_anchor_head_hash, stage_enabled, stage_origin_dir, checkpoint_seq, ssd_only, receipt_id) VALUES (?1, ?2, 0, 0, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, 0, ?11, ?12, ?13, 0, ?14, ?15);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, req.tenant_id)
      let _ = st.bind_text(2, req.workspace_id)
      let _ = st.bind_text(3, kg_digest)
      let _ = st.bind_text(4, final_kg_path)
      let _ = st.bind_text(5, kg_ssd_sha)
      let _ = st.bind_text(6, ram_rel_s)
      let _ = st.bind_text(7, ram_sha_s)
      let _ = st.bind_int64(8, kg_size)
      let _ = st.bind_text(9, req.initial_holder_id)
      let _ = st.bind_text(10, req.initial_holder_spki_sha256)
      let _ = st.bind_text(11, anchor_hash)
      let _ = st.bind_int64(12, st_en_i)
      let _ = st.bind_text(13, st_orig_s)
      let _ = st.bind_int64(14, if req.ssd_only { 1L } else { 0L })
      let _ = st.bind_text(15, receipt_id)
      let res = exec_stmt_done(self.control_db, st, "insert workspace")
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO kg_generations(tenant_id, workspace_id, generation, graph_digest, ssd_path, ssd_sha256, ram_rel_path, ram_sha256, size_bytes, retired, reclaimed) VALUES (?1, ?2, 0, ?3, ?4, ?5, ?6, ?7, ?8, 0, 0);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, req.tenant_id)
      let _ = st.bind_text(2, req.workspace_id)
      let _ = st.bind_text(3, kg_digest)
      let _ = st.bind_text(4, final_kg_path)
      let _ = st.bind_text(5, kg_ssd_sha)
      let _ = st.bind_text(6, ram_rel_s)
      let _ = st.bind_text(7, ram_sha_s)
      let _ = st.bind_int64(8, kg_size)
      let res = exec_stmt_done(self.control_db, st, "insert kg_gen0")
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "UPDATE bootstrap_intents SET status = 'committed', receipt_id = ?1, durable_anchor_head_hash = ?2, stage_enabled = ?3, stage_origin_dir = ?4, mount_path = ?5, mount_dev_id = ?6, mount_mnt_id = ?7, kg_graph_digest = ?8 WHERE intent_id = ?9;",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, receipt_id)
      let _ = st.bind_text(2, anchor_hash)
      let _ = st.bind_int64(3, st_en_i)
      let _ = st.bind_text(4, st_orig_s)
      let _ = st.bind_text(5, mpath_s)
      let _ = st.bind_int64(6, mount_dev_id)
      let _ = st.bind_int64(7, mount_mnt_id)
      let _ = st.bind_text(8, kg_digest)
      let _ = st.bind_text(9, req.intent_id)
      let res = exec_stmt_done(self.control_db, st, "commit bootstrap_intent")
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, 0, 0, 'tenant:bootstrap', ?5, 0);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, receipt_id)
      let _ = st.bind_text(2, req.tenant_id)
      let _ = st.bind_text(3, req.workspace_id)
      let _ = st.bind_int64(4, audit_seq)
      let _ = st.bind_text(5, input_digest)
      let res = exec_stmt_done(self.control_db, st, "insert bootstrap receipt")
      st.finalize()
      match res {
        Err(e) => return rb_err(e)
        Ok(_) => ()
      }
    }
  }
  match self.control_db.exec("COMMIT;") {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }

  // Update in-memory registries after durable commit.
  self.next_audit_seq = audit_seq + 1L
  self.tenant_uids.set(req.tenant_id, req.registered_uid)
  ignore(self.quotas.register_tenant(req.tenant_id, req.tenant_limits))
  match verified_mount_opt {
    Some(m) => self.tenant_mounts.set(req.tenant_id, m)
    None => ()
  }
  // Reserve gen0 storage in tenant quota ledger.
  let gen0_res_id = "kg_gen:" + gen_key(req.tenant_id, req.workspace_id, 0L)
  match
    self.quotas.reserve(req.tenant_id, "bootstrap:" + req.intent_id, gen0_res_id, {
      bytes: kg_size,
      inodes: 1L,
      pinned_generations: 0,
      graph_nodes: 0L,
      retrieval_records: 0L,
    }) {
    Ok(_) => self.gen_quota_res.set(gen_key(req.tenant_id, req.workspace_id, 0L), gen0_res_id)
    Err(_) => ()
  }

  if fault_point == FailAfterRegistryCommitBeforeReturn {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_AFTER_COMMIT",
        "simulated crash after durable commit before reply; retry with same intent_id",
      ),
    )
  }

  Ok({
    intent_id: req.intent_id,
    tenant_id: req.tenant_id,
    workspace_id: req.workspace_id,
    mount_path: if mpath_s.length() > 0 { Some(mpath_s) } else { None },
    mount_dev_id,
    mount_mnt_id,
    holder_id: req.initial_holder_id,
    holder_spki_sha256: req.initial_holder_spki_sha256,
    holder_epoch: 0L,
    authority_generation: 0L,
    kg_generation: 0L,
    kg_graph_digest: kg_digest,
    durable_anchor_head_hash: anchor_hash,
    stage_status,
    receipt_id,
    idempotent_replay: false,
  })
}

///|
/// Queries a workspace's committed handoff and genesis state (`DMT-026`):
/// returns the initial holder at epoch 0 and verified 64-hex genesis anchor
/// immediately after bootstrap without requiring any ingest or synthetic event.
pub fn TenantStore::query_handoff(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  now_ms : Int64,
) -> Result[WorkspaceHandoffView, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      tenant_id,
      Some(workspace_id),
      self.tenant_uids.get(tenant_id),
      @contracts.CAP_HANDOFF,
      now_ms,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let st = match
    self.control_db.prepare(
      "SELECT holder_id, holder_spki_sha256, holder_epoch, durable_anchor_head_hash, stage_enabled, stage_origin_dir, kg_generation, kg_graph_digest, checkpoint_seq FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  let _ = st.bind_text(1, tenant_id)
  let _ = st.bind_text(2, workspace_id)
  if st.step() != @ramdisk.SQLITE_ROW {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "WORKSPACE_NOT_FOUND",
        "workspace not found: " + tenant_id + "/" + workspace_id,
      ),
    )
  }
  let stage_en = st.col_int64(4) != 0L
  let stage_orig = st.col_text(5)
  Ok({
    tenant_id,
    workspace_id,
    holder_id: st.col_text(0),
    holder_spki_sha256: st.col_text(1),
    holder_epoch: st.col_int64(2),
    durable_anchor_head_hash: st.col_text(3),
    stage_status: if stage_en {
      StageEnabled(stage_orig)
    } else {
      StageDisabled
    },
    kg_generation: st.col_int64(6),
    kg_graph_digest: st.col_text(7),
    checkpoint_seq: st.col_int64(8),
  })
}

///|
/// Executes a workspace checkpoint (`DMT-025`, `DMT-026`, `DMT-028`):
/// - When no staging origin was supplied (`stage=disabled`), returns exact
///   `"STAGE_NOT_CONFIGURED"` error identifying the required origin.
/// - When `--origin` was supplied, scans the origin directory without following
///   symlinks, writes an immutable verified checkpoint manifest on SSD, and
///   advances `checkpoint_seq` under the workspace writer guard.
pub fn TenantStore::checkpoint_workspace(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  now_utc_s : Int64,
) -> Result[WorkspaceCheckpointReceipt, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      tenant_id,
      Some(workspace_id),
      self.tenant_uids.get(tenant_id),
      @contracts.CAP_CHECKPOINT,
      now_utc_s * 1000L,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (stage_en, origin_dir, cur_seq) = match
    self.control_db.prepare(
      "SELECT stage_enabled, stage_origin_dir, checkpoint_seq FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      if st.step() != @ramdisk.SQLITE_ROW {
        st.finalize()
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "WORKSPACE_NOT_FOUND",
            "workspace not found: " + tenant_id + "/" + workspace_id,
          ),
        )
      }
      let res = (st.col_int64(0) != 0L, st.col_text(1), st.col_int64(2))
      st.finalize()
      res
    }
  }
  if !stage_en || origin_dir.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "STAGE_NOT_CONFIGURED",
        "checkpoint requires a configured staging origin (--origin) for workspace " +
        workspace_id,
      ),
    )
  }
  let ws_dir = match workspace_ssd_dir(self.state_dir, tenant_id, workspace_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let lock_path = @ramdisk.path_join(ws_dir, ".writer.lock")
  let lock_fd = match @ramdisk.flock_acquire(lock_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(fd) => fd
  }
  defer ignore(@ramdisk.flock_release(lock_fd))

  let manifest = match @ramdisk.scan_directory_manifest(origin_dir) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(m) => m
  }
  let next_seq = cur_seq + 1L
  let sb = StringBuilder()
  sb.write_string("dreamscape.checkpoint.v1\n")
  write_lp(sb, "tenant_id", tenant_id)
  write_lp(sb, "workspace_id", workspace_id)
  write_lp(sb, "seq", next_seq.to_string())
  write_lp(sb, "origin_dir", origin_dir)
  write_lp(sb, "file_count", manifest.entries.length().to_string())
  write_lp(sb, "dir_manifest_digest", manifest.manifest_digest)
  for entry in manifest.entries {
    write_lp(sb, "file", entry.rel_path)
    write_lp(sb, "size", entry.size_bytes.to_string())
    write_lp(sb, "sha256", entry.sha256)
  }
  let manifest_digest = @ramdisk.sha256_hex(sb.to_string())
  let ckpt_dir = @ramdisk.path_join(ws_dir, "checkpoints")
  match @ramdisk.mkdir_p(ckpt_dir, mode=0o700) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let ckpt_path = @ramdisk.path_join(
    ckpt_dir,
    "ckpt_" + next_seq.to_string() + ".json",
  )
  let ckpt_body = @ramdisk.json_kv_obj([
    ("tenant_id", @ramdisk.json_quote(tenant_id)),
    ("workspace_id", @ramdisk.json_quote(workspace_id)),
    ("checkpoint_seq", next_seq.to_string()),
    ("origin_dir", @ramdisk.json_quote(origin_dir)),
    ("file_count", manifest.entries.length().to_string()),
    ("manifest_digest_hex", @ramdisk.json_quote(manifest_digest)),
    ("created_utc_s", now_utc_s.to_string()),
  ])
  let ckpt_bytes = @ramdisk.str_to_utf8(ckpt_body).length().to_int64()
  let ckpt_res_id = "ckpt:" +
    tenant_id +
    ":" +
    workspace_id +
    ":" +
    next_seq.to_string()
  match
    self.quotas.reserve(tenant_id, caller.session_id, ckpt_res_id, {
      bytes: ckpt_bytes,
      inodes: 1L,
      pinned_generations: 0,
      graph_nodes: 0L,
      retrieval_records: 0L,
    }) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ramdisk.write_file_atomic(ckpt_path, ckpt_body, mode=0o600) {
    Err(e) => {
      ignore(self.quotas.release(ckpt_res_id))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let receipt_id = "rcpt_ckpt_" +
    @ramdisk.sha256_hex(tenant_id + ":" + workspace_id + ":" + next_seq.to_string() + ":" + manifest_digest)
  let audit_seq = self.next_audit_seq
  match self.control_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match
    self.control_db.prepare(
      "UPDATE workspaces SET checkpoint_seq = ?1 WHERE tenant_id = ?2 AND workspace_id = ?3;",
    ) {
    Err(e) => {
      ignore(self.control_db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let _ = st.bind_int64(1, next_seq)
      let _ = st.bind_text(2, tenant_id)
      let _ = st.bind_text(3, workspace_id)
      let res = exec_stmt_done(self.control_db, st, "update checkpoint_seq")
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.control_db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, 0, 0, 'workspace:checkpoint', ?5, 0);",
    ) {
    Err(e) => {
      ignore(self.control_db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let _ = st.bind_text(1, receipt_id)
      let _ = st.bind_text(2, tenant_id)
      let _ = st.bind_text(3, workspace_id)
      let _ = st.bind_int64(4, audit_seq)
      let _ = st.bind_text(5, manifest_digest)
      let res = exec_stmt_done(self.control_db, st, "insert ckpt receipt")
      st.finalize()
      match res {
        Err(e) => {
          ignore(self.control_db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match self.control_db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.control_db.exec("ROLLBACK;"))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  self.next_audit_seq = audit_seq + 1L
  Ok({
    tenant_id,
    workspace_id,
    checkpoint_seq: next_seq,
    origin_dir,
    file_count: manifest.entries.length(),
    manifest_digest_hex: manifest_digest,
    checkpoint_path: ckpt_path,
    receipt_id,
  })
}

///|
/// Loads a committed `KgGenerationRecord` from the control WAL.
pub fn TenantStore::get_kg_generation(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
  generation : Int64,
) -> Result[KgGenerationRecord?, TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT tenant_id, workspace_id, generation, graph_digest, ssd_path, ssd_sha256, ram_rel_path, ram_sha256, size_bytes, retired, reclaimed FROM kg_generations WHERE tenant_id = ?1 AND workspace_id = ?2 AND generation = ?3;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  let _ = st.bind_text(1, tenant_id)
  let _ = st.bind_text(2, workspace_id)
  let _ = st.bind_int64(3, generation)
  if st.step() == @ramdisk.SQLITE_ROW {
    let rrel = st.col_text(6)
    let rsha = st.col_text(7)
    Ok(
      Some({
        tenant_id: st.col_text(0),
        workspace_id: st.col_text(1),
        generation: st.col_int64(2),
        graph_digest: st.col_text(3),
        ssd_path: st.col_text(4),
        ssd_sha256: st.col_text(5),
        ram_rel_path: if rrel.length() > 0 { Some(rrel) } else { None },
        ram_sha256: if rsha.length() > 0 { Some(rsha) } else { None },
        size_bytes: st.col_int64(8),
        retired: st.col_int64(9) != 0L,
        reclaimed: st.col_int64(10) != 0L,
      }),
    )
  } else {
    Ok(None)
  }
}

///|
/// Loads the currently active committed `KgGenerationRecord` for a workspace.
pub fn TenantStore::get_active_kg_generation(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
) -> Result[KgGenerationRecord, TenantStoreError] {
  let active_gen = match
    self.control_db.prepare(
      "SELECT kg_generation FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      if st.step() != @ramdisk.SQLITE_ROW {
        st.finalize()
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "WORKSPACE_NOT_FOUND",
            "workspace not found: " + tenant_id + "/" + workspace_id,
          ),
        )
      }
      let g = st.col_int64(0)
      st.finalize()
      g
    }
  }
  match self.get_kg_generation(tenant_id, workspace_id, active_gen) {
    Err(e) => Err(e)
    Ok(None) =>
      Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "KG_GENERATION_MISSING",
          "active KG generation record missing from control WAL",
        ),
      )
    Ok(Some(rec)) => Ok(rec)
  }
}

///|
/// Atomic `kg ingest --hydrate` (`DMT-027`):
/// 1. Validates caller (`CAP_KG_INGEST`, tenant/UID confinement) and refuses
///    any `OwnerAuthenticated` (Tier-0) node or edge in the snapshot.
/// 2. Prepares ONE new immutable KG generation on SSD (`kg_gen<N>.sqlite`),
///    validating closed-world ontology + acyclicity ONCE via `@ramdisk.kg_import_snapshot`.
/// 3. Charges SSD + concurrent old/new tmpfs generations to BOTH tenant and
///    session ceilings BEFORE hydrating tmpfs (`DMT-011`).
/// 4. Builds and verifies the tenant-scoped `0400` read-only tmpfs projection
///    (re-checking `0400` mode, `sql_open_readonly_at_dirfd`, schema, and
///    recomputed `compute_graph_digest` + byte SHA-256 parity!) BEFORE commit.
/// 5. Publishes BOTH SSD and projection pointers in ONE control-WAL transaction.
///    Any pre-publication failure retains the prior visible generation intact.
pub fn TenantStore::kg_ingest_hydrate(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  snapshot : @ramdisk.KgSnapshotImport,
  session_id : String,
  now_utc_s : Int64,
  hydrate? : Bool = true,
  fault_point? : IngestFaultPoint = NoIngestFault,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[KgIngestHydrateResult, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      tenant_id,
      Some(workspace_id),
      self.tenant_uids.get(tenant_id),
      @contracts.CAP_KG_INGEST,
      now_utc_s * 1000L,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if snapshot.workspace_id != workspace_id {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "WORKSPACE_ID_MISMATCH",
        "snapshot.workspace_id does not match target workspace_id",
      ),
    )
  }
  // Enforce Tier-0 exclusion on KG projections (`DMT-012`, `DMT-027`).
  for n in snapshot.nodes {
    if n.trust_class == @ramdisk.OwnerAuthenticated ||
      is_forbidden_projection_kind(n.kind) {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "TIER0_PROJECTION_VIOLATION",
          "KG projection cannot contain OwnerAuthenticated or Tier-0 node: " +
          n.node_id,
        ),
      )
    }
  }
  for e in snapshot.edges {
    if e.trust_class == @ramdisk.OwnerAuthenticated {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "TIER0_PROJECTION_VIOLATION",
          "KG projection cannot contain OwnerAuthenticated edge",
        ),
      )
    }
  }

  let ws_dir = match workspace_ssd_dir(self.state_dir, tenant_id, workspace_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let lock_path = @ramdisk.path_join(ws_dir, ".writer.lock")
  let lock_fd = match @ramdisk.flock_acquire(lock_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(fd) => fd
  }
  defer ignore(@ramdisk.flock_release(lock_fd))

  // Load current committed generation and ssd_only flag.
  let (prev_gen, ssd_only) = match
    self.control_db.prepare(
      "SELECT kg_generation, ssd_only FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      if st.step() != @ramdisk.SQLITE_ROW {
        st.finalize()
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "WORKSPACE_NOT_FOUND",
            "workspace not found: " + tenant_id + "/" + workspace_id,
          ),
        )
      }
      let pair = (st.col_int64(0), st.col_int64(1) != 0L)
      st.finalize()
      pair
    }
  }
  let (cas_ok, next_gen) = @proofs.next_generation_if_current(prev_gen, prev_gen)
  if !cas_ok {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "GENERATION_OVERFLOW",
        "KG generation overflow",
      ),
    )
  }

  // 1. Prepare new immutable SSD generation in private staging file.
  let gen_file_name = "kg_gen" + next_gen.to_string() + ".sqlite"
  let final_ssd_path = @ramdisk.path_join(ws_dir, gen_file_name)
  let stage_work_path = final_ssd_path +
    ".work." +
    @ramdisk.clock_monotonic_ns().to_string()
  let stage_portable_name = gen_file_name +
    ".stage." +
    @ramdisk.clock_monotonic_ns().to_string()
  let stage_portable_path = @ramdisk.path_join(ws_dir, stage_portable_name)

  let work_db = match @ramdisk.sql_open(stage_work_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  let cleanup_work = fn() {
    work_db.close()
    ignore(@ramdisk.remove_file(stage_work_path))
    ignore(@ramdisk.remove_file(stage_work_path + "-wal"))
    ignore(@ramdisk.remove_file(stage_work_path + "-shm"))
  }
  match @ramdisk.kg_init_schema(work_db, mode=@ramdisk.SsdAuthoritative) {
    Err(e) => {
      cleanup_work()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  // Seed prev_gen in fresh DB so `kg_import_snapshot` advances cleanly to `next_gen`.
  if prev_gen > 0L {
    match
      work_db.prepare(
        "INSERT OR REPLACE INTO kg_meta(workspace_id, generation, graph_digest, ontology_version, ranking_profile) VALUES (?1, ?2, '', 1, 'default');",
      ) {
      Err(e) => {
        cleanup_work()
        return Err(ts_from_ramdisk_err(e))
      }
      Ok(st) => {
        let _ = st.bind_text(1, workspace_id)
        let _ = st.bind_int64(2, prev_gen)
        let res = exec_stmt_done(work_db, st, "seed prev_gen")
        st.finalize()
        match res {
          Err(e) => {
            cleanup_work()
            return Err(e)
          }
          Ok(_) => ()
        }
      }
    }
  }
  let imported_meta = match @ramdisk.kg_import_snapshot(work_db, snapshot) {
    Err(e) => {
      cleanup_work()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(m) => m
  }
  if imported_meta.generation != next_gen {
    cleanup_work()
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "GENERATION_MISMATCH",
        "unexpected imported KG generation",
      ),
    )
  }
  match export_standalone_rollback_snapshot(work_db, stage_portable_path) {
    Err(e) => {
      cleanup_work()
      ignore(@ramdisk.remove_file(stage_portable_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  cleanup_work()

  if fault_point == FailDuringSsdPrepare {
    ignore(@ramdisk.remove_file(stage_portable_path))
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "INGEST_FAULT_INJECTED",
        "injected fault during SSD KG generation preparation",
      ),
    )
  }

  let ssd_bytes = match
    @ramdisk.read_file_confined(
      ws_dir,
      stage_portable_name,
      max_bytes=MAX_TENANT_PROJECTION_BYTES,
    ) {
    Err(e) => {
      ignore(@ramdisk.remove_file(stage_portable_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(b) => b
  }
  let ssd_sha = @ramdisk.bytes_to_hex(@ramdisk.sha256_bytes(ssd_bytes))
  let size_bytes = ssd_bytes.length().to_int64()

  // 2. Reserve dual tenant + session quota BEFORE building tmpfs projection (`DMT-011`, `DMT-027`).
  let new_gen_key = gen_key(tenant_id, workspace_id, next_gen)
  let new_res_id = "kg_gen:" +
    new_gen_key +
    ":" +
    @ramdisk.clock_monotonic_ns().to_string()
  let quota_inodes = if hydrate && !ssd_only { 2L } else { 1L }
  let quota_bytes = if hydrate && !ssd_only {
    size_bytes * 2L
  } else {
    size_bytes
  }
  match
    self.quotas.reserve(tenant_id, session_id, new_res_id, {
      bytes: quota_bytes,
      inodes: quota_inodes,
      pinned_generations: 0,
      graph_nodes: snapshot.nodes.length().to_int64(),
      retrieval_records: 0L,
    }) {
    Err(e) => {
      ignore(@ramdisk.remove_file(stage_portable_path))
      return Err(e)
    }
    Ok(_) => ()
  }

  let rollback_staged = fn(
    mreg_opt : TenantMountRegistration?,
    pending_ram_rel : String?,
  ) {
    ignore(self.quotas.release(new_res_id))
    ignore(@ramdisk.remove_file(stage_portable_path))
    match (mreg_opt, pending_ram_rel) {
      (Some(mreg), Some(prel)) =>
        match open_verified_tenant_mount(mreg, probe=mount_probe) {
          Ok((dir, _)) => {
            ignore(dir.unlink(prel, ignore_missing=true))
            dir.close()
          }
          Err(_) => ()
        }
      _ => ()
    }
  }

  // 3. Build & verify `0400` tmpfs projection BEFORE committing generation pointer (`DMT-027`).
  let mount_reg_opt = self.tenant_mounts.get(tenant_id)
  let mut pending_ram_rel : String? = None
  let mut final_ram_rel : String? = None
  let mut ram_sha : String? = None
  let mut origin : @ramdisk.StorageOrigin = @ramdisk.SsdAuthoritativeFallback
  let mut fallback_reason = ""
  let mut proj_mode = 0

  if hydrate && !ssd_only {
    if fault_point == FailDuringProjectionBuild {
      rollback_staged(mount_reg_opt, None)
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "INGEST_FAULT_INJECTED",
          "injected pre-publication projection build failure; prior generation retained",
        ),
      )
    }
    let cutover = self.quotas.evaluate_tenant_cutover(
      tenant_id,
      mount_reg_opt,
      probe=mount_probe,
      extra_bytes=size_bytes,
      extra_inodes=1L,
    )
    match (cutover, mount_reg_opt) {
      (ActiveRam, Some(mreg)) => {
        let ctx_rel = match tenant_mount_context_rel(tenant_id, workspace_id) {
          Err(e) => {
            rollback_staged(mount_reg_opt, None)
            return Err(e)
          }
          Ok(r) => r
        }
        let (dir, _snap) = match
          open_verified_tenant_mount(mreg, probe=mount_probe) {
          Err(e) => {
            rollback_staged(mount_reg_opt, None)
            return Err(e)
          }
          Ok(p) => p
        }
        match ensure_mount_rel_dirs(dir, ctx_rel, mode=0o700) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, None)
            return Err(e)
          }
          Ok(_) => ()
        }
        let target_ram_rel = ctx_rel + "/" + gen_file_name
        let prel = target_ram_rel +
          ".pending." +
          @ramdisk.clock_monotonic_ns().to_string()
        match dir.write_file(prel, ssd_bytes, mode=0o600) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, None)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(_) => ()
        }
        match dir.chmod_fsync(prel, PROJECTION_FILE_MODE) {
          Err(e) => {
            ignore(dir.unlink(prel, ignore_missing=true))
            dir.close()
            rollback_staged(mount_reg_opt, None)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(_) => ()
        }
        pending_ram_rel = Some(prel)

        if fault_point == FailDuringProjectionVerify {
          dir.close()
          rollback_staged(mount_reg_opt, pending_ram_rel)
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "INGEST_FAULT_INJECTED",
              "injected pre-publication projection verification failure; prior generation retained",
            ),
          )
        }

        // Verify exact `0400` file mode and size via confined stat.
        let st_info = match dir.stat(prel) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(s) => s
        }
        let actual_mode = st_info.mode & 0o777
        if actual_mode != PROJECTION_FILE_MODE || st_info.size_bytes != size_bytes {
          dir.close()
          rollback_staged(mount_reg_opt, pending_ram_rel)
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "PROJECTION_MODE_OR_SIZE_MISMATCH",
              "hydrated projection failed 0400 mode or size verification",
            ),
          )
        }
        // Re-open via pinned `sql_open_readonly_at_dirfd` and recompute full graph digest!
        let ram_db = match
          @ramdisk.sql_open_readonly_at_dirfd(
            dir,
            prel,
            expected_dev_id=mreg.expected_dev_id,
            expected_mnt_id=mreg.expected_mnt_id,
            require_tmpfs=mreg.require_tmpfs,
          ) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(d) => d
        }
        match @ramdisk.kg_verify_schema(ram_db) {
          Err(e) => {
            ram_db.close()
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(_) => ()
        }
        let ram_meta = match @ramdisk.kg_read_meta(ram_db, workspace_id) {
          Err(e) => {
            ram_db.close()
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(Some(m)) => m
          Ok(None) => {
            ram_db.close()
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(
              ts_err(
                @contracts.RuntimeUnavailable,
                "PROJECTION_META_MISSING",
                "hydrated KG projection missing kg_meta row",
              ),
            )
          }
        }
        let ram_recomputed = match
          @ramdisk.compute_graph_digest(ram_db, workspace_id) {
          Err(e) => {
            ram_db.close()
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(d) => d
        }
        ram_db.close()
        if ram_meta.generation != next_gen ||
          !@ramdisk.constant_time_eq_str(ram_meta.graph_digest, imported_meta.graph_digest) ||
          !@ramdisk.constant_time_eq_str(ram_recomputed, imported_meta.graph_digest) {
          dir.close()
          rollback_staged(mount_reg_opt, pending_ram_rel)
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "PROJECTION_DIGEST_PARITY_FAILED",
              "hydrated tmpfs projection failed graph digest parity check",
            ),
          )
        }
        // Recheck mount identity before publication!
        match verify_tenant_mount(mreg, probe=mount_probe) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(e)
          }
          Ok(_) => ()
        }
        if fault_point == FailBeforePublicationCommit {
          dir.close()
          rollback_staged(mount_reg_opt, pending_ram_rel)
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "INGEST_FAULT_INJECTED",
              "injected fault before atomic KG publication commit; prior generation retained",
            ),
          )
        }
        match dir.rename(prel, target_ram_rel) {
          Err(e) => {
            dir.close()
            rollback_staged(mount_reg_opt, pending_ram_rel)
            return Err(ts_from_ramdisk_err(e))
          }
          Ok(_) => ()
        }
        dir.close()
        pending_ram_rel = None
        final_ram_rel = Some(target_ram_rel)
        ram_sha = Some(ssd_sha)
        origin = @ramdisk.RamTmpfsProjection
        fallback_reason = ""
        proj_mode = actual_mode
      }
      (SsdFallback(MountMissingOrInvalid(code)), _) => {
        rollback_staged(mount_reg_opt, None)
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            code,
            "kg ingest --hydrate refused publication because registered mount is missing or invalid; prior generation retained",
          ),
        )
      }
      (SsdFallback(r), _) => {
        if fault_point == FailBeforePublicationCommit {
          rollback_staged(mount_reg_opt, None)
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "INGEST_FAULT_INJECTED",
              "injected fault before atomic KG publication commit",
            ),
          )
        }
        origin = @ramdisk.SsdAuthoritativeFallback
        fallback_reason = r.label()
      }
      _ => {
        origin = @ramdisk.SsdAuthoritativeFallback
        fallback_reason = "ssd_only_configured"
      }
    }
  } else {
    if fault_point == FailBeforePublicationCommit {
      rollback_staged(mount_reg_opt, None)
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "INGEST_FAULT_INJECTED",
          "injected fault before atomic KG publication commit",
        ),
      )
    }
    origin = @ramdisk.SsdAuthoritativeFallback
    fallback_reason = if ssd_only { "ssd_only_configured" } else { "hydrate_disabled" }
  }

  // 4. Promote SSD file and commit ONE authoritative generation pointer in control WAL!
  match @ramdisk.atomic_rename(stage_portable_path, final_ssd_path) {
    Err(e) => {
      rollback_staged(mount_reg_opt, final_ram_rel)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  ignore(@ramdisk.fsync_path(ws_dir))

  let receipt_id = "rcpt_kg_" +
    @ramdisk.sha256_hex(
      tenant_id +
      ":" +
      workspace_id +
      ":gen" +
      next_gen.to_string() +
      ":" +
      imported_meta.graph_digest,
    )
  let audit_seq = self.next_audit_seq
  let ram_rel_s = match final_ram_rel {
    Some(r) => r
    None => ""
  }
  let ram_sha_s = match ram_sha {
    Some(h) => h
    None => ""
  }

  match self.control_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let rb_ing = fn(
    e : TenantStoreError,
  ) -> Result[KgIngestHydrateResult, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    ignore(self.quotas.release(new_res_id))
    Err(e)
  }
  match
    self.control_db.prepare(
      "UPDATE kg_generations SET retired = 1 WHERE tenant_id = ?1 AND workspace_id = ?2 AND generation = ?3;",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      let _ = st.bind_int64(3, prev_gen)
      let res = exec_stmt_done(self.control_db, st, "retire prev kg gen")
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO kg_generations(tenant_id, workspace_id, generation, graph_digest, ssd_path, ssd_sha256, ram_rel_path, ram_sha256, size_bytes, retired, reclaimed) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, 0, 0);",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      let _ = st.bind_int64(3, next_gen)
      let _ = st.bind_text(4, imported_meta.graph_digest)
      let _ = st.bind_text(5, final_ssd_path)
      let _ = st.bind_text(6, ssd_sha)
      let _ = st.bind_text(7, ram_rel_s)
      let _ = st.bind_text(8, ram_sha_s)
      let _ = st.bind_int64(9, size_bytes)
      let res = exec_stmt_done(self.control_db, st, "insert new kg gen")
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "UPDATE workspaces SET kg_generation = ?1, kg_graph_digest = ?2, kg_ssd_path = ?3, kg_ssd_sha256 = ?4, kg_ram_rel_path = ?5, kg_ram_sha256 = ?6, kg_size_bytes = ?7 WHERE tenant_id = ?8 AND workspace_id = ?9;",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_int64(1, next_gen)
      let _ = st.bind_text(2, imported_meta.graph_digest)
      let _ = st.bind_text(3, final_ssd_path)
      let _ = st.bind_text(4, ssd_sha)
      let _ = st.bind_text(5, ram_rel_s)
      let _ = st.bind_text(6, ram_sha_s)
      let _ = st.bind_int64(7, size_bytes)
      let _ = st.bind_text(8, tenant_id)
      let _ = st.bind_text(9, workspace_id)
      let res = exec_stmt_done(self.control_db, st, "publish workspace kg ptr")
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, 0, 0, 'kg:ingest_hydrate', ?5, 0);",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let _ = st.bind_text(1, receipt_id)
      let _ = st.bind_text(2, tenant_id)
      let _ = st.bind_text(3, workspace_id)
      let _ = st.bind_int64(4, audit_seq)
      let _ = st.bind_text(5, imported_meta.graph_digest)
      let res = exec_stmt_done(self.control_db, st, "insert kg ingest receipt")
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) => ()
      }
    }
  }
  match self.control_db.exec("COMMIT;") {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  self.next_audit_seq = audit_seq + 1L
  self.gen_quota_res.set(new_gen_key, new_res_id)

  // Reclaim retired `prev_gen` ONLY if zero readers currently pin it (`DMT-028`).
  self.maybe_reclaim_retired_generation(tenant_id, workspace_id, prev_gen, mount_probe)

  Ok({
    tenant_id,
    workspace_id,
    generation: next_gen,
    graph_digest: imported_meta.graph_digest,
    ssd_path: final_ssd_path,
    ssd_sha256: ssd_sha,
    ram_rel_path: final_ram_rel,
    ram_sha256: ram_sha,
    projection_mode: proj_mode,
    storage_origin: origin,
    fallback_reason,
    size_bytes,
    node_count: snapshot.nodes.length(),
    edge_count: snapshot.edges.length(),
    receipt_id,
  })
}

///|
/// Reclaims a retired KG generation's tmpfs copy and quota reservation once
/// all pinned readers on that generation have released (`DMT-028`).
fn TenantStore::maybe_reclaim_retired_generation(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
  generation : Int64,
  mount_probe : MountTelemetryProbe,
) -> Unit {
  let gk = gen_key(tenant_id, workspace_id, generation)
  let pins = match self.gen_pin_counts.get(gk) {
    Some(n) => n
    None => 0
  }
  if pins > 0 {
    return
  }
  let rec = match self.get_kg_generation(tenant_id, workspace_id, generation) {
    Ok(Some(r)) => r
    _ => return
  }
  if !rec.retired || rec.reclaimed {
    return
  }
  match (self.tenant_mounts.get(tenant_id), rec.ram_rel_path) {
    (Some(mreg), Some(rrel)) =>
      match open_verified_tenant_mount(mreg, probe=mount_probe) {
        Ok((dir, _)) => {
          ignore(dir.unlink(rrel, ignore_missing=true))
          dir.close()
        }
        Err(_) => ()
      }
    _ => ()
  }
  match self.gen_quota_res.get(gk) {
    Some(res_id) => {
      ignore(self.quotas.release(res_id))
      self.gen_quota_res.remove(gk)
    }
    None => ()
  }
  match
    self.control_db.prepare(
      "UPDATE kg_generations SET reclaimed = 1 WHERE tenant_id = ?1 AND workspace_id = ?2 AND generation = ?3;",
    ) {
    Ok(st) => {
      let _ = st.bind_text(1, tenant_id)
      let _ = st.bind_text(2, workspace_id)
      let _ = st.bind_int64(3, generation)
      ignore(st.step())
      st.finalize()
    }
    Err(_) => ()
  }
}

///|
/// Pins one committed KG generation for a tenant leaf reader WITHOUT acquiring
/// the workspace writer lock (`DMT-028`, `DMT-012`, `DMT-013`).
///
/// - Enforces leaf authorization (same-tenant `CAP_KG_QUERY` OR verified
///   revision-bound `CrossTenantReadGrant`).
/// - Reserves 1 `pinned_generation` slot against BOTH tenant & session limits.
/// - Opens the verified `0400` tmpfs projection when the tenant's mount is
///   healthy and below 80% block/inode cutover; otherwise transparently opens
///   the **exact same committed generation** from SSD (`SsdAuthoritativeFallback`).
pub fn TenantStore::pin_kg_reader(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  session_id : String,
  now_ms : Int64,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
  cross_tenant_grant_id? : String? = None,
  expected_revision_sha256? : String? = None,
) -> Result[PinnedKgReader, TenantStoreError] {
  // 1. Authorize caller (same-tenant or revision-bound cross-tenant grant).
  let pinned_grant_opt : CrossTenantReadGrant? = match cross_tenant_grant_id {
    None => {
      match
        authorize_tenant_caller(
          caller,
          self.instance_id_hex,
          tenant_id,
          Some(workspace_id),
          self.tenant_uids.get(tenant_id),
          @contracts.CAP_KG_QUERY,
          now_ms,
          self.revoked_certs,
        ) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      None
    }
    Some(gid) => {
      let g_opt = self.grants.get_grant(gid)
      let target_pub_id = match g_opt {
        Some(g) => g.publication_id
        None => ""
      }
      let target_rev = match expected_revision_sha256 {
        Some(exp) => exp
        None =>
          match g_opt {
            Some(g) => g.publication_revision_sha256
            None => ""
          }
      }
      let grant = match
        self.grants.authorize_read(
          caller,
          gid,
          tenant_id,
          workspace_id,
          target_pub_id,
          target_rev,
          @contracts.CAP_KG_QUERY,
          now_ms / 1000L,
          self.revoked_certs,
        ) {
        Err(e) => return Err(e)
        Ok(g) => g
      }
      Some(grant)
    }
  }

  // 2. Snapshot committed generation record (NO writer flock taken!).
  let rec = match pinned_grant_opt {
    None =>
      match self.get_active_kg_generation(tenant_id, workspace_id) {
        Err(e) => return Err(e)
        Ok(r) => r
      }
    Some(grant) =>
      match
        self.get_kg_generation(
          tenant_id,
          workspace_id,
          grant.publication_generation,
        ) {
        Err(e) => return Err(e)
        Ok(None) =>
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "KG_GENERATION_MISSING",
              "granted KG generation not found",
            ),
          )
        Ok(Some(r)) => {
          if !@ramdisk.constant_time_eq_str(
              grant.publication_revision_sha256,
              r.graph_digest,
            ) {
            return Err(
              ts_err(
                @contracts.AuthorizationDenied,
                "READ_GRANT_REVISION_MISMATCH",
                "stored KG generation digest does not match read grant revision",
              ),
            )
          }
          r
        }
      }
  }

  // 3. Enforce dual tenant + session `max_pinned_generations` ceiling BEFORE opening!
  let rseq = self.next_reader_seq
  self.next_reader_seq = rseq + 1L
  let reader_id = "rdr_" + rseq.to_string()
  let quota_tenant = caller.scope.tenant_id
  let res_id = "pin:" +
    quota_tenant +
    ":" +
    session_id +
    ":" +
    reader_id
  match
    self.quotas.reserve(quota_tenant, session_id, res_id, {
      bytes: 0L,
      inodes: 0L,
      pinned_generations: 1,
      graph_nodes: 0L,
      retrieval_records: 0L,
    }) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // 4. Attempt verified `0400` tmpfs open; fall back cleanly to same-gen SSD.
  let mount_reg_opt = self.tenant_mounts.get(tenant_id)
  let cutover = self.quotas.evaluate_tenant_cutover(
    tenant_id,
    mount_reg_opt,
    probe=mount_probe,
  )
  let (opened_db, origin, reason) : (
    @ramdisk.SqlDb,
    @ramdisk.StorageOrigin,
    String,
  ) = match (cutover, mount_reg_opt, rec.ram_rel_path) {
    (ActiveRam, Some(mreg), Some(rrel)) =>
      match open_verified_tenant_mount(mreg, probe=mount_probe) {
        Err(e) =>
          match open_verified_ssd_kg_gen(rec) {
            Err(se) => {
              ignore(self.quotas.release(res_id))
              return Err(se)
            }
            Ok(sdb) => (sdb, @ramdisk.SsdAuthoritativeFallback, e.code)
          }
        Ok((dir, _snap)) => {
          let ram_res = @ramdisk.sql_open_readonly_at_dirfd(
            dir,
            rrel,
            expected_dev_id=mreg.expected_dev_id,
            expected_mnt_id=mreg.expected_mnt_id,
            require_tmpfs=mreg.require_tmpfs,
          )
          dir.close()
          match ram_res {
            Err(e) =>
              match open_verified_ssd_kg_gen(rec) {
                Err(se) => {
                  ignore(self.quotas.release(res_id))
                  return Err(se)
                }
                Ok(sdb) => (sdb, @ramdisk.SsdAuthoritativeFallback, e.code())
              }
            Ok(rdb) =>
              match verify_opened_kg_gen(rdb, rec) {
                Ok(_) => (rdb, @ramdisk.RamTmpfsProjection, "")
                Err(ve) => {
                  rdb.close()
                  match open_verified_ssd_kg_gen(rec) {
                    Err(se) => {
                      ignore(self.quotas.release(res_id))
                      return Err(se)
                    }
                    Ok(sdb) => (sdb, @ramdisk.SsdAuthoritativeFallback, ve.code)
                  }
                }
              }
          }
        }
      }
    (SsdFallback(r), _, _) =>
      match open_verified_ssd_kg_gen(rec) {
        Err(se) => {
          ignore(self.quotas.release(res_id))
          return Err(se)
        }
        Ok(sdb) => (sdb, @ramdisk.SsdAuthoritativeFallback, r.label())
      }
    _ =>
      match open_verified_ssd_kg_gen(rec) {
        Err(se) => {
          ignore(self.quotas.release(res_id))
          return Err(se)
        }
        Ok(sdb) =>
          (sdb, @ramdisk.SsdAuthoritativeFallback, "ram_projection_absent")
      }
  }

  // Pin a single read-only SQLite snapshot transaction (`BEGIN DEFERRED` + verified kg_meta).
  match opened_db.exec("BEGIN DEFERRED;") {
    Err(e) => {
      opened_db.close()
      ignore(self.quotas.release(res_id))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match @ramdisk.kg_read_meta(opened_db, workspace_id) {
    Ok(Some(m)) if m.generation == rec.generation &&
      @ramdisk.constant_time_eq_str(m.graph_digest, rec.graph_digest) => ()
    Ok(_) => {
      ignore(opened_db.exec("ROLLBACK;"))
      opened_db.close()
      ignore(self.quotas.release(res_id))
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "KG_GENERATION_DIGEST_MISMATCH",
          "pinned snapshot kg_meta mismatch",
        ),
      )
    }
    Err(e) => {
      ignore(opened_db.exec("ROLLBACK;"))
      opened_db.close()
      ignore(self.quotas.release(res_id))
      return Err(ts_from_ramdisk_err(e))
    }
  }

  // Increment pin refcount so this generation cannot be reclaimed until release.
  let gk = gen_key(tenant_id, workspace_id, rec.generation)
  let prev_pins = match self.gen_pin_counts.get(gk) {
    Some(n) => n
    None => 0
  }
  self.gen_pin_counts.set(gk, prev_pins + 1)

  Ok({
    reader_id,
    tenant_id,
    workspace_id,
    session_id,
    quota_reservation_id: res_id,
    generation: rec.generation,
    graph_digest: rec.graph_digest,
    storage_origin: origin,
    fallback_reason: reason,
    db: opened_db,
    released: false,
  })
}

///|
/// Closes a pinned reader's SQLite read transaction & DB handle FIRST, then
/// releases its pin reservation and reclaims any retired generation whose pin
/// count dropped to zero (`DMT-028`).
pub fn TenantStore::release_kg_reader(
  self : TenantStore,
  reader : PinnedKgReader,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Unit {
  if reader.released {
    return
  }
  reader.released = true
  if reader.db.in_transaction() {
    ignore(reader.db.exec("COMMIT;"))
  }
  reader.db.close()
  ignore(self.quotas.release(reader.quota_reservation_id))
  let gk = gen_key(reader.tenant_id, reader.workspace_id, reader.generation)
  let prev = match self.gen_pin_counts.get(gk) {
    Some(n) => n
    None => 0
  }
  let next = if prev > 1 { prev - 1 } else { 0 }
  if next == 0 {
    self.gen_pin_counts.remove(gk)
    self.maybe_reclaim_retired_generation(
      reader.tenant_id,
      reader.workspace_id,
      reader.generation,
      mount_probe,
    )
  } else {
    self.gen_pin_counts.set(gk, next)
  }
}

///|
fn verify_opened_kg_gen(
  db : @ramdisk.SqlDb,
  rec : KgGenerationRecord,
) -> Result[Unit, TenantStoreError] {
  match @ramdisk.kg_verify_schema(db) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let meta = match @ramdisk.kg_read_meta(db, rec.workspace_id) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(Some(m)) => m
    Ok(None) =>
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "KG_META_MISSING",
          "kg_meta row missing in opened generation",
        ),
      )
  }
  if meta.generation != rec.generation ||
    !@ramdisk.constant_time_eq_str(meta.graph_digest, rec.graph_digest) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "KG_GENERATION_DIGEST_MISMATCH",
        "opened KG generation metadata does not match committed pointer",
      ),
    )
  }
  let recomputed = match @ramdisk.compute_graph_digest(db, rec.workspace_id) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  if !@ramdisk.constant_time_eq_str(recomputed, rec.graph_digest) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "KG_ROW_DIGEST_MISMATCH",
        "recomputed KG row digest does not match committed digest",
      ),
    )
  }
  Ok(())
}

///|
fn open_verified_ssd_kg_gen(
  rec : KgGenerationRecord,
) -> Result[@ramdisk.SqlDb, TenantStoreError] {
  let ssd_sha = match @ramdisk.sha256_file_hex(rec.ssd_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(h) => h
  }
  if !@ramdisk.constant_time_eq_str(ssd_sha, rec.ssd_sha256) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "SSD_KG_CORRUPT",
        "SSD KG generation file digest mismatch",
      ),
    )
  }
  let db = match @ramdisk.sql_open(rec.ssd_path, read_only=true) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  match verify_opened_kg_gen(db, rec) {
    Err(e) => {
      db.close()
      Err(e)
    }
    Ok(_) => Ok(db)
  }
}
