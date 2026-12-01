///|
/// Unified Dreamscape v0.3.0 Multi-Tenant Store (`DMT-010..013`, `DMT-016`,
/// `DMT-024..028`, hardened for `RB-06`, `RB-15`, `RB-16`, `Note 10`):
/// - Canonical 32-hex (16-byte) instance IDs & `tenant:<t>/<w>` namespaces
/// - Mandatory active holder + verified freshness lease re-checked inside every
///   publishing transaction (`kg_ingest_hydrate`, `checkpoint_workspace`)
/// - Durable tenant immutability & exclusive provisioned mount registry keyed
///   by normalized canonical path AND `(dev_id, mnt_id)`
/// - Composite `(tenant_id, caller.session_id)` quota enforcement with
///   automatic `caller.scope.limits` binding, fail-closed pre-write reservation,
///   and full durable usage reconstruction on reopen
/// - Durable SQLite `revoked_certs` persistence surviving restart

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
/// Durable tenant record loaded directly from `control_wal.sqlite` (`RB-15`).
priv struct DurableTenantRow {
  registered_uid : Int
  mount_path : String
  expected_dev_id : Int64
  expected_mnt_id : Int64
  expected_fs_magic : Int64
  require_noswap : Bool
  require_tmpfs : Bool
  limits : @contracts.TenantLimits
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
  authority_generation : Int64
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
  holder_epoch : Int64
  origin_dir : String
  file_count : Int
  manifest_digest_hex : String
  checkpoint_path : String
  receipt_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct HolderEpochTransferReceipt {
  tenant_id : String
  workspace_id : String
  previous_holder_epoch : Int64
  next_holder_epoch : Int64
  new_holder_id : String
  new_holder_spki_sha256 : String
  authority_generation : Int64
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
  holder_epoch : Int64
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
      let r = match bind_text_checked(st, 1, self.workspace_id, "count_nodes") {
        Err(e) => Err(e)
        Ok(_) =>
          match step_row_or_done(self.db, st, "count_nodes") {
            Err(e) => Err(e)
            Ok(true) => Ok(st.col_int64(0))
            Ok(false) => Ok(0L)
          }
      }
      st.finalize()
      match r {
        Err(e) => return Err(e)
        Ok(c) => c
      }
    }
  }
  let edges = match
    self.db.prepare(
      "SELECT COUNT(*) FROM kg_edges WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let r = match bind_text_checked(st, 1, self.workspace_id, "count_edges") {
        Err(e) => Err(e)
        Ok(_) =>
          match step_row_or_done(self.db, st, "count_edges") {
            Err(e) => Err(e)
            Ok(true) => Ok(st.col_int64(0))
            Ok(false) => Ok(0L)
          }
      }
      st.finalize()
      match r {
        Err(e) => return Err(e)
        Ok(c) => c
      }
    }
  }
  Ok((nodes, edges))
}

///|
/// Multi-tenant Dreamscape store backed by one durable service control WAL,
/// per-tenant isolated SSD roots, exclusive provisioned per-tenant tmpfs mounts,
/// dual `(tenant, session)` quota ledger, cross-tenant read grant registry,
/// durable certificate revocations, and pinned KG generation tracking.
pub struct TenantStore {
  state_dir : String
  instance_id_hex : String
  control_db : @ramdisk.SqlDb
  quotas : QuotaLedger
  grants : ReadGrantRegistry
  revoked_certs : Map[String, Bool]
  tenant_mounts : Map[String, TenantMountRegistration]
  mount_owner_by_path : Map[String, String]
  mount_owner_by_dev_mnt : Map[String, String]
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
fn dev_mnt_key(dev_id : Int64, mnt_id : Int64) -> String {
  dev_id.to_string() + ":" + mnt_id.to_string()
}

///|
/// Opens (or reopens after restart) a durable `TenantStore`, validating the
/// canonical 32-hex (16-byte) instance ID (`RB-06`), restoring durable
/// `revoked_certs` (`Note 10`), `provisioned_mounts` (`RB-15`), and rebuilding
/// exact durable tenant byte/inode usage from SQLite (`RB-16`).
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
  match validate_instance_id_hex("instance_id_hex", instance_id_hex) {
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
  let canon_state_dir = match @ramdisk.canonicalize_path(state_dir) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(p) => p
  }
  let control_path = @ramdisk.path_join(canon_state_dir, "control_wal.sqlite")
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
    #|CREATE TABLE IF NOT EXISTS provisioned_mounts (
    #|  mount_path TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  expected_dev_id INTEGER NOT NULL,
    #|  expected_mnt_id INTEGER NOT NULL,
    #|  expected_fs_magic INTEGER NOT NULL,
    #|  require_noswap INTEGER NOT NULL,
    #|  require_tmpfs INTEGER NOT NULL,
    #|  registered_uid INTEGER NOT NULL,
    #|  max_bytes INTEGER NOT NULL,
    #|  max_inodes INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS revoked_certs (
    #|  cert_der_sha256 TEXT PRIMARY KEY,
    #|  revoked_utc_s INTEGER NOT NULL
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
    #|  base_bytes INTEGER NOT NULL DEFAULT 0,
    #|  base_inodes INTEGER NOT NULL DEFAULT 0,
    #|  checkpoint_bytes INTEGER NOT NULL DEFAULT 0,
    #|  checkpoint_inodes INTEGER NOT NULL DEFAULT 0,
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
    state_dir: canon_state_dir,
    instance_id_hex,
    control_db: db,
    quotas,
    grants: ReadGrantRegistry::new(instance_id_hex),
    revoked_certs: Map([]),
    tenant_mounts: Map([]),
    mount_owner_by_path: Map([]),
    mount_owner_by_dev_mnt: Map([]),
    tenant_uids: Map([]),
    gen_pin_counts: Map([]),
    gen_quota_res: Map([]),
    next_audit_seq: 1L,
    next_reader_seq: 1L,
  }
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
pub fn TenantStore::state_dir(self : TenantStore) -> String {
  self.state_dir
}

///|
/// Returns the canonical durable lease broker SQLite DB path for `tenant_id`
/// (`<state_dir>/tenants/<tenant_id>/lease_broker.sqlite`) enforced by
/// `verify_writer_holder_and_lease` and `advance_holder_epoch` (`N-1`).
pub fn TenantStore::canonical_broker_db_path(
  self : TenantStore,
  tenant_id : String,
) -> Result[String, TenantStoreError] {
  tenant_lease_broker_db_path(self.state_dir, tenant_id)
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
/// Durably persists a certificate revocation in `control_wal.sqlite` (`Note 10`)
/// and cascades it to `ReadGrantRegistry` so revocations survive restart.
pub fn TenantStore::revoke_cert(
  self : TenantStore,
  cert_der_sha256 : String,
  now_utc_s? : Int64 = 0L,
) -> Result[Unit, TenantStoreError] {
  match validate_hex64("cert_der_sha256", cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    self.control_db.prepare(
      "INSERT OR REPLACE INTO revoked_certs(cert_der_sha256, revoked_utc_s) VALUES (?1, ?2);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let res = match bind_text_checked(st, 1, cert_der_sha256, "revoke_cert") {
        Err(e) => Err(e)
        Ok(_) =>
          match bind_int64_checked(st, 2, now_utc_s, "revoke_cert") {
            Err(e) => Err(e)
            Ok(_) => exec_stmt_done(self.control_db, st, "persist revoked_cert")
          }
      }
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  self.revoked_certs.set(cert_der_sha256, true)
  self.grants.revoke_issuer(cert_der_sha256)
  Ok(())
}

///|
fn TenantStore::is_cert_revoked_durable(
  self : TenantStore,
  cert_der_sha256 : String,
) -> Result[Bool, TenantStoreError] {
  if self.revoked_certs.get(cert_der_sha256) == Some(true) {
    return Ok(true)
  }
  let st = match
    self.control_db.prepare(
      "SELECT 1 FROM revoked_certs WHERE cert_der_sha256 = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, cert_der_sha256, "check_revoked_cert") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rc = st.step()
  if rc == @ramdisk.SQLITE_ROW {
    self.revoked_certs.set(cert_der_sha256, true)
    Ok(true)
  } else if rc == @ramdisk.SQLITE_DONE {
    Ok(false)
  } else {
    // Note 10 fail-closed: any unexpected SQLite error treats the certificate
    // as revoked without poisoning the durable cache.
    Ok(true)
  }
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
/// Checks whether `(canon_path, dev_id, mnt_id)` conflicts with ANY mount
/// already provisioned or bound to another tenant (`RB-15`).
fn TenantStore::check_mount_ownership_exclusive(
  self : TenantStore,
  tenant_id : String,
  canon_path : String,
  dev_id : Int64,
  mnt_id : Int64,
) -> Result[Unit, TenantStoreError] {
  let mut conflict_path : String? = None
  self.mount_owner_by_path.each(fn(existing_path, owner_tid) {
    if conflict_path is None &&
      owner_tid != tenant_id &&
      mount_paths_overlap(existing_path, canon_path) {
      conflict_path = Some(owner_tid)
    }
  })
  match conflict_path {
    Some(owner_tid) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "MOUNT_ALREADY_BOUND_TO_OTHER_TENANT",
          "mount path '" +
          canon_path +
          "' overlaps mount already bound to tenant '" +
          owner_tid +
          "'",
        ),
      )
    None => ()
  }
  if dev_id > 0L && mnt_id > 0L {
    let dmk = dev_mnt_key(dev_id, mnt_id)
    match self.mount_owner_by_dev_mnt.get(dmk) {
      Some(owner_tid) if owner_tid != tenant_id =>
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "MOUNT_DEV_MNT_ALREADY_BOUND",
            "mount identity (dev_id=\{dev_id}, mnt_id=\{mnt_id}) is already bound to tenant '" +
            owner_tid +
            "'",
          ),
        )
      _ => ()
    }
  }
  Ok(())
}

///|
/// Loads a durable provisioned mount row by exact canonical `mount_path`.
fn TenantStore::load_provisioned_mount_by_path(
  self : TenantStore,
  canon_path : String,
) -> Result[TenantMountRegistration?, TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT tenant_id, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, registered_uid, max_bytes, max_inodes FROM provisioned_mounts WHERE mount_path = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, canon_path, "load_provisioned_mount_by_path") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "load_provisioned_mount_by_path") {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) =>
      Ok(
        Some({
          tenant_id: st.col_text(0),
          mount_path: st.col_text(1),
          expected_dev_id: st.col_int64(2),
          expected_mnt_id: st.col_int64(3),
          expected_fs_magic: st.col_int64(4),
          require_noswap: st.col_int64(5) != 0L,
          require_tmpfs: st.col_int64(6) != 0L,
          registered_uid: st.col_int64(7).to_int(),
          max_bytes: st.col_int64(8),
          max_inodes: st.col_int64(9),
        }),
      )
  }
}

///|
/// Loads a durable provisioned mount row matching BOTH `tenant_id` and canonical
/// `mount_path` (`RB-15` provisioned-mount bootstrap gate).
fn TenantStore::load_provisioned_mount_for_tenant(
  self : TenantStore,
  tenant_id : String,
  canon_path : String,
) -> Result[TenantMountRegistration?, TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT tenant_id, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, registered_uid, max_bytes, max_inodes FROM provisioned_mounts WHERE tenant_id = ?1 AND mount_path = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, tenant_id, "load_provisioned_mount") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, canon_path, "load_provisioned_mount") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "load_provisioned_mount") {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) =>
      Ok(
        Some({
          tenant_id: st.col_text(0),
          mount_path: st.col_text(1),
          expected_dev_id: st.col_int64(2),
          expected_mnt_id: st.col_int64(3),
          expected_fs_magic: st.col_int64(4),
          require_noswap: st.col_int64(5) != 0L,
          require_tmpfs: st.col_int64(6) != 0L,
          registered_uid: st.col_int64(7).to_int(),
          max_bytes: st.col_int64(8),
          max_inodes: st.col_int64(9),
        }),
      )
  }
}

///|
/// Registers an owner-provisioned tenant mount slot in the durable
/// `provisioned_mounts` registry (`RB-15`).
/// - Requires `MasterCa` or `TeamCa` holding `CAP_MOUNT_REGISTER` specifically.
/// - Requires caller certificate scope to cover `slot.tenant_id`.
/// - Rejects symlinks and any path overlapping `self.state_dir` (`probe RB-15b`).
/// - Refuses any path or `(dev_id, mnt_id)` already bound to another tenant,
///   and refuses mutating an existing provisioned mount with different parameters.
pub fn TenantStore::register_provisioned_mount(
  self : TenantStore,
  caller : CallerIdentity,
  slot : TenantMountRegistration,
  now_utc_s : Int64,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[TenantMountRegistration, TenantStoreError] {
  match validate_scoped_id("tenant_id", slot.tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    validate_instance_id_hex(
      "caller.scope.instance_id_hex",
      caller.scope.instance_id_hex,
    ) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "INSTANCE_MISMATCH",
          e.message,
        ),
      )
    Ok(_) => ()
  }
  match validate_hex64("cert_der_sha256", caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("spki_sha256", caller.spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if slot.max_bytes <= 0L || slot.max_inodes <= 0L || slot.registered_uid < 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_MOUNT_SLOT",
        "provisioned mount slot requires positive max_bytes/max_inodes and non-negative registered_uid",
      ),
    )
  }
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "provisioning certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
  let now_ms = now_utc_s * 1000L
  let role_ok = match caller.scope.role {
    @contracts.MasterCa | @contracts.TeamCa => true
    _ => false
  }
  let cap_ok = (caller.scope.capability_mask & @contracts.CAP_MOUNT_REGISTER) ==
    @contracts.CAP_MOUNT_REGISTER
  if !role_ok ||
    !cap_ok ||
    !@ramdisk.constant_time_eq_str(
      caller.scope.instance_id_hex,
      self.instance_id_hex,
    ) ||
    now_ms < caller.scope.not_before_ms ||
    now_ms >= caller.scope.not_after_ms {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "MOUNT_REGISTER_UNAUTHORIZED",
        "only MasterCa or TeamCa with CAP_MOUNT_REGISTER may register mounts",
      ),
    )
  }
  if !mount_register_scope_admits(caller.scope, slot.tenant_id) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "MOUNT_REGISTER_SCOPE_DENIED",
        "caller certificate scope does not cover registering mount for tenant '" +
        slot.tenant_id +
        "'",
      ),
    )
  }
  match check_mount_disjoint_from_state_dir(self.state_dir, slot.mount_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let snap = match verify_tenant_mount(slot, probe=mount_probe) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  match check_mount_disjoint_from_state_dir(self.state_dir, snap.mount_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    self.check_mount_ownership_exclusive(
      slot.tenant_id,
      snap.mount_path,
      snap.dev_id,
      snap.mnt_id,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let pinned : TenantMountRegistration = {
    ..slot,
    mount_path: snap.mount_path,
    expected_dev_id: snap.dev_id,
    expected_mnt_id: snap.mnt_id,
    expected_fs_magic: snap.fs_magic,
  }
  match self.load_provisioned_mount_by_path(pinned.mount_path) {
    Err(e) => return Err(e)
    Ok(Some(existing)) =>
      if existing.tenant_id != pinned.tenant_id {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "MOUNT_ALREADY_BOUND_TO_OTHER_TENANT",
            "mount path '" +
            pinned.mount_path +
            "' is already provisioned for tenant '" +
            existing.tenant_id +
            "'",
          ),
        )
      } else if existing == pinned {
        self.mount_owner_by_path.set(existing.mount_path, existing.tenant_id)
        if existing.expected_dev_id > 0L && existing.expected_mnt_id > 0L {
          self.mount_owner_by_dev_mnt.set(
            dev_mnt_key(existing.expected_dev_id, existing.expected_mnt_id),
            existing.tenant_id,
          )
        }
        return Ok(existing)
      } else {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "MOUNT_ALREADY_PROVISIONED",
            "mount path '" +
            pinned.mount_path +
            "' is already provisioned with different parameters",
          ),
        )
      }
    Ok(None) => ()
  }
  match
    self.control_db.prepare(
      "INSERT INTO provisioned_mounts(mount_path, tenant_id, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, registered_uid, max_bytes, max_inodes) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "register_provisioned_mount") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "register_provisioned_mount") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, pinned.mount_path)
      bt(2, pinned.tenant_id)
      bi(3, pinned.expected_dev_id)
      bi(4, pinned.expected_mnt_id)
      bi(5, pinned.expected_fs_magic)
      bi(6, if pinned.require_noswap { 1L } else { 0L })
      bi(7, if pinned.require_tmpfs { 1L } else { 0L })
      bi(8, pinned.registered_uid.to_int64())
      bi(9, pinned.max_bytes)
      bi(10, pinned.max_inodes)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert provisioned_mounts")
      }
      st.finalize()
      match res {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  self.mount_owner_by_path.set(pinned.mount_path, pinned.tenant_id)
  if pinned.expected_dev_id > 0L && pinned.expected_mnt_id > 0L {
    self.mount_owner_by_dev_mnt.set(
      dev_mnt_key(pinned.expected_dev_id, pinned.expected_mnt_id),
      pinned.tenant_id,
    )
  }
  Ok(pinned)
}

///|
fn TenantStore::load_durable_tenant(
  self : TenantStore,
  tenant_id : String,
) -> Result[DurableTenantRow?, TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT tenant_id, registered_uid, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, max_bytes, max_inodes, max_pinned_generations, max_lease_turns, max_lease_tokens, max_lease_ttl_ms FROM tenants WHERE tenant_id = ?1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, tenant_id, "load_durable_tenant") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "load_durable_tenant") {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) =>
      Ok(
        Some({
          registered_uid: st.col_int64(1).to_int(),
          mount_path: st.col_text(2),
          expected_dev_id: st.col_int64(3),
          expected_mnt_id: st.col_int64(4),
          expected_fs_magic: st.col_int64(5),
          require_noswap: st.col_int64(6) != 0L,
          require_tmpfs: st.col_int64(7) != 0L,
          limits: {
            max_bytes: st.col_int64(8),
            max_inodes: st.col_int64(9),
            max_pinned_generations: st.col_int64(10).to_int(),
            max_lease_turns: st.col_int64(11).to_int(),
            max_lease_tokens: st.col_int64(12),
            max_lease_ttl_ms: st.col_int64(13),
          },
        }),
      )
  }
}

///|
/// Rebuilds tenants, provisioned mount ownership, persisted certificate
/// revocations, audit sequence, AND exact durable tenant byte/inode quota usage
/// from `control_wal.sqlite` on `TenantStore::open` (`RB-15`, `RB-16`, `Note 10`).
fn TenantStore::reload_from_control_wal(
  self : TenantStore,
) -> Result[Unit, TenantStoreError] {
  // 1. Reload durable revoked certificates (`Note 10`).
  match self.control_db.prepare("SELECT cert_der_sha256 FROM revoked_certs;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let cert_hex = st.col_text(0)
        self.revoked_certs.set(cert_hex, true)
        self.grants.revoke_issuer(cert_hex)
        rc = st.step()
      }
      st.finalize()
      if rc != @ramdisk.SQLITE_DONE {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "reload revoked_certs step failed (rc=\{rc}): " +
            self.control_db.errmsg(),
          ),
        )
      }
    }
  }

  // 2. Reload provisioned mount registry (`RB-15`).
  match
    self.control_db.prepare(
      "SELECT mount_path, tenant_id, expected_dev_id, expected_mnt_id FROM provisioned_mounts;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let mp = st.col_text(0)
        let tid = st.col_text(1)
        let dev = st.col_int64(2)
        let mnt = st.col_int64(3)
        if mp.length() > 0 {
          self.mount_owner_by_path.set(mp, tid)
        }
        if dev > 0L && mnt > 0L {
          self.mount_owner_by_dev_mnt.set(dev_mnt_key(dev, mnt), tid)
        }
        rc = st.step()
      }
      st.finalize()
      if rc != @ramdisk.SQLITE_DONE {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "reload provisioned_mounts step failed (rc=\{rc}): " +
            self.control_db.errmsg(),
          ),
        )
      }
    }
  }

  // 3. Reload committed tenants and register ceilings.
  match
    self.control_db.prepare(
      "SELECT tenant_id, registered_uid, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, max_bytes, max_inodes, max_pinned_generations, max_lease_turns, max_lease_tokens, max_lease_ttl_ms FROM tenants;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let tid = st.col_text(0)
        let uid = st.col_int64(1).to_int()
        let mpath = st.col_text(2)
        let dev_id = st.col_int64(3)
        let mnt_id = st.col_int64(4)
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
            expected_dev_id: dev_id,
            expected_mnt_id: mnt_id,
            expected_fs_magic: st.col_int64(5),
            require_noswap: st.col_int64(6) != 0L,
            require_tmpfs: st.col_int64(7) != 0L,
            registered_uid: uid,
            max_bytes: limits.max_bytes,
            max_inodes: limits.max_inodes,
          })
          self.mount_owner_by_path.set(mpath, tid)
          if dev_id > 0L && mnt_id > 0L {
            self.mount_owner_by_dev_mnt.set(dev_mnt_key(dev_id, mnt_id), tid)
          }
        }
        rc = st.step()
      }
      st.finalize()
      if rc != @ramdisk.SQLITE_DONE {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "reload tenants step failed (rc=\{rc}): " + self.control_db.errmsg(),
          ),
        )
      }
    }
  }

  // 4. Rebuild durable workspace base + checkpoint byte/inode usage (`RB-16`).
  match
    self.control_db.prepare(
      "SELECT tenant_id, workspace_id, base_bytes, base_inodes, checkpoint_bytes, checkpoint_inodes FROM workspaces;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let tid = st.col_text(0)
        let ws = st.col_text(1)
        let total_b = st.col_int64(2) + st.col_int64(4)
        let total_i = st.col_int64(3) + st.col_int64(5)
        if total_b > 0L || total_i > 0L {
          let res_id = "ws_durable:" + tid + ":" + ws
          match
            self.quotas.reserve(tid, "__durable_storage__", res_id, {
              ..ResourceDelta::zero(),
              bytes: total_b,
              inodes: total_i,
            }) {
            Ok(_) => ()
            Err(_) => {
              // On restart if durable on-disk usage already equals/exceeds a lowered policy,
              // reconcile directly so usage is NEVER reset to 0!
              let cur = self.quotas.tenant_usage_of(tid)
              ignore(
                self.quotas.reconcile_tenant_usage(tid, {
                  ..cur,
                  bytes: cur.bytes + total_b,
                  inodes: cur.inodes + total_i,
                }),
              )
            }
          }
        }
        rc = st.step()
      }
      st.finalize()
      if rc != @ramdisk.SQLITE_DONE {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "reload workspaces step failed (rc=\{rc}): " +
            self.control_db.errmsg(),
          ),
        )
      }
    }
  }

  // 5. Rebuild durable non-reclaimed KG generation reservations (`RB-16`).
  match
    self.control_db.prepare(
      "SELECT tenant_id, workspace_id, generation, ram_rel_path, size_bytes FROM kg_generations WHERE reclaimed = 0;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut rc = st.step()
      while rc == @ramdisk.SQLITE_ROW {
        let tid = st.col_text(0)
        let ws = st.col_text(1)
        let g = st.col_int64(2)
        let ram_rel = st.col_text(3)
        let sz = st.col_int64(4)
        let has_ram = ram_rel.length() > 0
        let gen_bytes = if has_ram { sz * 2L } else { sz }
        let gen_inodes = if has_ram { 2L } else { 1L }
        let gk = gen_key(tid, ws, g)
        let res_id = "kg_gen:" + gk
        match
          self.quotas.reserve(tid, "__durable_storage__", res_id, {
            ..ResourceDelta::zero(),
            bytes: gen_bytes,
            inodes: gen_inodes,
          }) {
          Ok(_) => self.gen_quota_res.set(gk, res_id)
          Err(_) => {
            let cur = self.quotas.tenant_usage_of(tid)
            ignore(
              self.quotas.reconcile_tenant_usage(tid, {
                ..cur,
                bytes: cur.bytes + gen_bytes,
                inodes: cur.inodes + gen_inodes,
              }),
            )
          }
        }
        rc = st.step()
      }
      st.finalize()
      if rc != @ramdisk.SQLITE_DONE {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "reload kg_generations step failed (rc=\{rc}): " +
            self.control_db.errmsg(),
          ),
        )
      }
    }
  }

  // 6. Reload monotonic audit sequence.
  match
    self.control_db.prepare(
      "SELECT COALESCE(MAX(sequence), 0) FROM audit_receipts;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let step_res = step_row_or_done(
        self.control_db,
        st,
        "reload audit_receipts max sequence",
      )
      match step_res {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(true) => self.next_audit_seq = st.col_int64(0) + 1L
        Ok(false) => ()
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
      let res = match bind_text_checked(st, 1, workspace_id, "seed_gen0") {
        Err(e) => Err(e)
        Ok(_) =>
          match bind_text_checked(st, 2, empty_digest, "seed_gen0") {
            Err(e) => Err(e)
            Ok(_) => exec_stmt_done(db, st, "seed empty kg_meta gen0")
          }
      }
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
fn remove_staging_dir_best_effort(stage_root : String) -> Unit {
  if stage_root.length() > 8 && stage_root.contains("/.staging/") {
    ignore(@ramdisk.run_argv_absolute(["/bin/rm", "-rf", stage_root]))
  }
}

///|
fn estimate_snapshot_min_bytes(snapshot : @ramdisk.KgSnapshotImport) -> Int64 {
  let mut est = 8_192L
  for n in snapshot.nodes {
    est = est +
      n.node_id.length().to_int64() +
      n.label.length().to_int64() +
      n.source_id.length().to_int64() +
      n.source_rev.length().to_int64() +
      64L
  }
  for e in snapshot.edges {
    est = est +
      e.src_id.length().to_int64() +
      e.rel.length().to_int64() +
      e.dst_id.length().to_int64() +
      e.source_id.length().to_int64() +
      e.source_rev.length().to_int64() +
      64L
  }
  est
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
  match bind_text_checked(st, 1, tenant_id, "lookup_workspace_exists") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, workspace_id, "lookup_workspace_exists") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  step_row_or_done(self.control_db, st, "lookup_workspace_exists")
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
  let mut rc = st.step()
  while rc == @ramdisk.SQLITE_ROW {
    out.push(st.col_text(0))
    rc = st.step()
  }
  if rc != @ramdisk.SQLITE_DONE {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "STORAGE_ERROR",
        "list_visible_tenants step failed (rc=\{rc}): " +
        self.control_db.errmsg(),
      ),
    )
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
  match bind_text_checked(st, 1, tenant_id, "list_visible_workspaces") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out : Array[String] = []
  let mut rc = st.step()
  while rc == @ramdisk.SQLITE_ROW {
    out.push(st.col_text(0))
    rc = st.step()
  }
  if rc != @ramdisk.SQLITE_DONE {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "STORAGE_ERROR",
        "list_visible_workspaces step failed (rc=\{rc}): " +
        self.control_db.errmsg(),
      ),
    )
  }
  Ok(out)
}

///|
/// Atomically bootstraps a tenant and workspace (`DMT-025`, `DMT-026`, `RB-06`,
/// `RB-15`, `RB-16`):
/// - Enforces canonical 32-hex instance ID, canonical namespace, `caller.principal_uid`
///   matching (non-Master/Team), and `req.tenant_limits.attenuates_within(caller.scope.limits)`.
/// - For an existing tenant, loads the durable SQLite `tenants` row FIRST and
///   refuses ANY change to `registered_uid`, `tenant_limits`, or `mount_slot`.
/// - Enforces exclusive provisioned mount ownership on BOTH canonical path and
///   `(dev_id, mnt_id)` BEFORE writing any file.
/// - Enforces fail-closed pre-write quota admission BEFORE creating staging
///   files AND exact total byte/inode reservation BEFORE moving/hydrating/committing.
pub fn TenantStore::bootstrap_tenant_workspace(
  self : TenantStore,
  caller : CallerIdentity,
  req : BootstrapRequest,
  fault_point? : BootstrapFaultPoint = NoBootstrapFault,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[BootstrapResult, TenantStoreError] {
  // 1. Input & authorization checks BEFORE any disk or state side effect.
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
  if req.ssd_only && req.mount_slot is Some(_) {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "CONFLICTING_SSD_ONLY_MOUNT_SLOT",
        "ssd_only=true cannot be combined with a mount_slot",
      ),
    )
  }
  match
    validate_instance_id_hex(
      "caller.scope.instance_id_hex",
      caller.scope.instance_id_hex,
    ) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "INSTANCE_MISMATCH",
          e.message,
        ),
      )
    Ok(_) => ()
  }
  match validate_hex64("cert_der_sha256", caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("spki_sha256", caller.spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if caller.session_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INVALID_SESSION_ID",
        "caller session_id must not be empty",
      ),
    )
  }
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "provisioning certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
  let now_ms = req.now_utc_s * 1000L
  let is_root_provisioner = match caller.scope.role {
    @contracts.MasterCa => true
    @contracts.TeamCa => caller.scope.tenant_id == "" || caller.scope.tenant_id == req.tenant_id
    _ => false
  }
  if !is_root_provisioner && caller.scope.tenant_id != req.tenant_id {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CROSS_TENANT_DENIED",
        "provisioning certificate cannot bootstrap another tenant",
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
  if !bootstrap_namespace_admits(caller.scope, req.tenant_id, req.workspace_id) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "NAMESPACE_SCOPE_DENIED",
        "provisioning certificate namespace does not cover target tenant/workspace",
      ),
    )
  }
  // RB-15: non-Master/Team provisioners MUST match OS principal UID.
  if !is_root_provisioner && caller.principal_uid != req.registered_uid {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "PRINCIPAL_UID_MISMATCH",
        "tenant bootstrap caller UID does not match requested registered_uid",
      ),
    )
  }
  // RB-15: requested tenant limits MUST attenuate within caller's certificate limits!
  if !@contracts.TenantLimits::attenuates_within(
      req.tenant_limits,
      caller.scope.limits,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "TENANT_LIMITS_EXCEED_ISSUER",
        "requested tenant_limits exceed provisioning certificate limits",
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
      match bind_text_checked(st, 1, req.intent_id, "lookup_bootstrap_intent") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      let has_row = match
        step_row_or_done(self.control_db, st, "lookup_bootstrap_intent") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(b) => b
      }
      if has_row {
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

  // 3. RB-15 CRITICAL: Load durable existing tenant row FIRST and refuse ANY
  //    attempt to rebind registered_uid, tenant_limits, or mount_slot!
  let existing_tenant_opt = match self.load_durable_tenant(req.tenant_id) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  match existing_tenant_opt {
    Some(existing) => {
      if existing.registered_uid != req.registered_uid {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "TENANT_REBIND_UID_DENIED",
            "repeat bootstrap cannot rebind registered_uid for existing tenant " +
            req.tenant_id,
          ),
        )
      }
      if !is_root_provisioner && caller.principal_uid != existing.registered_uid {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "PRINCIPAL_UID_MISMATCH",
            "caller principal UID does not match existing tenant registered_uid",
          ),
        )
      }
      if existing.limits != req.tenant_limits {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "TENANT_REBIND_LIMITS_DENIED",
            "repeat bootstrap cannot alter tenant_limits for existing tenant " +
            req.tenant_id,
          ),
        )
      }
      if existing.mount_path.length() > 0 {
        if !req.ssd_only {
          match req.mount_slot {
            None =>
              return Err(
                ts_err(
                  @contracts.AuthorizationDenied,
                  "TENANT_REBIND_MOUNT_DENIED",
                  "repeat bootstrap must use existing registered mount for tenant " +
                  req.tenant_id,
                ),
              )
            Some(slot) => {
              let canon = match @ramdisk.canonicalize_path(slot.mount_path) {
                Err(_) => slot.mount_path
                Ok(c) => c
              }
              if canon != existing.mount_path ||
                (slot.expected_dev_id > 0L &&
                slot.expected_dev_id != existing.expected_dev_id) ||
                (slot.expected_mnt_id > 0L &&
                slot.expected_mnt_id != existing.expected_mnt_id) ||
                (slot.expected_fs_magic > 0L &&
                slot.expected_fs_magic != existing.expected_fs_magic) ||
                slot.require_noswap != existing.require_noswap ||
                slot.require_tmpfs != existing.require_tmpfs {
                return Err(
                  ts_err(
                    @contracts.AuthorizationDenied,
                    "TENANT_REBIND_MOUNT_DENIED",
                    "repeat bootstrap cannot rebind mount for existing tenant " +
                    req.tenant_id,
                  ),
                )
              }
            }
          }
        }
      } else if req.mount_slot is Some(_) {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "TENANT_REBIND_MOUNT_DENIED",
            "repeat bootstrap cannot attach a mount to an ssd-only tenant " +
            req.tenant_id,
          ),
        )
      }
    }
    None => ()
  }

  // 4. RB-16: Pre-write fail-closed quota admission check BEFORE creating ANY
  //    staging file, directory, or pending mount artifact!
  let min_inodes = if req.ssd_only { 3L } else { 4L }
  let min_bytes = if req.ssd_only {
    MIN_BOOTSTRAP_WORKSPACE_BYTES
  } else {
    MIN_BOOTSTRAP_WORKSPACE_BYTES * 2L
  }
  match
    self.quotas.check_admit(
      req.tenant_id,
      caller.session_id,
      { ..ResourceDelta::zero(), bytes: min_bytes, inodes: min_inodes },
      provisional_tenant_limits=Some(req.tenant_limits),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Record pending intent before staging side effects.
  match
    self.control_db.prepare(
      "INSERT OR REPLACE INTO bootstrap_intents(intent_id, immutable_input_digest, status, tenant_id, workspace_id, receipt_id, durable_anchor_head_hash, stage_enabled, stage_origin_dir, mount_path, mount_dev_id, mount_mnt_id, holder_id, holder_spki_sha256, kg_graph_digest) VALUES (?1, ?2, 'pending', ?3, ?4, '', '', 0, '', '', 0, 0, ?5, ?6, '');",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "record_pending_intent") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, req.intent_id)
      bt(2, input_digest)
      bt(3, req.tenant_id)
      bt(4, req.workspace_id)
      bt(5, req.initial_holder_id)
      bt(6, req.initial_holder_spki_sha256)
      let res = match bind_err {
        Some(e) => Err(e)
        None =>
          exec_stmt_done(self.control_db, st, "record pending bootstrap intent")
      }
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

  // 5. Verify provisioned mount slot & EXCLUSIVE ownership (`RB-15`) BEFORE writing anything!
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
        if slot.registered_uid != req.registered_uid {
          return Err(
            ts_err(
              @contracts.AuthorizationDenied,
              "PRINCIPAL_UID_MISMATCH",
              "mount slot registered_uid does not match bootstrap registered_uid",
            ),
          )
        }
        // RB-15b: Reject any mount path overlapping `self.state_dir` BEFORE any
        // mount lookup or staging side effect (eliminates cross-tenant SSD writes).
        let canon_req_path = match
          check_mount_disjoint_from_state_dir(self.state_dir, slot.mount_path) {
          Err(e) => return Err(e)
          Ok(p) => p
        }
        // RB-15: Require the requested mount slot to match an ALREADY-registered
        // entry in durable `provisioned_mounts` for `req.tenant_id`!
        let prov_reg = match
          self.load_provisioned_mount_for_tenant(req.tenant_id, canon_req_path) {
          Err(e) => return Err(e)
          Ok(Some(reg)) => reg
          Ok(None) =>
            match
              self.check_mount_ownership_exclusive(
                req.tenant_id,
                canon_req_path,
                slot.expected_dev_id,
                slot.expected_mnt_id,
              ) {
              Err(e) => return Err(e)
              Ok(_) =>
                return Err(
                  ts_err(
                    @contracts.AuthorizationDenied,
                    "MOUNT_NOT_PROVISIONED",
                    "mount path '" +
                    canon_req_path +
                    "' is not registered in provisioned_mounts for tenant '" +
                    req.tenant_id +
                    "'",
                  ),
                )
            }
        }
        if prov_reg.registered_uid != slot.registered_uid ||
          (slot.expected_dev_id > 0L &&
          slot.expected_dev_id != prov_reg.expected_dev_id) ||
          (slot.expected_mnt_id > 0L &&
          slot.expected_mnt_id != prov_reg.expected_mnt_id) ||
          (slot.expected_fs_magic > 0L &&
          slot.expected_fs_magic != prov_reg.expected_fs_magic) ||
          slot.require_tmpfs != prov_reg.require_tmpfs ||
          slot.require_noswap != prov_reg.require_noswap ||
          slot.max_bytes != prov_reg.max_bytes ||
          slot.max_inodes != prov_reg.max_inodes {
          return Err(
            ts_err(
              @contracts.AuthorizationDenied,
              "MOUNT_NOT_PROVISIONED",
              "requested mount slot parameters do not match provisioned_mounts entry for tenant '" +
              req.tenant_id +
              "'",
            ),
          )
        }
        if req.tenant_limits.max_bytes > prov_reg.max_bytes ||
          req.tenant_limits.max_inodes > prov_reg.max_inodes {
          return Err(
            ts_err(
              @contracts.AuthorizationDenied,
              "MOUNT_NOT_PROVISIONED",
              "requested tenant_limits exceed provisioned mount slot capacity",
            ),
          )
        }
        // Verify live mount against the authoritative `prov_reg` from `provisioned_mounts`.
        let snap = match verify_tenant_mount(prov_reg, probe=mount_probe) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        match
          check_mount_disjoint_from_state_dir(self.state_dir, snap.mount_path) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        // RB-15: Refuse ANY path overlap or `(dev_id, mnt_id)` owned by another tenant!
        match
          self.check_mount_ownership_exclusive(
            req.tenant_id,
            snap.mount_path,
            snap.dev_id,
            snap.mnt_id,
          ) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        // Double-check against existing tenant row if tenant already exists.
        match existing_tenant_opt {
          Some(ex) if ex.mount_path.length() > 0 =>
            if snap.mount_path != ex.mount_path ||
              snap.dev_id != ex.expected_dev_id ||
              snap.mnt_id != ex.expected_mnt_id {
              return Err(
                ts_err(
                  @contracts.AuthorizationDenied,
                  "TENANT_REBIND_MOUNT_DENIED",
                  "verified mount identity differs from existing tenant registration",
                ),
              )
            }
          _ => ()
        }
        let pinned_reg : TenantMountRegistration = {
          ..prov_reg,
          mount_path: snap.mount_path,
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

  // 6. Prepare private staging bundle (ZERO visible state before commit!).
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
    Err(e) => {
      remove_staging_dir_best_effort(stage_root)
      return Err(e)
    }
    Ok(_) => ()
  }
  if fault_point == FailAfterAuthorityDbPrepare {
    remove_staging_dir_best_effort(stage_root)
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
    Err(e) => {
      remove_staging_dir_best_effort(stage_root)
      return Err(e)
    }
    Ok(triple) => triple
  }
  if fault_point == FailAfterKgGenesisPrepare {
    remove_staging_dir_best_effort(stage_root)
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
    Err(e) => {
      remove_staging_dir_best_effort(stage_root)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  if fault_point == FailAfterK15GenesisPrepare {
    remove_staging_dir_best_effort(stage_root)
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
        remove_staging_dir_best_effort(stage_root)
        return Err(
          ts_err(
            @contracts.InvalidInput,
            "INVALID_STAGE_ORIGIN",
            "staging origin must be an existing non-symlink directory: " + origin,
          ),
        )
      }
      let manifest = match @ramdisk.scan_directory_manifest(origin) {
        Err(e) => {
          remove_staging_dir_best_effort(stage_root)
          return Err(ts_from_ramdisk_err(e))
        }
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
    remove_staging_dir_best_effort(stage_root)
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault after optional stage prepare",
      ),
    )
  }

  // 7. RB-16: Measure EXACT staged artifact bytes & inodes and RESERVE FAIL-CLOSED
  //    BEFORE writing to tmpfs, BEFORE moving SSD files, and BEFORE committing!
  let auth_sz = @ramdisk.file_size(staged_auth_path)
  let k15_sz = @ramdisk.file_size(staged_k15_path)
  let reg_sz = match staged_reg_json {
    Some(s) => @ramdisk.str_to_utf8(s).length().to_int64()
    None => 0L
  }
  let base_bytes = (if auth_sz > 0L { auth_sz } else { 0L }) +
    (if k15_sz > 0L { k15_sz } else { 0L }) +
    reg_sz
  let base_inodes = match staged_reg_json {
    Some(_) => 3L
    None => 2L
  }
  let has_ram_gen0 = verified_mount_opt is Some(_)
  let gen0_quota_bytes = if has_ram_gen0 { kg_size * 2L } else { kg_size }
  let gen0_quota_inodes = if has_ram_gen0 { 2L } else { 1L }

  let is_new_tenant = existing_tenant_opt is None
  if is_new_tenant {
    match self.quotas.register_tenant(req.tenant_id, req.tenant_limits) {
      Err(e) => {
        remove_staging_dir_best_effort(stage_root)
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  let undo_new_tenant_quota = fn() {
    if is_new_tenant {
      self.quotas.tenant_limits.remove(req.tenant_id)
      self.quotas.tenant_usage.remove(req.tenant_id)
    }
  }
  match
    self.quotas.ensure_session_limits(
      req.tenant_id,
      caller.session_id,
      caller.scope.limits,
      strict_leaf=caller.scope.role == @contracts.SessionLeaf,
    ) {
    Err(e) => {
      undo_new_tenant_quota()
      remove_staging_dir_best_effort(stage_root)
      return Err(e)
    }
    Ok(_) => ()
  }
  let ws_base_res_id = "ws_durable:" + req.tenant_id + ":" + req.workspace_id
  let gen0_key = gen_key(req.tenant_id, req.workspace_id, 0L)
  let gen0_res_id = "kg_gen:" + gen0_key
  match
    self.quotas.reserve(req.tenant_id, caller.session_id, ws_base_res_id, {
      ..ResourceDelta::zero(),
      bytes: base_bytes,
      inodes: base_inodes,
    }) {
    Err(e) => {
      undo_new_tenant_quota()
      remove_staging_dir_best_effort(stage_root)
      return Err(e)
    }
    Ok(_) => ()
  }
  match
    self.quotas.reserve(req.tenant_id, caller.session_id, gen0_res_id, {
      ..ResourceDelta::zero(),
      bytes: gen0_quota_bytes,
      inodes: gen0_quota_inodes,
    }) {
    Err(e) => {
      ignore(self.quotas.release(ws_base_res_id))
      undo_new_tenant_quota()
      remove_staging_dir_best_effort(stage_root)
      return Err(e)
    }
    Ok(_) => ()
  }
  let rollback_pre_commit = fn(
    mreg_opt : TenantMountRegistration?,
    ram_rel_opt : String?,
  ) {
    ignore(self.quotas.release(gen0_res_id))
    ignore(self.quotas.release(ws_base_res_id))
    undo_new_tenant_quota()
    remove_staging_dir_best_effort(stage_root)
    match (mreg_opt, ram_rel_opt) {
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
  }

  // Hydrate empty KG gen0 to tmpfs as `0400` read-only file if not ssd_only.
  let (ram_rel_opt, ram_sha_opt) : (String?, String?) = match verified_mount_opt {
    None => (None, None)
    Some(mreg) => {
      let ctx_rel = match
        tenant_mount_context_rel(req.tenant_id, req.workspace_id) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, None)
          return Err(e)
        }
        Ok(r) => r
      }
      let (dir, _snap) = match open_verified_tenant_mount(mreg, probe=mount_probe) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, None)
          return Err(e)
        }
        Ok(p) => p
      }
      defer dir.close()
      match ensure_mount_rel_dirs(dir, ctx_rel, mode=0o700) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, None)
          return Err(e)
        }
        Ok(_) => ()
      }
      let kg_bytes = match
        @ramdisk.read_file_confined(
          stage_root,
          "kg_gen0.sqlite",
          max_bytes=MAX_TENANT_PROJECTION_BYTES,
        ) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, None)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(b) => b
      }
      let ram_rel = ctx_rel + "/kg_gen0.sqlite"
      let tmp_rel = ram_rel + ".tmp." + @ramdisk.clock_monotonic_ns().to_string()
      match dir.write_file(tmp_rel, kg_bytes, mode=0o600) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, None)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => ()
      }
      match dir.chmod_fsync(tmp_rel, PROJECTION_FILE_MODE) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          rollback_pre_commit(verified_mount_opt, None)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => ()
      }
      match dir.rename(tmp_rel, ram_rel) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          rollback_pre_commit(verified_mount_opt, None)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => (Some(ram_rel), Some(kg_ssd_sha))
      }
    }
  }

  if fault_point == FailBeforeRegistryPublish {
    rollback_pre_commit(verified_mount_opt, ram_rel_opt)
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "BOOTSTRAP_FAULT_INJECTED",
        "injected fault immediately before atomic registry publication",
      ),
    )
  }

  // 8. Move verified SSD artifacts into private workspace directory and fsync.
  let ws_dir = match
    workspace_ssd_dir(self.state_dir, req.tenant_id, req.workspace_id) {
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(e)
    }
    Ok(p) => p
  }
  match @ramdisk.mkdir_p(ws_dir, mode=0o700) {
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let final_auth_path = @ramdisk.path_join(ws_dir, "authority.sqlite")
  let final_kg_path = @ramdisk.path_join(ws_dir, "kg_gen0.sqlite")
  let final_k15_path = @ramdisk.path_join(ws_dir, "k15_events.json")
  match @ramdisk.atomic_rename(staged_auth_path, final_auth_path) {
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match @ramdisk.atomic_rename(staged_kg_path, final_kg_path) {
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match @ramdisk.atomic_rename(staged_k15_path, final_k15_path) {
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match staged_reg_json {
    Some(reg_json) => {
      let staged_dir = @ramdisk.path_join(ws_dir, "staged")
      match @ramdisk.mkdir_p(staged_dir, mode=0o700) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, ram_rel_opt)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => ()
      }
      let reg_path = @ramdisk.path_join(staged_dir, req.workspace_id + ".reg")
      match @ramdisk.write_file_atomic(reg_path, reg_json, mode=0o600) {
        Err(e) => {
          rollback_pre_commit(verified_mount_opt, ram_rel_opt)
          return Err(ts_from_ramdisk_err(e))
        }
        Ok(_) => ()
      }
    }
    None => ()
  }
  ignore(@ramdisk.fsync_path(ws_dir))
  remove_staging_dir_best_effort(stage_root)

  // 9. ONE atomic control-WAL SQLite transaction publishing tenant + mount +
  //    workspace + gen0 + receipt!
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
    Err(e) => {
      rollback_pre_commit(verified_mount_opt, ram_rel_opt)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let rb_err = fn(e : TenantStoreError) -> Result[BootstrapResult, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    rollback_pre_commit(verified_mount_opt, ram_rel_opt)
    Err(e)
  }
  if is_new_tenant {
    match
      self.control_db.prepare(
        "INSERT INTO tenants(tenant_id, registered_uid, mount_path, expected_dev_id, expected_mnt_id, expected_fs_magic, require_noswap, require_tmpfs, max_bytes, max_inodes, max_pinned_generations, max_lease_turns, max_lease_tokens, max_lease_ttl_ms, created_utc_s) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15);",
      ) {
      Err(e) => return rb_err(ts_from_ramdisk_err(e))
      Ok(st) => {
        let mut bind_err : TenantStoreError? = None
        let bt = fn(idx : Int, v : String) {
          if bind_err is None {
            match bind_text_checked(st, idx, v, "insert_tenant") {
              Err(e) => bind_err = Some(e)
              Ok(_) => ()
            }
          }
        }
        let bi = fn(idx : Int, v : Int64) {
          if bind_err is None {
            match bind_int64_checked(st, idx, v, "insert_tenant") {
              Err(e) => bind_err = Some(e)
              Ok(_) => ()
            }
          }
        }
        bt(1, req.tenant_id)
        bi(2, req.registered_uid.to_int64())
        bt(3, mpath_s)
        bi(4, mdev)
        bi(5, mmnt)
        bi(6, mmagic)
        bi(7, mnoswap)
        bi(8, mtmpfs)
        bi(9, req.tenant_limits.max_bytes)
        bi(10, req.tenant_limits.max_inodes)
        bi(11, req.tenant_limits.max_pinned_generations.to_int64())
        bi(12, req.tenant_limits.max_lease_turns.to_int64())
        bi(13, req.tenant_limits.max_lease_tokens)
        bi(14, req.tenant_limits.max_lease_ttl_ms)
        bi(15, req.now_utc_s)
        let res = match bind_err {
          Some(e) => Err(e)
          None => exec_stmt_done(self.control_db, st, "insert tenant")
        }
        st.finalize()
        match res {
          Err(e) => return rb_err(e)
          Ok(_) => ()
        }
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO workspaces(tenant_id, workspace_id, authority_generation, kg_generation, kg_graph_digest, kg_ssd_path, kg_ssd_sha256, kg_ram_rel_path, kg_ram_sha256, kg_size_bytes, holder_id, holder_spki_sha256, holder_epoch, durable_anchor_head_hash, stage_enabled, stage_origin_dir, checkpoint_seq, ssd_only, receipt_id, base_bytes, base_inodes, checkpoint_bytes, checkpoint_inodes) VALUES (?1, ?2, 0, 0, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, 0, ?11, ?12, ?13, 0, ?14, ?15, ?16, ?17, 0, 0);",
    ) {
    Err(e) => return rb_err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_workspace") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_workspace") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, req.tenant_id)
      bt(2, req.workspace_id)
      bt(3, kg_digest)
      bt(4, final_kg_path)
      bt(5, kg_ssd_sha)
      bt(6, ram_rel_s)
      bt(7, ram_sha_s)
      bi(8, kg_size)
      bt(9, req.initial_holder_id)
      bt(10, req.initial_holder_spki_sha256)
      bt(11, anchor_hash)
      bi(12, st_en_i)
      bt(13, st_orig_s)
      bi(14, if req.ssd_only { 1L } else { 0L })
      bt(15, receipt_id)
      bi(16, base_bytes)
      bi(17, base_inodes)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert workspace")
      }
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
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_kg_gen0") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_kg_gen0") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, req.tenant_id)
      bt(2, req.workspace_id)
      bt(3, kg_digest)
      bt(4, final_kg_path)
      bt(5, kg_ssd_sha)
      bt(6, ram_rel_s)
      bt(7, ram_sha_s)
      bi(8, kg_size)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert kg_gen0")
      }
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
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "commit_bootstrap_intent") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "commit_bootstrap_intent") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, receipt_id)
      bt(2, anchor_hash)
      bi(3, st_en_i)
      bt(4, st_orig_s)
      bt(5, mpath_s)
      bi(6, mount_dev_id)
      bi(7, mount_mnt_id)
      bt(8, kg_digest)
      bt(9, req.intent_id)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "commit bootstrap_intent")
      }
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
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_bs_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_bs_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, receipt_id)
      bt(2, req.tenant_id)
      bt(3, req.workspace_id)
      bi(4, audit_seq)
      bt(5, input_digest)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert bootstrap receipt")
      }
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

  // Update in-memory registries ONLY for newly created tenant (NEVER overwrite existing!).
  self.next_audit_seq = audit_seq + 1L
  if is_new_tenant {
    self.tenant_uids.set(req.tenant_id, req.registered_uid)
    match verified_mount_opt {
      Some(m) => {
        self.tenant_mounts.set(req.tenant_id, m)
        self.mount_owner_by_path.set(m.mount_path, req.tenant_id)
        if m.expected_dev_id > 0L && m.expected_mnt_id > 0L {
          self.mount_owner_by_dev_mnt.set(
            dev_mnt_key(m.expected_dev_id, m.expected_mnt_id),
            req.tenant_id,
          )
        }
      }
      None => ()
    }
  }
  self.gen_quota_res.set(gen0_key, gen0_res_id)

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
/// Monotonically transfers workspace writer holder authority from
/// `expected_holder_epoch` to `expected_holder_epoch + 1`, bumping
/// `authority_generation` via SQL CAS (`changes() == 1`) and immediately
/// revoking the outgoing holder's leases in `broker` (`DMT-024`, `RB-06`).
pub fn TenantStore::advance_holder_epoch(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  expected_holder_epoch : Int64,
  new_holder_id : String,
  new_holder_spki_sha256 : String,
  now_utc_s : Int64,
  broker : TenantLeaseBroker,
) -> Result[HolderEpochTransferReceipt, TenantStoreError] {
  match validate_scoped_id("new_holder_id", new_holder_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("new_holder_spki_sha256", new_holder_spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if broker.tenant_id != tenant_id ||
    !@ramdisk.constant_time_eq_str(broker.instance_id_hex, self.instance_id_hex) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "LEASE_BROKER_TENANT_MISMATCH",
        "lease broker does not belong to target tenant/instance",
      ),
    )
  }
  match self.verify_canonical_broker_path(tenant_id, broker) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "caller certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
  let now_ms = now_utc_s * 1000L
  let is_ca_transfer = match caller.scope.role {
    @contracts.MasterCa => true
    @contracts.TenantCa => caller.scope.tenant_id == tenant_id
    _ => false
  }
  if is_ca_transfer {
    if !@ramdisk.constant_time_eq_str(
        caller.scope.instance_id_hex,
        self.instance_id_hex,
      ) ||
      now_ms < caller.scope.not_before_ms ||
      now_ms >= caller.scope.not_after_ms ||
      (caller.scope.capability_mask & @contracts.CAP_HOLDER_TRANSFER) !=
      @contracts.CAP_HOLDER_TRANSFER {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "HOLDER_TRANSFER_UNAUTHORIZED",
          "CA lacks valid CAP_HOLDER_TRANSFER authority",
        ),
      )
    }
  } else {
    match
      authorize_tenant_caller(
        caller,
        self.instance_id_hex,
        tenant_id,
        Some(workspace_id),
        self.tenant_uids.get(tenant_id),
        @contracts.CAP_HOLDER_TRANSFER,
        now_ms,
        self.revoked_certs,
      ) {
      Err(e) => return Err(e)
      Ok(_) => ()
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

  let (cur_epoch, cur_spki, cur_auth_gen) = match
    self.load_workspace_holder_state(tenant_id, workspace_id) {
    Err(e) => return Err(e)
    Ok(triple) => triple
  }
  if cur_epoch != expected_holder_epoch {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "STALE_HOLDER_EPOCH",
        "holder transfer expected epoch \{expected_holder_epoch}, live epoch is \{cur_epoch}",
      ),
    )
  }
  if !is_ca_transfer && !@ramdisk.constant_time_eq_str(caller.spki_sha256, cur_spki) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "NOT_ACTIVE_HOLDER",
        "only the active holder or authorized CA may commit holder transfer",
      ),
    )
  }
  let (ok_next, next_epoch) = @proofs.next_generation_if_current(
    expected_holder_epoch,
    cur_epoch,
  )
  if !ok_next {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "STALE_HOLDER_EPOCH",
        "holder epoch overflow or mismatch",
      ),
    )
  }
  let next_auth_gen = cur_auth_gen + 1L
  let receipt_id = "rcpt_xfer_" +
    @ramdisk.sha256_hex(
      tenant_id +
      ":" +
      workspace_id +
      ":epoch" +
      next_epoch.to_string() +
      ":" +
      new_holder_spki_sha256,
    )
  let audit_seq = self.next_audit_seq

  match self.control_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let rb_x = fn(
    e : TenantStoreError,
  ) -> Result[HolderEpochTransferReceipt, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    Err(e)
  }
  match
    self.control_db.prepare(
      "UPDATE workspaces SET holder_id = ?1, holder_spki_sha256 = ?2, holder_epoch = ?3, authority_generation = ?4 WHERE tenant_id = ?5 AND workspace_id = ?6 AND holder_epoch = ?7;",
    ) {
    Err(e) => return rb_x(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "transfer_holder") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "transfer_holder") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, new_holder_id)
      bt(2, new_holder_spki_sha256)
      bi(3, next_epoch)
      bi(4, next_auth_gen)
      bt(5, tenant_id)
      bt(6, workspace_id)
      bi(7, expected_holder_epoch)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "transfer holder epoch")
      }
      st.finalize()
      match res {
        Err(e) => return rb_x(e)
        Ok(_) =>
          if self.control_db.changes() != 1 {
            return rb_x(
              ts_err(
                @contracts.AuthorizationDenied,
                "STALE_HOLDER_EPOCH",
                "concurrent holder epoch change fenced transfer",
              ),
            )
          }
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, ?5, 0, 'holder:transfer', ?6, 0);",
    ) {
    Err(e) => return rb_x(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_xfer_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_xfer_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, receipt_id)
      bt(2, tenant_id)
      bt(3, workspace_id)
      bi(4, audit_seq)
      bi(5, next_epoch)
      bt(6, new_holder_spki_sha256)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert transfer receipt")
      }
      st.finalize()
      match res {
        Err(e) => return rb_x(e)
        Ok(_) => ()
      }
    }
  }
  match self.control_db.exec("COMMIT;") {
    Err(e) => return rb_x(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  self.next_audit_seq = audit_seq + 1L
  // Fence & revoke outgoing holder's leases in the tenant broker immediately.
  match broker.revoke_holder_leases(workspace_id, cur_spki) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok({
    tenant_id,
    workspace_id,
    previous_holder_epoch: expected_holder_epoch,
    next_holder_epoch: next_epoch,
    new_holder_id,
    new_holder_spki_sha256,
    authority_generation: next_auth_gen,
    receipt_id,
  })
}

///|
fn TenantStore::load_workspace_holder_state(
  self : TenantStore,
  tenant_id : String,
  workspace_id : String,
) -> Result[(Int64, String, Int64), TenantStoreError] {
  let st = match
    self.control_db.prepare(
      "SELECT holder_epoch, holder_spki_sha256, authority_generation FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, tenant_id, "load_holder_state") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, workspace_id, "load_holder_state") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "load_holder_state") {
    Err(e) => return Err(e)
    Ok(false) =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not found: " + tenant_id + "/" + workspace_id,
        ),
      )
    Ok(true) => Ok((st.col_int64(0), st.col_text(1), st.col_int64(2)))
  }
}

///|
/// Verifies that `broker` is backed by the canonical confined tenant lease
/// broker database `<state_dir>/tenants/<tenant_id>/lease_broker.sqlite` (`N-1`),
/// preventing a revoked or fenced holder from bypassing fencing via a private
/// foreign-path `TenantLeaseBroker`.
fn TenantStore::verify_canonical_broker_path(
  self : TenantStore,
  tenant_id : String,
  broker : TenantLeaseBroker,
) -> Result[Unit, TenantStoreError] {
  let expected_raw = match tenant_lease_broker_db_path(self.state_dir, tenant_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  // 1. Confined component-by-component O_NOFOLLOW walk from `self.state_dir`
  //    to obtain the live canonical DB file's `(st_dev, st_ino)` (`N-1`).
  let rel = "tenants/" + tenant_id + "/lease_broker.sqlite"
  let (canon_dev_id, canon_ino, base_dev_id) = match
    stat_confined_reg_dev_ino(self.state_dir, rel) {
    Err(e) => return Err(e)
    Ok(triple) => triple
  }
  if canon_dev_id <= 0L || canon_ino <= 0L || canon_dev_id != base_dev_id {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BROKER_PATH_MISMATCH",
        "canonical lease broker DB is not a confined regular file on state_dir device",
      ),
    )
  }
  // 2. Compare the broker handle's open-time `(opened_dev_id, opened_ino)`
  //    against the live canonical file's `(dev_id, ino)`. Defeats post-open
  //    directory move + symlink retarget attacks (`N-1` Round-3 blocker #6).
  if broker.opened_dev_id() <= 0L ||
    broker.opened_ino() <= 0L ||
    canon_dev_id != broker.opened_dev_id() ||
    canon_ino != broker.opened_ino() {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BROKER_PATH_MISMATCH",
        "lease broker open-time file identity (dev=\{broker.opened_dev_id()}, ino=\{broker.opened_ino()}) does not match canonical tenant broker (dev=\{canon_dev_id}, ino=\{canon_ino})",
      ),
    )
  }
  // 3. Compare canonical path string directly against the broker's open-time
  //    canonical `db_path()` WITHOUT re-canonicalizing through post-open symlinks!
  let expected_canon = match @ramdisk.canonicalize_path(expected_raw) {
    Err(_) =>
      return Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "canonical tenant lease broker DB does not exist at " + expected_raw,
        ),
      )
    Ok(p) => p
  }
  if !@ramdisk.constant_time_eq_str(broker.db_path(), expected_canon) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BROKER_PATH_MISMATCH",
        "lease broker DB path '" +
        broker.db_path() +
        "' does not match canonical tenant broker '" +
        expected_canon +
        "'",
      ),
    )
  }
  if @ramdisk.is_symlink(broker.db_path()) {
    return Err(
      ts_err(
        @contracts.LeaseFreshnessDenied,
        "LEASE_BROKER_PATH_MISMATCH",
        "lease broker DB path is a symlink",
      ),
    )
  }
  // 4. Belt-and-suspenders: confirm `expected_canon` still resolves directly
  //    (O_NOFOLLOW) to the identical `(canon_dev_id, canon_ino)`.
  match stat_regular_dev_ino_nofollow(expected_canon) {
    Err(_) =>
      Err(
        ts_err(
          @contracts.LeaseFreshnessDenied,
          "LEASE_BROKER_PATH_MISMATCH",
          "canonical lease broker O_NOFOLLOW re-stat failed",
        ),
      )
    Ok((d2, i2)) =>
      if d2 != canon_dev_id || i2 != canon_ino {
        Err(
          ts_err(
            @contracts.LeaseFreshnessDenied,
            "LEASE_BROKER_PATH_MISMATCH",
            "canonical lease broker inode changed during verification",
          ),
        )
      } else {
        Ok(())
      }
  }
}

///|
/// Verifies BOTH active workspace holder (`holder_epoch`, `holder_spki_sha256`)
/// AND live leaf freshness lease via the canonical `lease_ctx.broker` (`RB-06`,
/// `N-1`, `DMT-016`, `DMT-017`, `DMT-024`). Invoked BEFORE work AND RE-VERIFIED
/// INSIDE the `BEGIN IMMEDIATE ... COMMIT` publishing transaction.
fn TenantStore::verify_writer_holder_and_lease(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  required_cap : UInt64,
  now_ms : Int64,
  lease_ctx : WriteLeaseContext,
) -> Result[(Int64, Int64), TenantStoreError] {
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "writer certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
  match
    authorize_tenant_caller(
      caller,
      self.instance_id_hex,
      tenant_id,
      Some(workspace_id),
      self.tenant_uids.get(tenant_id),
      required_cap,
      now_ms,
      self.revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if lease_ctx.broker.tenant_id != tenant_id ||
    !@ramdisk.constant_time_eq_str(
      lease_ctx.broker.instance_id_hex,
      self.instance_id_hex,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "LEASE_BROKER_TENANT_MISMATCH",
        "write lease broker does not belong to target tenant/instance",
      ),
    )
  }
  match self.verify_canonical_broker_path(tenant_id, lease_ctx.broker) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (live_epoch, live_spki, live_auth_gen) = match
    self.load_workspace_holder_state(tenant_id, workspace_id) {
    Err(e) => return Err(e)
    Ok(triple) => triple
  }
  if live_epoch != lease_ctx.expected_holder_epoch {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "STALE_HOLDER_EPOCH",
        "writer expected holder_epoch \{lease_ctx.expected_holder_epoch}, live epoch is \{live_epoch}",
      ),
    )
  }
  if !@ramdisk.constant_time_eq_str(caller.spki_sha256, live_spki) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "NOT_ACTIVE_HOLDER",
        "caller public key is not the active workspace holder",
      ),
    )
  }
  match
    lease_ctx.broker.verify_lease(
      caller,
      lease_ctx.lease_id,
      tenant_id,
      workspace_id,
      self.tenant_uids.get(tenant_id),
      required_cap,
      now_ms,
      lease_ctx.observed_turns,
      lease_ctx.observed_tokens,
      live_auth_gen,
    ) {
    Err(e) => return Err(e)
    Ok(_) => Ok((live_epoch, live_auth_gen))
  }
}

///|
/// Queries a workspace's committed handoff and genesis state (`DMT-026`):
/// returns the active holder, holder epoch, authority generation, and verified
/// 64-hex genesis anchor immediately after bootstrap without requiring any
/// ingest or synthetic event.
pub fn TenantStore::query_handoff(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  now_ms : Int64,
) -> Result[WorkspaceHandoffView, TenantStoreError] {
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "caller certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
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
      "SELECT holder_id, holder_spki_sha256, holder_epoch, authority_generation, durable_anchor_head_hash, stage_enabled, stage_origin_dir, kg_generation, kg_graph_digest, checkpoint_seq FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, tenant_id, "query_handoff") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, workspace_id, "query_handoff") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "query_handoff") {
    Err(e) => return Err(e)
    Ok(false) =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not found: " + tenant_id + "/" + workspace_id,
        ),
      )
    Ok(true) => ()
  }
  let stage_en = st.col_int64(5) != 0L
  let stage_orig = st.col_text(6)
  Ok({
    tenant_id,
    workspace_id,
    holder_id: st.col_text(0),
    holder_spki_sha256: st.col_text(1),
    holder_epoch: st.col_int64(2),
    authority_generation: st.col_int64(3),
    durable_anchor_head_hash: st.col_text(4),
    stage_status: if stage_en {
      StageEnabled(stage_orig)
    } else {
      StageDisabled
    },
    kg_generation: st.col_int64(7),
    kg_graph_digest: st.col_text(8),
    checkpoint_seq: st.col_int64(9),
  })
}

///|
/// Executes a workspace checkpoint (`DMT-025`, `DMT-026`, `DMT-028`, `RB-06`, `RB-16`):
/// - Enforces active workspace holder + verified freshness lease BOTH pre-write
///   AND re-verified INSIDE the `BEGIN IMMEDIATE ... COMMIT` publishing transaction.
/// - Enforces `caller.scope.limits` on `(tenant_id, caller.session_id)` BEFORE
///   writing any checkpoint artifact.
/// - When no staging origin was supplied (`stage=disabled`), returns exact
///   `"STAGE_NOT_CONFIGURED"` error identifying the required origin.
pub fn TenantStore::checkpoint_workspace(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  now_utc_s : Int64,
  lease_ctx : WriteLeaseContext,
) -> Result[WorkspaceCheckpointReceipt, TenantStoreError] {
  let now_ms = now_utc_s * 1000L
  let (holder_epoch, _) = match
    self.verify_writer_holder_and_lease(
      caller,
      tenant_id,
      workspace_id,
      @contracts.CAP_CHECKPOINT,
      now_ms,
      lease_ctx,
    ) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  match
    self.quotas.ensure_session_limits(
      tenant_id,
      caller.session_id,
      caller.scope.limits,
      strict_leaf=caller.scope.role == @contracts.SessionLeaf,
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
      let bres = match bind_text_checked(st, 1, tenant_id, "ckpt_select") {
        Err(e) => Err(e)
        Ok(_) => bind_text_checked(st, 2, workspace_id, "ckpt_select")
      }
      match bres {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      match step_row_or_done(self.control_db, st, "ckpt_select") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(false) => {
          st.finalize()
          return Err(
            ts_err(
              @contracts.InvalidInput,
              "WORKSPACE_NOT_FOUND",
              "workspace not found: " + tenant_id + "/" + workspace_id,
            ),
          )
        }
        Ok(true) => ()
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
  let ckpt_body = @ramdisk.json_kv_obj([
    ("tenant_id", @ramdisk.json_quote(tenant_id)),
    ("workspace_id", @ramdisk.json_quote(workspace_id)),
    ("checkpoint_seq", next_seq.to_string()),
    ("holder_epoch", holder_epoch.to_string()),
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
  // Reserve quota BEFORE writing checkpoint file to disk (`RB-16`).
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
  let ckpt_dir = @ramdisk.path_join(ws_dir, "checkpoints")
  match @ramdisk.mkdir_p(ckpt_dir, mode=0o700) {
    Err(e) => {
      ignore(self.quotas.release(ckpt_res_id))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let ckpt_path = @ramdisk.path_join(
    ckpt_dir,
    "ckpt_" + next_seq.to_string() + ".json",
  )
  match @ramdisk.write_file_atomic(ckpt_path, ckpt_body, mode=0o600) {
    Err(e) => {
      ignore(self.quotas.release(ckpt_res_id))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let receipt_id = "rcpt_ckpt_" +
    @ramdisk.sha256_hex(
      tenant_id +
      ":" +
      workspace_id +
      ":" +
      next_seq.to_string() +
      ":" +
      manifest_digest,
    )
  let audit_seq = self.next_audit_seq

  match self.control_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => {
      ignore(@ramdisk.remove_file(ckpt_path))
      ignore(self.quotas.release(ckpt_res_id))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let rb_ckpt = fn(
    e : TenantStoreError,
  ) -> Result[WorkspaceCheckpointReceipt, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    ignore(@ramdisk.remove_file(ckpt_path))
    ignore(self.quotas.release(ckpt_res_id))
    Err(e)
  }
  // RB-06: RE-VERIFY active holder epoch AND fresh lease INSIDE the publishing transaction!
  let (live_epoch, _) = match
    self.verify_writer_holder_and_lease(
      caller,
      tenant_id,
      workspace_id,
      @contracts.CAP_CHECKPOINT,
      now_ms,
      lease_ctx,
    ) {
    Err(e) => return rb_ckpt(e)
    Ok(pair) => pair
  }
  match
    self.control_db.prepare(
      "UPDATE workspaces SET checkpoint_seq = ?1, checkpoint_bytes = checkpoint_bytes + ?2, checkpoint_inodes = checkpoint_inodes + 1 WHERE tenant_id = ?3 AND workspace_id = ?4 AND holder_epoch = ?5 AND holder_spki_sha256 = ?6;",
    ) {
    Err(e) => return rb_ckpt(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "update_ckpt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "update_ckpt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bi(1, next_seq)
      bi(2, ckpt_bytes)
      bt(3, tenant_id)
      bt(4, workspace_id)
      bi(5, live_epoch)
      bt(6, caller.spki_sha256)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "update checkpoint_seq")
      }
      st.finalize()
      match res {
        Err(e) => return rb_ckpt(e)
        Ok(_) =>
          if self.control_db.changes() != 1 {
            return rb_ckpt(
              ts_err(
                @contracts.AuthorizationDenied,
                "STALE_HOLDER_EPOCH",
                "holder epoch changed concurrently during checkpoint publish",
              ),
            )
          }
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, ?5, 0, 'workspace:checkpoint', ?6, 0);",
    ) {
    Err(e) => return rb_ckpt(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_ckpt_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_ckpt_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, receipt_id)
      bt(2, tenant_id)
      bt(3, workspace_id)
      bi(4, audit_seq)
      bi(5, live_epoch)
      bt(6, manifest_digest)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert ckpt receipt")
      }
      st.finalize()
      match res {
        Err(e) => return rb_ckpt(e)
        Ok(_) => ()
      }
    }
  }
  match self.control_db.exec("COMMIT;") {
    Err(e) => return rb_ckpt(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  self.next_audit_seq = audit_seq + 1L
  Ok({
    tenant_id,
    workspace_id,
    checkpoint_seq: next_seq,
    holder_epoch: live_epoch,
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
  match bind_text_checked(st, 1, tenant_id, "get_kg_gen") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, workspace_id, "get_kg_gen") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_int64_checked(st, 3, generation, "get_kg_gen") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match step_row_or_done(self.control_db, st, "get_kg_gen") {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) => {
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
    }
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
      let bres = match bind_text_checked(st, 1, tenant_id, "get_active_kg") {
        Err(e) => Err(e)
        Ok(_) => bind_text_checked(st, 2, workspace_id, "get_active_kg")
      }
      match bres {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      match step_row_or_done(self.control_db, st, "get_active_kg") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(false) => {
          st.finalize()
          return Err(
            ts_err(
              @contracts.InvalidInput,
              "WORKSPACE_NOT_FOUND",
              "workspace not found: " + tenant_id + "/" + workspace_id,
            ),
          )
        }
        Ok(true) => ()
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
/// Atomic `kg ingest --hydrate` (`DMT-027`, `RB-06`, `RB-16`):
/// 1. Enforces active workspace holder (`holder_epoch`, `holder_spki_sha256`),
///    verified leaf freshness lease (`lease_ctx`), `session_id == caller.session_id`,
///    and automatic `caller.scope.limits` binding BEFORE any staging file write.
/// 2. Rejects any `OwnerAuthenticated` (Tier-0) node or edge in the snapshot.
/// 3. Pre-checks quota admission BEFORE creating any staging SQLite file, then
///    reserves exact SSD + tmpfs bytes & inodes BEFORE hydrating or committing.
/// 4. Builds & verifies the tenant-scoped `0400` read-only tmpfs projection
///    (re-checking `0400` mode, `sql_open_readonly_at_dirfd`, schema, and
///    recomputed `compute_graph_digest` + byte SHA-256 parity!) BEFORE commit.
/// 5. Inside ONE `BEGIN IMMEDIATE ... COMMIT` publishing transaction, RE-VERIFIES
///    active holder epoch AND live leaf lease, guards `UPDATE workspaces` with
///    `WHERE holder_epoch = ? AND holder_spki_sha256 = ?` (`changes() == 1`),
///    and atomically publishes BOTH SSD and projection pointers.
pub fn TenantStore::kg_ingest_hydrate(
  self : TenantStore,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  snapshot : @ramdisk.KgSnapshotImport,
  session_id : String,
  now_utc_s : Int64,
  lease_ctx : WriteLeaseContext,
  hydrate? : Bool = true,
  fault_point? : IngestFaultPoint = NoIngestFault,
  mount_probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[KgIngestHydrateResult, TenantStoreError] {
  let now_ms = now_utc_s * 1000L
  if session_id != caller.session_id {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_ID_MISMATCH",
        "quota session_id must match authenticated caller.session_id",
      ),
    )
  }
  // 1. RB-06: Enforce active holder + verified freshness lease BEFORE any work!
  match
    self.verify_writer_holder_and_lease(
      caller,
      tenant_id,
      workspace_id,
      @contracts.CAP_KG_INGEST,
      now_ms,
      lease_ctx,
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

  // Bind session limits from caller certificate and pre-check quota BEFORE creating ANY staging file (`RB-16`).
  match
    self.quotas.ensure_session_limits(
      tenant_id,
      caller.session_id,
      caller.scope.limits,
      strict_leaf=caller.scope.role == @contracts.SessionLeaf,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let est_min_bytes = estimate_snapshot_min_bytes(snapshot)
  match
    self.quotas.check_admit(tenant_id, caller.session_id, {
      ..ResourceDelta::zero(),
      bytes: est_min_bytes,
      inodes: 1L,
    }) {
    Err(e) => return Err(e)
    Ok(_) => ()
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

  let (prev_gen, ssd_only) = match
    self.control_db.prepare(
      "SELECT kg_generation, ssd_only FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      let bres = match bind_text_checked(st, 1, tenant_id, "ingest_select_ws") {
        Err(e) => Err(e)
        Ok(_) => bind_text_checked(st, 2, workspace_id, "ingest_select_ws")
      }
      match bres {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(_) => ()
      }
      match step_row_or_done(self.control_db, st, "ingest_select_ws") {
        Err(e) => {
          st.finalize()
          return Err(e)
        }
        Ok(false) => {
          st.finalize()
          return Err(
            ts_err(
              @contracts.InvalidInput,
              "WORKSPACE_NOT_FOUND",
              "workspace not found: " + tenant_id + "/" + workspace_id,
            ),
          )
        }
        Ok(true) => ()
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

  // 2. Prepare new immutable SSD generation in private staging file.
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
        let res = match bind_text_checked(st, 1, workspace_id, "seed_prev_gen") {
          Err(e) => Err(e)
          Ok(_) =>
            match bind_int64_checked(st, 2, prev_gen, "seed_prev_gen") {
              Err(e) => Err(e)
              Ok(_) => exec_stmt_done(work_db, st, "seed prev_gen")
            }
        }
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

  // 3. Reserve EXACT dual tenant + `(tenant, caller.session_id)` quota BEFORE building tmpfs projection!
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
    self.quotas.reserve(tenant_id, caller.session_id, new_res_id, {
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

  // 4. Build & verify `0400` tmpfs projection BEFORE committing generation pointer (`DMT-027`).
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
          !@ramdisk.constant_time_eq_str(
            ram_meta.graph_digest,
            imported_meta.graph_digest,
          ) ||
          !@ramdisk.constant_time_eq_str(
            ram_recomputed,
            imported_meta.graph_digest,
          ) {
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
    fallback_reason = if ssd_only {
      "ssd_only_configured"
    } else {
      "hydrate_disabled"
    }
  }

  // 5. Commit ONE authoritative generation pointer in control WAL while
  //    RE-VERIFYING active holder epoch AND verified leaf freshness lease INSIDE
  //    the `BEGIN IMMEDIATE ... COMMIT` transaction (`RB-06`)!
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
    Err(e) => {
      rollback_staged(mount_reg_opt, final_ram_rel)
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  let rb_ing = fn(
    e : TenantStoreError,
  ) -> Result[KgIngestHydrateResult, TenantStoreError] {
    ignore(self.control_db.exec("ROLLBACK;"))
    rollback_staged(mount_reg_opt, final_ram_rel)
    ignore(@ramdisk.remove_file(final_ssd_path))
    Err(e)
  }
  // RB-06: Mandatory in-transaction re-verification of holder epoch + leaf lease!
  let (live_epoch, _) = match
    self.verify_writer_holder_and_lease(
      caller,
      tenant_id,
      workspace_id,
      @contracts.CAP_KG_INGEST,
      now_ms,
      lease_ctx,
    ) {
    Err(e) => return rb_ing(e)
    Ok(pair) => pair
  }
  // Promote SSD file only after in-transaction holder & lease check succeeds!
  match @ramdisk.atomic_rename(stage_portable_path, final_ssd_path) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  ignore(@ramdisk.fsync_path(ws_dir))

  match
    self.control_db.prepare(
      "UPDATE kg_generations SET retired = 1 WHERE tenant_id = ?1 AND workspace_id = ?2 AND generation = ?3;",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      match bind_text_checked(st, 1, tenant_id, "retire_prev_gen") {
        Err(e) => bind_err = Some(e)
        Ok(_) => ()
      }
      if bind_err is None {
        match bind_text_checked(st, 2, workspace_id, "retire_prev_gen") {
          Err(e) => bind_err = Some(e)
          Ok(_) => ()
        }
      }
      if bind_err is None {
        match bind_int64_checked(st, 3, prev_gen, "retire_prev_gen") {
          Err(e) => bind_err = Some(e)
          Ok(_) => ()
        }
      }
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "retire prev kg gen")
      }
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
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_new_kg_gen") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_new_kg_gen") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, tenant_id)
      bt(2, workspace_id)
      bi(3, next_gen)
      bt(4, imported_meta.graph_digest)
      bt(5, final_ssd_path)
      bt(6, ssd_sha)
      bt(7, ram_rel_s)
      bt(8, ram_sha_s)
      bi(9, size_bytes)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert new kg gen")
      }
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) => ()
      }
    }
  }
  match
    self.control_db.prepare(
      "UPDATE workspaces SET kg_generation = ?1, kg_graph_digest = ?2, kg_ssd_path = ?3, kg_ssd_sha256 = ?4, kg_ram_rel_path = ?5, kg_ram_sha256 = ?6, kg_size_bytes = ?7 WHERE tenant_id = ?8 AND workspace_id = ?9 AND holder_epoch = ?10 AND holder_spki_sha256 = ?11;",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "publish_ws_kg_ptr") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "publish_ws_kg_ptr") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bi(1, next_gen)
      bt(2, imported_meta.graph_digest)
      bt(3, final_ssd_path)
      bt(4, ssd_sha)
      bt(5, ram_rel_s)
      bt(6, ram_sha_s)
      bi(7, size_bytes)
      bt(8, tenant_id)
      bt(9, workspace_id)
      bi(10, live_epoch)
      bt(11, caller.spki_sha256)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "publish workspace kg ptr")
      }
      st.finalize()
      match res {
        Err(e) => return rb_ing(e)
        Ok(_) =>
          if self.control_db.changes() != 1 {
            return rb_ing(
              ts_err(
                @contracts.AuthorizationDenied,
                "STALE_HOLDER_EPOCH",
                "holder epoch changed concurrently during KG publication",
              ),
            )
          }
      }
    }
  }
  match
    self.control_db.prepare(
      "INSERT INTO audit_receipts(receipt_id, tenant_id, workspace_id, sequence, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, 1, ?5, 0, 'kg:ingest_hydrate', ?6, 0);",
    ) {
    Err(e) => return rb_ing(ts_from_ramdisk_err(e))
    Ok(st) => {
      let mut bind_err : TenantStoreError? = None
      let bt = fn(idx : Int, v : String) {
        if bind_err is None {
          match bind_text_checked(st, idx, v, "insert_kg_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      let bi = fn(idx : Int, v : Int64) {
        if bind_err is None {
          match bind_int64_checked(st, idx, v, "insert_kg_receipt") {
            Err(e) => bind_err = Some(e)
            Ok(_) => ()
          }
        }
      }
      bt(1, receipt_id)
      bt(2, tenant_id)
      bt(3, workspace_id)
      bi(4, audit_seq)
      bi(5, live_epoch)
      bt(6, imported_meta.graph_digest)
      let res = match bind_err {
        Some(e) => Err(e)
        None => exec_stmt_done(self.control_db, st, "insert kg ingest receipt")
      }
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
  self.maybe_reclaim_retired_generation(
    tenant_id,
    workspace_id,
    prev_gen,
    mount_probe,
  )

  Ok({
    tenant_id,
    workspace_id,
    generation: next_gen,
    holder_epoch: live_epoch,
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
      match bind_text_checked(st, 1, tenant_id, "reclaim_gen") {
        Ok(_) =>
          match bind_text_checked(st, 2, workspace_id, "reclaim_gen") {
            Ok(_) =>
              match bind_int64_checked(st, 3, generation, "reclaim_gen") {
                Ok(_) =>
                  ignore(exec_stmt_done(self.control_db, st, "reclaim_gen"))
                Err(_) => ()
              }
            Err(_) => ()
          }
        Err(_) => ()
      }
      st.finalize()
    }
    Err(_) => ()
  }
}

///|
/// Pins one committed KG generation for a tenant leaf reader WITHOUT acquiring
/// the workspace writer lock (`DMT-028`, `DMT-012`, `DMT-013`, `RB-16`).
///
/// - Verifies `session_id == caller.session_id` and automatically enforces
///   `caller.scope.limits` on `(caller.scope.tenant_id, caller.session_id)`.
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
  if session_id != caller.session_id {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_ID_MISMATCH",
        "quota session_id must match authenticated caller.session_id",
      ),
    )
  }
  match self.is_cert_revoked_durable(caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(true) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "CERT_REVOKED",
          "caller certificate is revoked",
        ),
      )
    Ok(false) => ()
  }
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

  // 3. RB-16: Bind caller.scope.limits onto `(caller.scope.tenant_id, caller.session_id)`
  //    and enforce dual tenant + session `max_pinned_generations` ceiling BEFORE opening!
  let quota_tenant = caller.scope.tenant_id
  match
    self.quotas.ensure_session_limits(
      quota_tenant,
      caller.session_id,
      caller.scope.limits,
      strict_leaf=caller.scope.role == @contracts.SessionLeaf,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rseq = self.next_reader_seq
  self.next_reader_seq = rseq + 1L
  let reader_id = "rdr_" + rseq.to_string()
  let res_id = "pin:" +
    quota_tenant +
    ":" +
    caller.session_id +
    ":" +
    reader_id
  match
    self.quotas.reserve(quota_tenant, caller.session_id, res_id, {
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
    session_id: caller.session_id,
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
