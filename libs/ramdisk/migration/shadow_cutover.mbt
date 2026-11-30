///|
/// Dreamscape v0.2.0 -> v0.3.0 deterministic shadow migration & crash-injection
/// model (`DMT-021`, `DMT-029`).
///
/// NOTE (`RB-02`): `DurableTreeStore` and `MigrationEngine` are the
/// deterministic unit-test & multi-boundary crash-simulation model. The
/// production on-disk POSIX filesystem migration and cutover path consumed by
/// `libs/ramdisk/cmd/` lives in `fs_cutover.mbt` (`execute_filesystem_shadow_cutover`,
/// `read_active_format_mode_from_disk`, `read_active_format_mode_from_disk_strict`,
/// `is_v030_cutover_active_on_disk`, `enforce_post_cutover_legacy_guard_on_disk`).
/// Both paths verify X.509 credentials strictly via `@pki.VerifierTrustContext::verify_chain`
/// and real RFC 8032 PureEdDSA PoP (`@pki.ed25519_verify_strict`) — zero caller
/// trust Booleans are accepted.

///|
#derive(Eq, Debug)
pub(all) enum AuthorityFormatMode {
  V020Active
  V030Active
}

///|
pub fn AuthorityFormatMode::label(self : AuthorityFormatMode) -> String {
  match self {
    V020Active => FORMAT_VERSION_V020
    V030Active => FORMAT_VERSION_V030
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MigrationFaultPoint {
  NoFault
  FailAfterQuiesceCheck
  FailDuringWorkspaceImport(Int)
  FailBeforeShadowManifestFsync
  FailAfterShadowManifestDurable
  FailDuringProjectionRebuild(Int)
  FailBeforeMarkerTempWrite
  FailAfterMarkerTempWriteBeforeAtomicRename
  FailAfterAtomicRenameBeforeCleanup
}

///|
#derive(Eq, Debug)
pub(all) enum K15MigrationOrigin {
  PreservedLegacyHead
  AnchoredGenesis
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceParityRecord {
  workspace_id : String
  tenant_id : String
  authority_present : Bool
  authority_digest_hex : String
  authority_generation : Int64
  kg_present : Bool
  kg_digest_hex : String
  kg_graph_digest_hex : String
  kg_node_count : Int
  kg_edge_count : Int
  k15_origin : K15MigrationOrigin
  k15_payload_digest_hex : String
  k15_head_hash : String
  k15_holder_id : String
  k15_holder_epoch : Int64
  stage_enabled : Bool
  stage_origin_dir : String
  stage_reg_digest_hex : String
  checkpoint_count : Int
  checkpoints_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct RebuiltProjection {
  tenant_id : String
  workspace_id : String
  storage_origin : String
  projection_path : String
  mode_octal : Int
  tier0_stripped : Bool
  mount_dev_id : Int64
  derived_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct TenantBrokerState {
  tenant_id : String
  broker_id : String
  lifecycle_epoch : Int64
  active_lease_ids : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct TenantIssuerBinding {
  tenant_id : String
  issuer_id : String
  opaque_vault_handle_id : String
  public_key_hex : String
  cert_fingerprint_hex : String
  path_len : Int
}

///|
#derive(Eq, Debug)
pub(all) struct TenantWorkspaceState {
  tenant_id : String
  workspace_id : String
  ssd_root_path : String
  parity : WorkspaceParityRecord
  projection : RebuiltProjection
}

///|
#derive(Eq, Debug)
pub(all) struct TenantNamespaceState {
  tenant_id : String
  broker : TenantBrokerState
  issuer : TenantIssuerBinding
  mount_path : String
  mount_dev_id : Int64
  limits : @contracts.TenantLimits
  workspaces : Map[String, TenantWorkspaceState]
}

///|
#derive(Eq, Debug)
pub(all) struct ExcludedLegacySummary {
  owner_hmac_key_excluded : Bool
  consumed_nonces_excluded : Int
  legacy_broker_key_excluded : Bool
  legacy_leases_excluded : Int
  legacy_projections_rebuilt_from_ssd : Int
}

///|
#derive(Eq, Debug)
pub(all) struct CutoverMarker {
  format_version : String
  instance_id_hex : String
  source_state_dir : String
  source_snapshot_digest_hex : String
  default_tenant_id : String
  default_broker_id : String
  default_mount_path : String
  default_mount_dev_id : Int64
  cutover_epoch : Int64
  workspace_parity : Array[WorkspaceParityRecord]
  rebuilt_projections : Array[RebuiltProjection]
  excluded : ExcludedLegacySummary
  marker_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct ShadowImportProgress {
  instance_id_hex : String
  source_state_dir : String
  source_snapshot_digest_hex : String
  imported_workspace_ids : Array[String]
  manifest_durable : Bool
  projections_rebuilt : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct MigrationResult {
  active_mode : AuthorityFormatMode
  marker : CutoverMarker
  resumed_from_shadow : Bool
  imported_workspace_count : Int
  projections : Array[RebuiltProjection]
  excluded : ExcludedLegacySummary
}

///|
#derive(Eq, Debug)
pub(all) struct RecoveryReport {
  active_mode : AuthorityFormatMode
  cutover_complete : Bool
  orphan_temp_marker_cleaned : Bool
  shadow_resumable : Bool
  verified_workspace_count : Int
  marker_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct OwnerReviewedExportRestore {
  owner_principal : String
  export_digest_hex : String
  current_v030_state_digest_hex : String
  restore_target_snapshot_digest_hex : String
  approval_receipt_id : String
  approved_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct NamedTenantBootstrapRequest {
  tenant_id : String
  workspace_id : String
  holder_id : String
  mount_path : String
  mount_dev_id : Int64
  mount_is_tmpfs : Bool
  mount_noswap : Bool
  mount_is_private : Bool
  mount_symlink_free : Bool
  origin_dir : String?
  issuer_vault_handle_id : String
  issuer_public_key_hex : String
  limits : @contracts.TenantLimits
}

///|
#derive(Eq, Debug)
pub(all) struct OwnerCrossTenantMigrationApproval {
  owner_principal : String
  source_tenant_id : String
  target_tenant_id : String
  workspace_id : String
  workspace_digest_hex : String
  approved_at_ms : Int64
}

///|
/// Server-side v0.3.0 freshness lease record bound to `(tenant, workspace,
/// cert_sha256_hex)` and evaluated strictly server-side (never caller Booleans).
#derive(Eq, Debug)
pub(all) struct ActiveV030Lease {
  lease_id : String
  tenant_id : String
  workspace_id : String
  cert_sha256_hex : String
  expires_ms : Int64
  max_turns : Int
  mut used_turns : Int
  mut fenced : Bool
}

///|
/// Build canonical request PoP payload binding `(tenant_id, workspace_id, action,
/// request_nonce)` signed under `@pki.DOMAIN_REQUEST_V1`.
pub fn canonical_mutation_pop_payload(
  tenant_id : String,
  workspace_id : String,
  action : String,
  request_nonce : String,
) -> Bytes {
  str_to_utf8(
    "dreamscape.mutation.v030|" +
    len_prefixed(tenant_id) +
    "|" +
    len_prefixed(workspace_id) +
    "|" +
    len_prefixed(action) +
    "|" +
    len_prefixed(request_nonce),
  )
}

///|
/// Sign a canonical mutation PoP payload with the session leaf's real Ed25519
/// seed over `@pki.DOMAIN_REQUEST_V1`, returning `(pop_payload, pop_signature)`.
pub fn sign_mutation_pop_with_seed(
  leaf_seed : Bytes,
  tenant_id : String,
  workspace_id : String,
  action : String,
  request_nonce : String,
) -> Result[(Bytes, Bytes), MigrationError] {
  let payload = canonical_mutation_pop_payload(
    tenant_id, workspace_id, action, request_nonce,
  )
  let preimage = match
    @pki.build_domain_preimage(@pki.DOMAIN_REQUEST_V1, payload) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match @pki.ed25519_sign(leaf_seed, preimage) {
    Ok(sig) => Ok((payload, sig))
    Err(e) => Err(pki_err_to_migration(e))
  }
}

///|
pub fn bytes_has_prefix(haystack : Bytes, prefix : Bytes) -> Bool {
  if prefix.length() > haystack.length() {
    return false
  }
  for i = 0; i < prefix.length(); i = i + 1 {
    if haystack[i] != prefix[i] {
      return false
    }
  }
  true
}

///|
#derive(Eq, Debug)
pub(all) enum MutationCredential {
  LegacyHmacOwnerAck(String, String, String) // nonce, signature_hex, action_label
  LegacyV02Lease(String, String, String) // lease_id, workspace_id, hmac_hex
  LegacyHmacAndLease(String, String, String, String) // nonce, hmac_sig, lease_id, lease_hmac
  /// Cryptographically verified X.509 v3 DER chain + real PureEdDSA PoP (`RB-02`):
  ///   - `chain_ders`: ordered DER chain `[leaf, ..., pinned_master]` verified
  ///     via `@pki.VerifierTrustContext::verify_chain`.
  ///   - `pop_payload`: canonical request bytes binding `(tenant, workspace, action)`.
  ///   - `pop_signature`: 64-byte PureEdDSA signature verified via `@pki.ed25519_verify_strict`.
  ///   - `active_lease_id`: opaque lease ID verified server-side against `ActiveV030Lease`.
  X509VerifiedLeaf(Array[Bytes], Bytes, Bytes, String?)
}

///|
/// Deterministic in-memory crash-injectable store modeling un-fsynced temp
/// buffers vs fsynced files and an atomic rename cutover pointer for unit tests
/// (`RB-02`: production POSIX disk I/O lives in `fs_cutover.mbt`).
pub struct DurableTreeStore {
  priv pending_unfsynced : Map[String, String]
  priv durable_files : Map[String, String]
  priv mut temp_marker_durable : CutoverMarker?
  priv mut active_marker : CutoverMarker?
  priv mut crash_count : Int
}

///|
pub fn DurableTreeStore::new() -> DurableTreeStore {
  {
    pending_unfsynced: Map([]),
    durable_files: Map([]),
    temp_marker_durable: None,
    active_marker: None,
    crash_count: 0,
  }
}

///|
pub fn DurableTreeStore::stage_write(
  self : DurableTreeStore,
  path : String,
  content : String,
) -> Unit {
  self.pending_unfsynced.set(path, content)
}

///|
pub fn DurableTreeStore::fsync_path(
  self : DurableTreeStore,
  path : String,
) -> Unit {
  match self.pending_unfsynced.get(path) {
    Some(content) => {
      self.durable_files.set(path, content)
      self.pending_unfsynced.remove(path)
    }
    None => ()
  }
}

///|
pub fn DurableTreeStore::fsync_all(self : DurableTreeStore) -> Unit {
  let keys : Array[String] = []
  self.pending_unfsynced.each(fn(k, _v) { keys.push(k) })
  for k in keys {
    self.fsync_path(k)
  }
}

///|
pub fn DurableTreeStore::write_and_fsync_temp_marker(
  self : DurableTreeStore,
  marker : CutoverMarker,
) -> Unit {
  self.durable_files.set(FORMAT_MARKER_TMP_PATH, marker.marker_digest_hex)
  self.temp_marker_durable = Some(marker)
}

///|
pub fn DurableTreeStore::atomic_rename_temp_marker(
  self : DurableTreeStore,
) -> Result[Unit, MigrationError] {
  match self.temp_marker_durable {
    Some(marker) => {
      self.active_marker = Some(marker)
      self.durable_files.set(FORMAT_MARKER_PATH, marker.marker_digest_hex)
      self.durable_files.remove(FORMAT_MARKER_TMP_PATH)
      self.temp_marker_durable = None
      Ok(())
    }
    None =>
      Err(
        err_runtime(
          "MISSING_TEMP_CUTOVER_MARKER",
          "Cannot perform atomic cutover rename without a fsynced temporary marker.",
        ),
      )
  }
}

///|
/// Simulate abrupt power loss / SIGKILL: drops all un-fsynced writes while
/// preserving fsynced files and the atomically published marker (if renamed).
pub fn DurableTreeStore::simulate_crash(self : DurableTreeStore) -> Unit {
  self.pending_unfsynced.clear()
  self.crash_count = self.crash_count + 1
}

///|
pub fn DurableTreeStore::read_durable(
  self : DurableTreeStore,
  path : String,
) -> String? {
  self.durable_files.get(path)
}

///|
pub fn DurableTreeStore::has_temp_marker(self : DurableTreeStore) -> Bool {
  self.temp_marker_durable is Some(_) ||
  self.durable_files.get(FORMAT_MARKER_TMP_PATH) is Some(_)
}

///|
pub fn DurableTreeStore::clear_temp_marker(self : DurableTreeStore) -> Unit {
  self.temp_marker_durable = None
  self.durable_files.remove(FORMAT_MARKER_TMP_PATH)
}

///|
pub fn DurableTreeStore::active_marker(
  self : DurableTreeStore,
) -> CutoverMarker? {
  self.active_marker
}

///|
pub fn DurableTreeStore::remove_prefix(
  self : DurableTreeStore,
  prefix : String,
) -> Int {
  let to_drop : Array[String] = []
  self.durable_files.each(fn(k, _v) {
    if k.has_prefix(prefix) {
      to_drop.push(k)
    }
  })
  for k in to_drop {
    self.durable_files.remove(k)
  }
  let pend_drop : Array[String] = []
  self.pending_unfsynced.each(fn(k, _v) {
    if k.has_prefix(prefix) {
      pend_drop.push(k)
    }
  })
  for k in pend_drop {
    self.pending_unfsynced.remove(k)
  }
  to_drop.length()
}

///|
pub fn DurableTreeStore::durable_keys(self : DurableTreeStore) -> Array[String] {
  let keys : Array[String] = []
  self.durable_files.each(fn(k, _v) { keys.push(k) })
  keys
}

///|
/// Adversarial corruption helper used strictly in tests to verify fail-closed
/// tamper detection during post-cutover crash recovery.
pub fn DurableTreeStore::inject_tamper_for_test(
  self : DurableTreeStore,
  path : String,
  corrupted_content : String,
) -> Unit {
  self.durable_files.set(path, corrupted_content)
}

///|
pub fn DurableTreeStore::crash_count(self : DurableTreeStore) -> Int {
  self.crash_count
}

///|
fn compute_checkpoints_digest(ckpts : Array[LegacyCheckpointRecord]) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("dreamscape.ckpts.v030|")
  sb.write_string(ckpts.length().to_string())
  for c in ckpts {
    sb.write_char('|')
    sb.write_string(len_prefixed(c.checkpoint_id))
    sb.write_char(':')
    sb.write_string(c.digest_hex)
    sb.write_char(':')
    sb.write_string(c.created_at_ms.to_string())
  }
  sha256_hex(sb.to_string())
}

///|
fn compute_k15_genesis_anchor(
  instance_id_hex : String,
  tenant_id : String,
  workspace_id : String,
  holder_id : String,
) -> String {
  sha256_hex(
    "dreamscape.k15.genesis.v030|" +
    len_prefixed(K15_GENESIS_PARENT_SENTINEL) +
    "|" +
    len_prefixed(instance_id_hex) +
    "|" +
    len_prefixed(tenant_id) +
    "|" +
    len_prefixed(workspace_id) +
    "|" +
    len_prefixed(holder_id) +
    "|0",
  )
}

///|
pub fn compute_cutover_marker_digest(
  format_version : String,
  instance_id_hex : String,
  source_state_dir : String,
  source_snapshot_digest_hex : String,
  default_tenant_id : String,
  default_broker_id : String,
  default_mount_path : String,
  default_mount_dev_id : Int64,
  cutover_epoch : Int64,
  workspace_parity : Array[WorkspaceParityRecord],
  rebuilt_projections : Array[RebuiltProjection],
  excluded : ExcludedLegacySummary,
) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("dreamscape.cutover.marker.v030|")
  sb.write_string(len_prefixed(format_version))
  sb.write_char('|')
  sb.write_string(len_prefixed(instance_id_hex))
  sb.write_char('|')
  sb.write_string(len_prefixed(source_state_dir))
  sb.write_char('|')
  sb.write_string(len_prefixed(source_snapshot_digest_hex))
  sb.write_char('|')
  sb.write_string(len_prefixed(default_tenant_id))
  sb.write_char('|')
  sb.write_string(len_prefixed(default_broker_id))
  sb.write_char('|')
  sb.write_string(len_prefixed(default_mount_path))
  sb.write_char('|')
  sb.write_string(default_mount_dev_id.to_string())
  sb.write_char('|')
  sb.write_string(cutover_epoch.to_string())
  sb.write_char('|')
  sb.write_string(json_bool(excluded.owner_hmac_key_excluded))
  sb.write_char(':')
  sb.write_string(excluded.consumed_nonces_excluded.to_string())
  sb.write_char(':')
  sb.write_string(json_bool(excluded.legacy_broker_key_excluded))
  sb.write_char(':')
  sb.write_string(excluded.legacy_leases_excluded.to_string())
  sb.write_char('|')
  sb.write_string(workspace_parity.length().to_string())
  for p in workspace_parity {
    sb.write_char('|')
    sb.write_string(len_prefixed(p.tenant_id))
    sb.write_char('/')
    sb.write_string(len_prefixed(p.workspace_id))
    sb.write_char(':')
    sb.write_string(p.authority_digest_hex)
    sb.write_char(':')
    sb.write_string(p.kg_digest_hex)
    sb.write_char(':')
    sb.write_string(p.kg_graph_digest_hex)
    sb.write_char(':')
    sb.write_string(p.k15_payload_digest_hex)
    sb.write_char(':')
    sb.write_string(p.k15_head_hash)
    sb.write_char(':')
    sb.write_string(p.stage_reg_digest_hex)
    sb.write_char(':')
    sb.write_string(p.checkpoints_digest_hex)
  }
  sb.write_char('|')
  sb.write_string(rebuilt_projections.length().to_string())
  for proj in rebuilt_projections {
    sb.write_char('|')
    sb.write_string(len_prefixed(proj.workspace_id))
    sb.write_char(':')
    sb.write_string(len_prefixed(proj.storage_origin))
    sb.write_char(':')
    sb.write_string(proj.derived_digest_hex)
  }
  sha256_hex(sb.to_string())
}

///|
fn tenant_ws_auth_path(tenant_id : String, ws_id : String) -> String {
  "tenants/" + tenant_id + "/workspaces/" + ws_id + "/authority.sqlite"
}

///|
fn tenant_ws_kg_path(tenant_id : String, ws_id : String) -> String {
  "tenants/" + tenant_id + "/workspaces/" + ws_id + "/kg.sqlite"
}

///|
fn tenant_ws_k15_path(tenant_id : String, ws_id : String) -> String {
  "tenants/" + tenant_id + "/workspaces/" + ws_id + "/k15_events.json"
}

///|
fn shadow_ws_auth_path(ws_id : String) -> String {
  SHADOW_ROOT_DIR + "/tenants/default/workspaces/" + ws_id + "/authority.sqlite"
}

///|
fn shadow_ws_kg_path(ws_id : String) -> String {
  SHADOW_ROOT_DIR + "/tenants/default/workspaces/" + ws_id + "/kg.sqlite"
}

///|
fn shadow_ws_k15_path(ws_id : String) -> String {
  SHADOW_ROOT_DIR + "/tenants/default/workspaces/" + ws_id + "/k15_events.json"
}

///|
fn shadow_ws_meta_path(ws_id : String) -> String {
  SHADOW_ROOT_DIR + "/tenants/default/workspaces/" + ws_id + "/meta.digest"
}

///|
fn validate_owner_snapshot_approval(
  approval : OwnerSnapshotApproval,
  source_state_dir : String,
  snapshot_digest_hex : String,
  instance_id_hex : String,
) -> Result[Unit, MigrationError] {
  if approval.owner_principal.length() == 0 {
    return Err(
      err_auth(
        "MISSING_OWNER_PRINCIPAL",
        "Owner snapshot approval requires a verified owner principal.",
      ),
    )
  }
  if approval.source_state_dir != source_state_dir {
    return Err(
      err_auth(
        "OWNER_APPROVAL_SOURCE_MISMATCH",
        "Owner snapshot approval is bound to a different v0.2.0 state directory.",
      ),
    )
  }
  if !is_valid_hex128(approval.instance_id_hex) ||
    !constant_time_eq_str(approval.instance_id_hex, instance_id_hex) {
    return Err(
      err_auth(
        "OWNER_APPROVAL_INSTANCE_MISMATCH",
        "Owner snapshot approval does not match the target Dreamscape instance ID.",
      ),
    )
  }
  if !is_valid_sha256_hex(approval.snapshot_digest_hex) ||
    !constant_time_eq_str(approval.snapshot_digest_hex, snapshot_digest_hex) {
    return Err(
      err_auth(
        "OWNER_APPROVAL_DIGEST_MISMATCH",
        "Owner snapshot approval digest does not match the verified v0.2.0 snapshot.",
      ),
    )
  }
  if approval.approved_at_ms <= 0L {
    return Err(
      err_invalid(
        "INVALID_APPROVAL_TIMESTAMP",
        "Owner snapshot approval timestamp must be positive.",
      ),
    )
  }
  Ok(())
}

///|
fn revalidate_private_mount(
  mount_opt : LegacyMountRecord?,
  allow_ssd_fallback : Bool,
) -> Result[(Bool, String, Int64), MigrationError] {
  match mount_opt {
    None =>
      if allow_ssd_fallback {
        Ok((false, "", 0L))
      } else {
        Err(
          err_runtime(
            "MOUNT_REVALIDATION_FAILED",
            "No private tmpfs mount available for projection rebuild and SSD fallback not enabled.",
          ),
        )
      }
    Some(m) => {
      let valid = is_valid_abs_path(m.mount_path) &&
        m.dev_id > 0L &&
        m.is_tmpfs &&
        m.noswap &&
        m.is_private &&
        m.symlink_free &&
        m.block_occupancy_pct >= 0 &&
        m.block_occupancy_pct < MOUNT_CUTOVER_PCT &&
        m.inode_occupancy_pct >= 0 &&
        m.inode_occupancy_pct < MOUNT_CUTOVER_PCT
      if valid {
        Ok((true, m.mount_path, m.dev_id))
      } else if allow_ssd_fallback {
        Ok((false, "", 0L))
      } else {
        Err(
          err_runtime(
            "MOUNT_REVALIDATION_FAILED",
            "Legacy mount failed v0.3.0 private tmpfs+noswap+non-symlink revalidation.",
          ),
        )
      }
    }
  }
}

///|
fn default_tenant_limits() -> @contracts.TenantLimits {
  {
    max_bytes: 67_108_864L,
    max_inodes: 4_096L,
    max_pinned_generations: 16,
    max_lease_turns: 50,
    max_lease_tokens: 200_000L,
    max_lease_ttl_ms: 1_800_000L,
  }
}

///|
/// Deterministic unit-test & crash-injection Dreamscape v0.2.0 -> v0.3.0
/// Migration & Cutover Engine (`RB-02`: real POSIX on-disk cutover lives in
/// `fs_cutover.mbt`).
pub struct MigrationEngine {
  instance_id_hex : String
  store : DurableTreeStore
  audit : AuditReceiptLog
  priv mut mode : AuthorityFormatMode
  priv mut quiesced_for_migration : Bool
  priv mut shadow_progress : ShadowImportProgress?
  priv mut post_cutover_write_count : Int64
  priv trust_epoch : Int64
  priv mut cutover_epoch : Int64
  priv tenants : Map[String, TenantNamespaceState]
  priv default_issuer_vault_handle : String
  priv default_issuer_public_key_hex : String
  priv mut verifier_ctx : @pki.VerifierTrustContext?
  priv revoked_cert_sha256 : Map[String, Bool]
  priv v030_leases : Map[String, ActiveV030Lease]
}

///|
pub fn MigrationEngine::new(
  instance_id_hex : String,
  default_issuer_vault_handle : String,
  default_issuer_public_key_hex : String,
) -> Result[MigrationEngine, MigrationError] {
  if !is_valid_hex128(instance_id_hex) {
    return Err(
      err_invalid(
        "INVALID_INSTANCE_ID",
        "Dreamscape instance_id_hex must be 32 lowercase hex characters.",
      ),
    )
  }
  if default_issuer_vault_handle.length() == 0 ||
    contains_prohibited_secret_material(default_issuer_vault_handle) {
    return Err(
      err_invalid(
        "INVALID_VAULT_HANDLE",
        "Default tenant issuer must reference an opaque vault handle with zero private material.",
      ),
    )
  }
  if !is_valid_sha256_hex(default_issuer_public_key_hex) {
    return Err(
      err_invalid(
        "INVALID_PUBLIC_KEY_HEX",
        "Default tenant issuer public key must be 64 lowercase hex characters (32 Ed25519 octets).",
      ),
    )
  }
  Ok({
    instance_id_hex,
    store: DurableTreeStore::new(),
    audit: AuditReceiptLog::new(),
    mode: V020Active,
    quiesced_for_migration: false,
    shadow_progress: None,
    post_cutover_write_count: 0L,
    trust_epoch: 1L,
    cutover_epoch: 0L,
    tenants: Map([]),
    default_issuer_vault_handle,
    default_issuer_public_key_hex,
    verifier_ctx: None,
    revoked_cert_sha256: Map([]),
    v030_leases: Map([]),
  })
}

///|
/// Attach a public-only pinned `@pki.VerifierTrustContext` used by
/// `admit_mutation` to cryptographically verify X.509 chains and PureEdDSA PoP.
pub fn MigrationEngine::attach_verifier_context(
  self : MigrationEngine,
  ctx : @pki.VerifierTrustContext,
) -> Unit {
  self.verifier_ctx = Some(ctx)
}

///|
/// Durably revoke a certificate SHA-256 server-side inside the migration engine.
pub fn MigrationEngine::revoke_cert(
  self : MigrationEngine,
  cert_sha256_hex : String,
) -> Unit {
  self.revoked_cert_sha256.set(cert_sha256_hex, true)
}

///|
pub fn MigrationEngine::active_mode(
  self : MigrationEngine,
) -> AuthorityFormatMode {
  self.mode
}

///|
pub fn MigrationEngine::post_cutover_writes(self : MigrationEngine) -> Int64 {
  self.post_cutover_write_count
}

///|
pub fn MigrationEngine::shadow_progress(
  self : MigrationEngine,
) -> ShadowImportProgress? {
  self.shadow_progress
}

///|
pub fn MigrationEngine::tenant(
  self : MigrationEngine,
  tenant_id : String,
) -> TenantNamespaceState? {
  self.tenants.get(tenant_id)
}

///|
pub fn MigrationEngine::tenant_count(self : MigrationEngine) -> Int {
  self.tenants.length()
}

///|
/// Simulate a complete cold process restart: crashes the durable store
/// (dropping all un-fsynced writes) and clears ALL volatile in-memory state
/// (`mode`, `shadow_progress`, `tenants`, `quiesced_for_migration`) so
/// `recover_after_crash` must reconstruct state strictly from durable files
/// and the atomic cutover marker.
pub fn MigrationEngine::simulate_cold_restart(self : MigrationEngine) -> Unit {
  self.store.simulate_crash()
  self.mode = V020Active
  self.quiesced_for_migration = false
  self.shadow_progress = None
  self.tenants.clear()
}

///|
/// Verify zero prohibited secret material (HMAC signing keys, nonces, private
/// keys, legacy broker keys) exists anywhere in durable v0.3.0 files.
pub fn MigrationEngine::audit_zero_legacy_secrets_in_v030(
  self : MigrationEngine,
) -> Result[Int, MigrationError] {
  let keys = self.store.durable_keys()
  let mut checked = 0
  for k in keys {
    if contains_prohibited_secret_material(k) {
      return Err(
        err_runtime(
          "SECRET_LEAK_DETECTED",
          "Prohibited legacy secret path detected in v0.3.0 durable tree: " + k,
        ),
      )
    }
    match self.store.read_durable(k) {
      Some(v) =>
        if contains_prohibited_secret_material(v) {
          return Err(
            err_runtime(
              "SECRET_LEAK_DETECTED",
              "Prohibited legacy secret payload detected in v0.3.0 durable file: " +
              k,
            ),
          )
        }
      None => ()
    }
    checked = checked + 1
  }
  Ok(checked)
}

///|
/// Execute or resume the shadow migration from flat v0.2.0 state into
/// `tenant:default` and atomically publish the v0.3.0 format cutover marker
/// (`DMT-021`, `DMT-029`).
///
/// Faults may be injected at any boundary via `fault_point` to verify crash
/// recovery, zero partial visibility before cutover, and idempotent resume.
pub fn MigrationEngine::migrate_shadow_and_cutover(
  self : MigrationEngine,
  snapshot : LegacyV02StateTree,
  approval : OwnerSnapshotApproval,
  owner_reader_authorized : Bool,
  allow_ssd_fallback : Bool,
  fault_point : MigrationFaultPoint,
) -> Result[MigrationResult, MigrationError] {
  if self.mode == V030Active || self.store.active_marker() is Some(_) {
    return Err(
      err_auth(
        "CUTOVER_ALREADY_ACTIVE",
        "v0.3.0 authority format cutover is already active; re-running legacy import is refused.",
      ),
    )
  }
  if !snapshot.quiesced {
    let _ = self.audit.emit(
      DEFAULT_TENANT_ID,
      "*",
      self.trust_epoch,
      0L,
      0L,
      "migrate.quiesce_check",
      snapshot.state_dir,
      @contracts.DenialCode::AuthorizationDenied.exit_code(),
    )
    return Err(
      err_auth(
        "MIGRATION_SOURCE_NOT_QUIESCED",
        "v0.2.0 writes must be quiesced before starting shadow migration.",
      ),
    )
  }
  let snap_digest = match
    verify_legacy_snapshot(snapshot, owner_reader_authorized) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  match
    validate_owner_snapshot_approval(
      approval,
      snapshot.state_dir,
      snap_digest,
      self.instance_id_hex,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Detect resume vs fresh migration; reject immutable input drift on retry
  // even across a complete cold process restart (via durable SHADOW_INTENT_PATH).
  let expected_intent_sig = sha256_hex(
    len_prefixed(snapshot.state_dir) + "|" + snap_digest,
  )
  let mut resumed = false
  match self.shadow_progress {
    Some(prev) => {
      if prev.source_state_dir != snapshot.state_dir ||
        !constant_time_eq_str(prev.source_snapshot_digest_hex, snap_digest) {
        return Err(
          err_invalid(
            "MIGRATION_INPUT_DRIFT",
            "Cannot resume shadow migration with a changed source state directory or snapshot digest.",
          ),
        )
      }
      resumed = true
    }
    None =>
      match self.store.read_durable(SHADOW_INTENT_PATH) {
        Some(prev_intent) =>
          if constant_time_eq_str(prev_intent, expected_intent_sig) {
            resumed = true
          } else {
            return Err(
              err_invalid(
                "MIGRATION_INPUT_DRIFT",
                "Durable shadow intent digest disagrees with retried snapshot after restart.",
              ),
            )
          }
        None =>
          match self.store.read_durable(SHADOW_MANIFEST_PATH) {
            Some(prev_digest) =>
              if constant_time_eq_str(prev_digest, snap_digest) {
                resumed = true
              } else {
                return Err(
                  err_invalid(
                    "MIGRATION_INPUT_DRIFT",
                    "Durable shadow manifest digest disagrees with retried snapshot.",
                  ),
                )
              }
            None =>
              for ws in snapshot.workspaces {
                if self.store.read_durable(shadow_ws_meta_path(ws.workspace_id))
                  is Some(_) {
                  resumed = true
                }
              }
          }
      }
  }

  self.quiesced_for_migration = true

  if fault_point == FailAfterQuiesceCheck {
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_AFTER_QUIESCE",
        "Simulated crash after quiesce check before shadow writes.",
      ),
    )
  }

  // Persist durable shadow migration intent before writing workspace artifacts.
  self.store.stage_write(SHADOW_INTENT_PATH, expected_intent_sig)
  self.store.fsync_path(SHADOW_INTENT_PATH)

  // Phase 1: Shadow import of every legacy workspace into shadow tree.
  let imported_ids : Array[String] = []
  let parity_list : Array[WorkspaceParityRecord] = []
  let ws_count = snapshot.workspaces.length()

  for i = 0; i < ws_count; i = i + 1 {
    let ws = snapshot.workspaces[i]
    let ws_expected_meta = compute_workspace_snapshot_digest(ws)

    // If already durably imported in shadow tree on resume, verify its digest.
    let already_durable = match
      self.store.read_durable(shadow_ws_meta_path(ws.workspace_id)) {
      Some(stored_meta) =>
        if constant_time_eq_str(stored_meta, ws_expected_meta) {
          true
        } else {
          return Err(
            err_runtime(
              "SHADOW_CORRUPT_ON_RESUME",
              "Durable shadow workspace digest mismatch on resume for " +
              ws.workspace_id,
            ),
          )
        }
      None => false
    }

    let (auth_present, auth_digest, auth_gen) = match ws.authority_db {
      Some(a) => {
        if !already_durable {
          self.store.stage_write(shadow_ws_auth_path(ws.workspace_id), a.payload)
          self.store.fsync_path(shadow_ws_auth_path(ws.workspace_id))
        }
        (true, a.sha256_hex, a.generation)
      }
      None => (false, "", 0L)
    }

    let (kg_present, kg_digest, kg_graph_digest, kg_nodes, kg_edges) = match
      ws.kg_db {
      Some(k) => {
        if !already_durable {
          self.store.stage_write(shadow_ws_kg_path(ws.workspace_id), k.payload)
          self.store.fsync_path(shadow_ws_kg_path(ws.workspace_id))
        }
        (true, k.sha256_hex, k.graph_digest_hex, k.node_count, k.edge_count)
      }
      None => (false, "", "", 0, 0)
    }

    let (k15_origin, k15_head_hash, k15_holder, k15_epoch, k15_clean_payload) = match
      ws.k15_head {
      Some(h) =>
        // Preserve verified K15 payload and anchor head while stripping legacy
        // HMAC store MAC authority (migrated to v0.3.0 X.509 authority).
        (
          K15MigrationOrigin::PreservedLegacyHead,
          h.durable_anchor_head_hash,
          h.holder_id,
          h.holder_epoch,
          h.payload,
        )
      None => {
        let genesis_holder = "default-owner-genesis"
        let genesis_anchor = compute_k15_genesis_anchor(
          self.instance_id_hex,
          DEFAULT_TENANT_ID,
          ws.workspace_id,
          genesis_holder,
        )
        let genesis_json = json_kv_obj([
          ("format_version", json_quote(FORMAT_VERSION_V030)),
          ("tenant_id", json_quote(DEFAULT_TENANT_ID)),
          ("workspace_id", json_quote(ws.workspace_id)),
          ("parent_hash", json_quote(K15_GENESIS_PARENT_SENTINEL)),
          ("holder_id", json_quote(genesis_holder)),
          ("holder_epoch", "0"),
          ("durable_anchor_head_hash", json_quote(genesis_anchor)),
        ])
        (
          K15MigrationOrigin::AnchoredGenesis,
          genesis_anchor,
          genesis_holder,
          0L,
          genesis_json,
        )
      }
    }
    if !already_durable {
      self.store.stage_write(shadow_ws_k15_path(ws.workspace_id), k15_clean_payload)
      self.store.fsync_path(shadow_ws_k15_path(ws.workspace_id))
      self.store.stage_write(
        shadow_ws_meta_path(ws.workspace_id),
        ws_expected_meta,
      )
      self.store.fsync_path(shadow_ws_meta_path(ws.workspace_id))
    }

    let (stage_enabled, stage_origin_dir, stage_reg_digest) = match
      ws.stage_reg {
      Some(s) => (true, s.origin_dir, s.reg_digest_hex)
      None => (false, "", "")
    }
    let ckpts_digest = compute_checkpoints_digest(ws.checkpoints)

    imported_ids.push(ws.workspace_id)
    parity_list.push({
      workspace_id: ws.workspace_id,
      tenant_id: DEFAULT_TENANT_ID,
      authority_present: auth_present,
      authority_digest_hex: auth_digest,
      authority_generation: auth_gen,
      kg_present,
      kg_digest_hex: kg_digest,
      kg_graph_digest_hex: kg_graph_digest,
      kg_node_count: kg_nodes,
      kg_edge_count: kg_edges,
      k15_origin,
      k15_payload_digest_hex: sha256_hex(k15_clean_payload),
      k15_head_hash,
      k15_holder_id: k15_holder,
      k15_holder_epoch: k15_epoch,
      stage_enabled,
      stage_origin_dir,
      stage_reg_digest_hex: stage_reg_digest,
      checkpoint_count: ws.checkpoints.length(),
      checkpoints_digest_hex: ckpts_digest,
    })

    // Fault injection during per-workspace import (interrupted import).
    match fault_point {
      FailDuringWorkspaceImport(stop_after_idx) =>
        if i == stop_after_idx {
          self.shadow_progress = Some({
            instance_id_hex: self.instance_id_hex,
            source_state_dir: snapshot.state_dir,
            source_snapshot_digest_hex: snap_digest,
            imported_workspace_ids: imported_ids,
            manifest_durable: false,
            projections_rebuilt: false,
          })
          self.store.simulate_crash()
          return Err(
            err_runtime(
              "CRASH_INJECTED_DURING_IMPORT",
              "Simulated crash mid-import after workspace index " +
              i.to_string() +
              "; active format remains v0.2.0.",
            ),
          )
        }
      _ => ()
    }
  }

  // Stage shadow manifest.
  self.store.stage_write(SHADOW_MANIFEST_PATH, snap_digest)
  if fault_point == FailBeforeShadowManifestFsync {
    self.shadow_progress = Some({
      instance_id_hex: self.instance_id_hex,
      source_state_dir: snapshot.state_dir,
      source_snapshot_digest_hex: snap_digest,
      imported_workspace_ids: imported_ids,
      manifest_durable: false,
      projections_rebuilt: false,
    })
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_BEFORE_MANIFEST_FSYNC",
        "Simulated crash before shadow manifest fsync; active format remains v0.2.0.",
      ),
    )
  }
  self.store.fsync_path(SHADOW_MANIFEST_PATH)

  if fault_point == FailAfterShadowManifestDurable {
    self.shadow_progress = Some({
      instance_id_hex: self.instance_id_hex,
      source_state_dir: snapshot.state_dir,
      source_snapshot_digest_hex: snap_digest,
      imported_workspace_ids: imported_ids,
      manifest_durable: true,
      projections_rebuilt: false,
    })
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_AFTER_MANIFEST_DURABLE",
        "Simulated crash after shadow manifest durability before broker/projection rebuild.",
      ),
    )
  }

  // Phase 2: Revalidate private mount, create fresh default-tenant broker &
  // public issuer binding, copy verified shadow artifacts to tenant:default SSD
  // paths, and rebuild Tier-0-stripped 0400 projections from SSD.
  let (use_tmpfs, mount_path, mount_dev_id) = match
    revalidate_private_mount(snapshot.mount_registry, allow_ssd_fallback) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let broker_id = "broker-default-" +
    sha256_hex(
      "dreamscape.v030.broker|" +
      self.instance_id_hex +
      "|" +
      snap_digest,
    )
  let default_broker : TenantBrokerState = {
    tenant_id: DEFAULT_TENANT_ID,
    broker_id,
    lifecycle_epoch: 0L,
    active_lease_ids: [],
  }
  let default_issuer : TenantIssuerBinding = {
    tenant_id: DEFAULT_TENANT_ID,
    issuer_id: "issuer-default-" + self.instance_id_hex,
    opaque_vault_handle_id: self.default_issuer_vault_handle,
    public_key_hex: self.default_issuer_public_key_hex,
    cert_fingerprint_hex: sha256_hex(
      "dreamscape.issuer.cert|" +
      self.instance_id_hex +
      "|default|" +
      self.default_issuer_public_key_hex,
    ),
    path_len: 0,
  }

  let projections : Array[RebuiltProjection] = []
  let ws_map : Map[String, TenantWorkspaceState] = Map([])

  for i = 0; i < parity_list.length(); i = i + 1 {
    let p = parity_list[i]
    let ws = snapshot.workspaces[i]
    if p.authority_present {
      match self.store.read_durable(shadow_ws_auth_path(ws.workspace_id)) {
        Some(payload) => {
          if !constant_time_eq_str(sha256_hex(payload), p.authority_digest_hex) {
            return Err(
              err_runtime(
                "MIGRATION_DIGEST_MISMATCH",
                "Shadow authority digest drifted before activation for " +
                ws.workspace_id,
              ),
            )
          }
          let dst = tenant_ws_auth_path(DEFAULT_TENANT_ID, ws.workspace_id)
          self.store.stage_write(dst, payload)
          self.store.fsync_path(dst)
        }
        None =>
          return Err(
            err_runtime(
              "SHADOW_STATE_INCOMPLETE",
              "Missing durable shadow authority artifact for " + ws.workspace_id,
            ),
          )
      }
    }
    if p.kg_present {
      match self.store.read_durable(shadow_ws_kg_path(ws.workspace_id)) {
        Some(payload) => {
          if !constant_time_eq_str(sha256_hex(payload), p.kg_digest_hex) {
            return Err(
              err_runtime(
                "MIGRATION_DIGEST_MISMATCH",
                "Shadow KG digest drifted before activation for " +
                ws.workspace_id,
              ),
            )
          }
          let dst = tenant_ws_kg_path(DEFAULT_TENANT_ID, ws.workspace_id)
          self.store.stage_write(dst, payload)
          self.store.fsync_path(dst)
        }
        None =>
          return Err(
            err_runtime(
              "SHADOW_STATE_INCOMPLETE",
              "Missing durable shadow KG artifact for " + ws.workspace_id,
            ),
          )
      }
    }
    match self.store.read_durable(shadow_ws_k15_path(ws.workspace_id)) {
      Some(payload) => {
        let dst = tenant_ws_k15_path(DEFAULT_TENANT_ID, ws.workspace_id)
        self.store.stage_write(dst, payload)
        self.store.fsync_path(dst)
      }
      None =>
        return Err(
          err_runtime(
            "SHADOW_STATE_INCOMPLETE",
            "Missing durable shadow K15 log for " + ws.workspace_id,
          ),
        )
    }

    let derived_digest = sha256_hex(
      "dreamscape.v030.projection|default|" +
      len_prefixed(ws.workspace_id) +
      "|" +
      p.authority_digest_hex +
      "|" +
      p.kg_graph_digest_hex +
      "|tier0=stripped",
    )
    let proj : RebuiltProjection = if use_tmpfs {
      {
        tenant_id: DEFAULT_TENANT_ID,
        workspace_id: ws.workspace_id,
        storage_origin: "ram_tmpfs_projection",
        projection_path: mount_path + "/tenants/default/context/" + ws.workspace_id,
        mode_octal: PROJECTION_MODE_READONLY_OCTAL,
        tier0_stripped: true,
        mount_dev_id,
        derived_digest_hex: derived_digest,
      }
    } else {
      {
        tenant_id: DEFAULT_TENANT_ID,
        workspace_id: ws.workspace_id,
        storage_origin: "ssd_authoritative_fallback",
        projection_path: "",
        mode_octal: PROJECTION_MODE_READONLY_OCTAL,
        tier0_stripped: true,
        mount_dev_id: 0L,
        derived_digest_hex: derived_digest,
      }
    }

    match fault_point {
      FailDuringProjectionRebuild(stop_idx) =>
        if i == stop_idx {
          self.shadow_progress = Some({
            instance_id_hex: self.instance_id_hex,
            source_state_dir: snapshot.state_dir,
            source_snapshot_digest_hex: snap_digest,
            imported_workspace_ids: imported_ids,
            manifest_durable: true,
            projections_rebuilt: false,
          })
          self.store.simulate_crash()
          return Err(
            err_runtime(
              "CRASH_INJECTED_DURING_PROJECTION_REBUILD",
              "Simulated crash during SSD-to-tmpfs projection rebuild; active format remains v0.2.0.",
            ),
          )
        }
      _ => ()
    }

    projections.push(proj)
    ws_map.set(ws.workspace_id, {
      tenant_id: DEFAULT_TENANT_ID,
      workspace_id: ws.workspace_id,
      ssd_root_path: snapshot.state_dir +
      "/tenants/default/workspaces/" +
      ws.workspace_id,
      parity: p,
      projection: proj,
    })
  }

  // Persist fresh default broker & public-only issuer config (zero secrets!).
  let broker_meta_json = json_kv_obj([
    ("tenant_id", json_quote(DEFAULT_TENANT_ID)),
    ("broker_id", json_quote(default_broker.broker_id)),
    ("lifecycle_epoch", "0"),
    ("active_leases", "[]"),
  ])
  self.store.stage_write("tenants/default/broker.json", broker_meta_json)
  self.store.fsync_path("tenants/default/broker.json")

  let issuer_meta_json = json_kv_obj([
    ("tenant_id", json_quote(DEFAULT_TENANT_ID)),
    ("issuer_id", json_quote(default_issuer.issuer_id)),
    ("vault_handle_id", json_quote(default_issuer.opaque_vault_handle_id)),
    ("public_key_hex", json_quote(default_issuer.public_key_hex)),
    ("cert_fingerprint_hex", json_quote(default_issuer.cert_fingerprint_hex)),
    ("path_len", "0"),
  ])
  self.store.stage_write("tenants/default/issuer.json", issuer_meta_json)
  self.store.fsync_path("tenants/default/issuer.json")

  // Enforce zero legacy secret leakage before publishing cutover marker!
  match self.audit_zero_legacy_secrets_in_v030() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let excluded : ExcludedLegacySummary = {
    owner_hmac_key_excluded: snapshot.owner_hmac_key_present,
    consumed_nonces_excluded: snapshot.consumed_nonces.length(),
    legacy_broker_key_excluded: snapshot.legacy_broker_key_present,
    legacy_leases_excluded: snapshot.legacy_leases.length(),
    legacy_projections_rebuilt_from_ssd: projections.length(),
  }

  let next_cutover_epoch = self.cutover_epoch + 1L
  let marker_digest = compute_cutover_marker_digest(
    FORMAT_VERSION_V030,
    self.instance_id_hex,
    snapshot.state_dir,
    snap_digest,
    DEFAULT_TENANT_ID,
    default_broker.broker_id,
    mount_path,
    mount_dev_id,
    next_cutover_epoch,
    parity_list,
    projections,
    excluded,
  )
  let marker : CutoverMarker = {
    format_version: FORMAT_VERSION_V030,
    instance_id_hex: self.instance_id_hex,
    source_state_dir: snapshot.state_dir,
    source_snapshot_digest_hex: snap_digest,
    default_tenant_id: DEFAULT_TENANT_ID,
    default_broker_id: default_broker.broker_id,
    default_mount_path: mount_path,
    default_mount_dev_id: mount_dev_id,
    cutover_epoch: next_cutover_epoch,
    workspace_parity: parity_list,
    rebuilt_projections: projections,
    excluded,
    marker_digest_hex: marker_digest,
  }

  if fault_point == FailBeforeMarkerTempWrite {
    self.shadow_progress = Some({
      instance_id_hex: self.instance_id_hex,
      source_state_dir: snapshot.state_dir,
      source_snapshot_digest_hex: snap_digest,
      imported_workspace_ids: imported_ids,
      manifest_durable: true,
      projections_rebuilt: true,
    })
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_BEFORE_MARKER_TMP",
        "Simulated crash before temporary cutover marker write; active format remains v0.2.0.",
      ),
    )
  }

  // Phase 3: Write & fsync temporary cutover marker, then atomically rename.
  self.store.write_and_fsync_temp_marker(marker)

  if fault_point == FailAfterMarkerTempWriteBeforeAtomicRename {
    self.shadow_progress = Some({
      instance_id_hex: self.instance_id_hex,
      source_state_dir: snapshot.state_dir,
      source_snapshot_digest_hex: snap_digest,
      imported_workspace_ids: imported_ids,
      manifest_durable: true,
      projections_rebuilt: true,
    })
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_BEFORE_ATOMIC_RENAME",
        "Simulated crash after temp marker fsync before atomic rename; active format remains v0.2.0.",
      ),
    )
  }

  match self.store.atomic_rename_temp_marker() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Cutover marker is now atomically visible!
  self.mode = V030Active
  self.cutover_epoch = next_cutover_epoch
  self.quiesced_for_migration = false
  self.tenants.set(DEFAULT_TENANT_ID, {
    tenant_id: DEFAULT_TENANT_ID,
    broker: default_broker,
    issuer: default_issuer,
    mount_path,
    mount_dev_id,
    limits: default_tenant_limits(),
    workspaces: ws_map,
  })

  if fault_point == FailAfterAtomicRenameBeforeCleanup {
    self.store.simulate_crash()
    return Err(
      err_runtime(
        "CRASH_INJECTED_AFTER_ATOMIC_RENAME",
        "Simulated crash immediately after atomic cutover rename; v0.3.0 is durably active and awaits recovery reconciliation.",
      ),
    )
  }

  // Clean up shadow staging files after atomic activation.
  let _ = self.store.remove_prefix(SHADOW_ROOT_DIR)
  self.shadow_progress = None

  let _ = self.audit.emit(
    DEFAULT_TENANT_ID,
    "*",
    self.trust_epoch,
    0L,
    0L,
    "migrate.cutover_activated",
    marker.marker_digest_hex,
    0,
  )

  Ok({
    active_mode: V030Active,
    marker,
    resumed_from_shadow: resumed,
    imported_workspace_count: parity_list.length(),
    projections,
    excluded,
  })
}

///|
/// Reconcile durable state after a crash or restart (`DMT-021`).
///
/// - If the atomic cutover marker is ABSENT: active format remains `V020Active`,
///   any orphaned temporary marker is removed, and verified shadow state (if
///   present) is reported as resumable or cleanly rollbackable.
/// - If the atomic cutover marker is PRESENT: recomputes the marker digest and
///   verifies EVERY imported workspace's authority/KG/K15 durable artifact
///   against the marker's committed parity records. Any missing or tampered
///   artifact fails closed (`MIGRATION_DIGEST_MISMATCH`, exit 1).
pub fn MigrationEngine::recover_after_crash(
  self : MigrationEngine,
) -> Result[RecoveryReport, MigrationError] {
  let mut orphan_cleaned = false
  if self.store.has_temp_marker() {
    self.store.clear_temp_marker()
    orphan_cleaned = true
  }
  match self.store.active_marker() {
    None => {
      self.mode = V020Active
      self.tenants.remove(DEFAULT_TENANT_ID)
      let resumable = self.shadow_progress is Some(_) ||
        self.store.read_durable(SHADOW_INTENT_PATH) is Some(_) ||
        self.store.read_durable(SHADOW_MANIFEST_PATH) is Some(_)
      Ok({
        active_mode: V020Active,
        cutover_complete: false,
        orphan_temp_marker_cleaned: orphan_cleaned,
        shadow_resumable: resumable,
        verified_workspace_count: 0,
        marker_digest_hex: "",
      })
    }
    Some(marker) => {
      let expected_digest = compute_cutover_marker_digest(
        marker.format_version,
        marker.instance_id_hex,
        marker.source_state_dir,
        marker.source_snapshot_digest_hex,
        marker.default_tenant_id,
        marker.default_broker_id,
        marker.default_mount_path,
        marker.default_mount_dev_id,
        marker.cutover_epoch,
        marker.workspace_parity,
        marker.rebuilt_projections,
        marker.excluded,
      )
      if marker.format_version != FORMAT_VERSION_V030 ||
        !constant_time_eq_str(expected_digest, marker.marker_digest_hex) {
        return Err(
          err_runtime(
            "CORRUPT_CUTOVER_MARKER",
            "Active v0.3.0 cutover marker failed SHA-256 integrity verification.",
          ),
        )
      }
      if marker.workspace_parity.length() != marker.rebuilt_projections.length() {
        return Err(
          err_runtime(
            "CORRUPT_CUTOVER_MARKER",
            "Cutover marker workspace parity count does not match projection count.",
          ),
        )
      }
      // Verify every committed workspace's durable authority, KG, and K15
      // artifacts match committed marker SHA-256 digests, and reconstruct the
      // in-memory default tenant view (surviving full cold restarts).
      let recovered_ws_map : Map[String, TenantWorkspaceState] = Map([])
      for i = 0; i < marker.workspace_parity.length(); i = i + 1 {
        let p = marker.workspace_parity[i]
        let proj = marker.rebuilt_projections[i]
        if p.authority_present {
          match
            self.store.read_durable(
              tenant_ws_auth_path(p.tenant_id, p.workspace_id),
            ) {
            Some(payload) =>
              if !constant_time_eq_str(
                sha256_hex(payload),
                p.authority_digest_hex,
              ) {
                return Err(
                  err_runtime(
                    "MIGRATION_DIGEST_MISMATCH",
                    "Post-cutover recovery detected authority digest tamper in workspace " +
                    p.workspace_id,
                  ),
                )
              }
            None =>
              return Err(
                err_runtime(
                  "MIGRATION_STATE_INCOMPLETE",
                  "Post-cutover recovery missing authority artifact for workspace " +
                  p.workspace_id,
                ),
              )
          }
        }
        if p.kg_present {
          match
            self.store.read_durable(
              tenant_ws_kg_path(p.tenant_id, p.workspace_id),
            ) {
            Some(payload) =>
              if !constant_time_eq_str(sha256_hex(payload), p.kg_digest_hex) {
                return Err(
                  err_runtime(
                    "MIGRATION_DIGEST_MISMATCH",
                    "Post-cutover recovery detected KG digest tamper in workspace " +
                    p.workspace_id,
                  ),
                )
              }
            None =>
              return Err(
                err_runtime(
                  "MIGRATION_STATE_INCOMPLETE",
                  "Post-cutover recovery missing KG artifact for workspace " +
                  p.workspace_id,
                ),
              )
          }
        }
        match
          self.store.read_durable(
            tenant_ws_k15_path(p.tenant_id, p.workspace_id),
          ) {
          Some(payload) =>
            if !constant_time_eq_str(
              sha256_hex(payload),
              p.k15_payload_digest_hex,
            ) {
              return Err(
                err_runtime(
                  "MIGRATION_DIGEST_MISMATCH",
                  "Post-cutover recovery detected K15 log digest tamper in workspace " +
                  p.workspace_id,
                ),
              )
            }
          None =>
            return Err(
              err_runtime(
                "MIGRATION_STATE_INCOMPLETE",
                "Post-cutover recovery missing K15 log for workspace " +
                p.workspace_id,
              ),
            )
        }
        recovered_ws_map.set(p.workspace_id, {
          tenant_id: p.tenant_id,
          workspace_id: p.workspace_id,
          ssd_root_path: marker.source_state_dir +
          "/tenants/" +
          p.tenant_id +
          "/workspaces/" +
          p.workspace_id,
          parity: p,
          projection: proj,
        })
      }
      // Re-verify zero legacy secret leakage on recovered v0.3.0 state.
      match self.audit_zero_legacy_secrets_in_v030() {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      // Reconstruct tenant:default in-memory view if absent after cold restart.
      if self.tenants.get(DEFAULT_TENANT_ID) is None {
        self.tenants.set(DEFAULT_TENANT_ID, {
          tenant_id: DEFAULT_TENANT_ID,
          broker: {
            tenant_id: DEFAULT_TENANT_ID,
            broker_id: marker.default_broker_id,
            lifecycle_epoch: 0L,
            active_lease_ids: [],
          },
          issuer: {
            tenant_id: DEFAULT_TENANT_ID,
            issuer_id: "issuer-default-" + marker.instance_id_hex,
            opaque_vault_handle_id: self.default_issuer_vault_handle,
            public_key_hex: self.default_issuer_public_key_hex,
            cert_fingerprint_hex: sha256_hex(
              "dreamscape.issuer.cert|" +
              marker.instance_id_hex +
              "|default|" +
              self.default_issuer_public_key_hex,
            ),
            path_len: 0,
          },
          mount_path: marker.default_mount_path,
          mount_dev_id: marker.default_mount_dev_id,
          limits: default_tenant_limits(),
          workspaces: recovered_ws_map,
        })
      }
      // Clean up any leftover shadow staging directory after atomic cutover.
      let _ = self.store.remove_prefix(SHADOW_ROOT_DIR)
      self.shadow_progress = None
      self.mode = V030Active
      self.cutover_epoch = marker.cutover_epoch
      self.quiesced_for_migration = false
      Ok({
        active_mode: V030Active,
        cutover_complete: true,
        orphan_temp_marker_cleaned: orphan_cleaned,
        shadow_resumable: false,
        verified_workspace_count: marker.workspace_parity.length(),
        marker_digest_hex: marker.marker_digest_hex,
      })
    }
  }
}

///|
/// Clean pre-cutover rollback: discards shadow staging files and unquiesces
/// v0.2.0 state. Refused once the atomic v0.3.0 cutover marker is active.
pub fn MigrationEngine::rollback_pre_cutover(
  self : MigrationEngine,
  owner_principal : String,
) -> Result[Int, MigrationError] {
  if owner_principal.length() == 0 {
    return Err(
      err_auth(
        "MISSING_OWNER_PRINCIPAL",
        "Pre-cutover rollback requires an authenticated owner principal.",
      ),
    )
  }
  if self.mode == V030Active || self.store.active_marker() is Some(_) {
    return Err(
      err_auth(
        "POST_CUTOVER_ROLLBACK_REQUIRES_EXPORT",
        "v0.3.0 cutover is already active; direct rollback is refused. Use an owner-reviewed export and restore.",
      ),
    )
  }
  let removed_shadow = self.store.remove_prefix(SHADOW_ROOT_DIR)
  let removed_staged_default = self.store.remove_prefix("tenants/default/")
  self.store.clear_temp_marker()
  self.shadow_progress = None
  self.quiesced_for_migration = false
  self.mode = V020Active
  let _ = self.audit.emit(
    DEFAULT_TENANT_ID,
    "*",
    self.trust_epoch,
    0L,
    0L,
    "migrate.rollback_pre_cutover",
    owner_principal,
    0,
  )
  Ok(removed_shadow + removed_staged_default)
}

///|
/// Compute canonical digest of current active v0.3.0 state (used to bind an
/// owner-reviewed export/restore rollback after new writes).
pub fn MigrationEngine::current_v030_state_digest(
  self : MigrationEngine,
) -> String {
  let marker_d = match self.store.active_marker() {
    Some(m) => m.marker_digest_hex
    None => ""
  }
  sha256_hex(
    "dreamscape.v030.state|" +
    self.instance_id_hex +
    "|" +
    marker_d +
    "|" +
    self.post_cutover_write_count.to_string() +
    "|" +
    self.tenants.length().to_string(),
  )
}

///|
/// Owner-reviewed export and restore rollback after v0.3.0 cutover / new writes
/// (`SOL-MULTITENANT-CA-DESIGN.md` Section 6).
pub fn MigrationEngine::rollback_post_cutover_with_export(
  self : MigrationEngine,
  restore : OwnerReviewedExportRestore,
) -> Result[@contracts.ScopedAuditReceipt, MigrationError] {
  if self.mode != V030Active {
    return Err(
      err_invalid(
        "NOT_IN_V030_MODE",
        "Export/restore rollback applies only when v0.3.0 is active.",
      ),
    )
  }
  if restore.owner_principal.length() == 0 ||
    restore.approval_receipt_id.length() == 0 {
    return Err(
      err_auth(
        "EXPORT_RESTORE_APPROVAL_REQUIRED",
        "Post-cutover rollback requires an owner-reviewed export and approval receipt.",
      ),
    )
  }
  let live_digest = self.current_v030_state_digest()
  if !is_valid_sha256_hex(restore.export_digest_hex) ||
    !is_valid_sha256_hex(restore.restore_target_snapshot_digest_hex) ||
    !constant_time_eq_str(restore.current_v030_state_digest_hex, live_digest) {
    return Err(
      err_auth(
        "EXPORT_RESTORE_DIGEST_MISMATCH",
        "Export/restore approval does not match the live v0.3.0 state digest.",
      ),
    )
  }
  // Reset active format to v0.2.0 only after verified export/restore approval.
  self.store.active_marker = None
  let _ = self.store.remove_prefix("tenants/")
  self.store.durable_files.remove(FORMAT_MARKER_PATH)
  self.tenants.clear()
  self.mode = V020Active
  self.post_cutover_write_count = 0L
  let receipt = self.audit.emit(
    DEFAULT_TENANT_ID,
    "*",
    self.trust_epoch,
    0L,
    0L,
    "migrate.rollback_export_restore",
    restore.export_digest_hex + "|" + restore.approval_receipt_id,
    0,
  )
  Ok(receipt)
}

///|
/// Resolve a workspace identifier under v0.3.0 (`DMT-029`, Section 6):
/// Unqualified workspace IDs (`requested_tenant = None`) resolve to
/// `tenant:default` ONLY when `explicit_compat_mode == true`.
pub fn MigrationEngine::resolve_workspace_scope(
  self : MigrationEngine,
  requested_tenant : String?,
  workspace_id : String,
  explicit_compat_mode : Bool,
) -> Result[(String, TenantWorkspaceState), MigrationError] {
  if self.mode != V030Active {
    return Err(
      err_runtime(
        "V030_NOT_ACTIVE",
        "Cannot resolve v0.3.0 tenant workspace scope before cutover is active.",
      ),
    )
  }
  if !is_valid_workspace_id(workspace_id) {
    return Err(
      err_invalid(
        "INVALID_WORKSPACE_ID",
        "Invalid workspace identifier: " + workspace_id,
      ),
    )
  }
  let resolved_tenant = match requested_tenant {
    Some(t) => {
      if !is_valid_tenant_label(t) {
        return Err(
          err_invalid("INVALID_TENANT_LABEL", "Invalid tenant label: " + t),
        )
      }
      t
    }
    None =>
      if explicit_compat_mode {
        DEFAULT_TENANT_ID
      } else {
        return Err(
          err_invalid(
            "UNQUALIFIED_ID_REQUIRES_COMPAT_MODE",
            "Unqualified workspace ID '" +
            workspace_id +
            "' resolves to tenant:default only in explicit compatibility mode.",
          ),
        )
      }
  }
  match self.tenants.get(resolved_tenant) {
    Some(tenant_state) =>
      match tenant_state.workspaces.get(workspace_id) {
        Some(ws) => Ok((resolved_tenant, ws))
        None =>
          Err(
            err_invalid(
              "WORKSPACE_NOT_FOUND",
              "Workspace '" +
              workspace_id +
              "' not found in tenant:" +
              resolved_tenant,
            ),
          )
      }
    None =>
      Err(
        err_invalid(
          "TENANT_NOT_FOUND",
          "Tenant not registered: " + resolved_tenant,
        ),
      )
  }
}

///|
/// Register a fresh server-side v0.3.0 lease bound to `(tenant, workspace,
/// cert_sha256_hex, expires_ms, max_turns)` (`DMT-016`, `RB-02`).
pub fn MigrationEngine::register_v030_lease_bound(
  self : MigrationEngine,
  tenant_id : String,
  workspace_id : String,
  cert_sha256_hex : String,
  lease_id : String,
  expires_ms : Int64,
  max_turns : Int,
) -> Result[Unit, MigrationError] {
  if self.mode != V030Active {
    return Err(err_runtime("V030_NOT_ACTIVE", "v0.3.0 is not active."))
  }
  if !is_valid_sha256_hex(cert_sha256_hex) ||
    lease_id.length() == 0 ||
    max_turns <= 0 {
    return Err(
      err_invalid(
        "INVALID_LEASE_BINDING",
        "Bound v0.3.0 lease requires valid cert SHA-256, lease ID, and positive max_turns.",
      ),
    )
  }
  match self.tenants.get(tenant_id) {
    Some(t) => {
      t.broker.active_lease_ids.push(lease_id)
      self.v030_leases.set(lease_id, {
        lease_id,
        tenant_id,
        workspace_id,
        cert_sha256_hex,
        expires_ms,
        max_turns,
        used_turns: 0,
        fenced: false,
      })
      Ok(())
    }
    None =>
      Err(err_invalid("TENANT_NOT_FOUND", "Unknown tenant: " + tenant_id))
  }
}

///|
/// Fence (invalidate) an active server-side v0.3.0 lease (`DMT-017`).
pub fn MigrationEngine::fence_v030_lease(
  self : MigrationEngine,
  lease_id : String,
) -> Unit {
  match self.v030_leases.get(lease_id) {
    Some(l) => l.fenced = true
    None => ()
  }
}

///|
/// Post-cutover mutation admission gate (`DMT-018`, `DMT-021`, `RB-02`).
///
/// - Rejects legacy HMAC `--owner-ack` with `AuthorizationDenied` (exit 3) and
///   zero durable effects.
/// - Rejects legacy v0.2.0 `--lease` with `LeaseFreshnessDenied` (exit 5) and
///   zero durable effects.
/// - When both legacy HMAC and legacy lease fail simultaneously, returns exit 3
///   (`AuthorizationDenied`) per `DMT-018` precedence.
/// - For `X509VerifiedLeaf`: cryptographically verifies the full X.509 v3 DER
///   chain via `@pki.VerifierTrustContext::verify_chain`, checks server-side
///   revocation, verifies real RFC 8032 PureEdDSA PoP over `@pki.DOMAIN_REQUEST_V1`
///   bound to `(tenant, workspace, action)`, checks per-rule target-scoped
///   capability attenuation, and verifies the bound server-side `ActiveV030Lease`.
///   ZERO caller-supplied trust Booleans are accepted.
pub fn MigrationEngine::admit_mutation(
  self : MigrationEngine,
  credential : MutationCredential,
  tenant_id : String,
  workspace_id : String,
  action : String,
  required_cap : UInt64,
  lease_required : Bool,
  now_ms : Int64,
) -> Result[@contracts.ScopedAuditReceipt, MigrationError] {
  if self.mode != V030Active {
    if self.quiesced_for_migration {
      return Err(
        err_runtime(
          "MIGRATION_QUIESCED",
          "v0.2.0 writes are quiesced while shadow migration is in progress.",
        ),
      )
    }
    return Err(
      err_runtime(
        "V030_NOT_ACTIVE",
        "v0.3.0 authority mode is not yet active on this state tree.",
      ),
    )
  }

  let tenant_state = match self.tenants.get(tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_auth(
          "TENANT_NOT_AUTHORIZED",
          "Target tenant is not registered in v0.3.0: " + tenant_id,
        ),
      )
  }
  let ws_state = match tenant_state.workspaces.get(workspace_id) {
    Some(w) => w
    None =>
      return Err(
        err_auth(
          "WORKSPACE_NOT_AUTHORIZED",
          "Target workspace is not registered in tenant:" + tenant_id,
        ),
      )
  }

  match credential {
    LegacyHmacOwnerAck(nonce, _sig_hex, action_label) => {
      let _ = self.audit.emit(
        tenant_id,
        workspace_id,
        self.trust_epoch,
        ws_state.parity.k15_holder_epoch,
        0L,
        "admit.denied.legacy_hmac",
        action_label + "|" + sha256_hex(nonce),
        @contracts.DenialCode::AuthorizationDenied.exit_code(),
      )
      Err(
        err_auth(
          "LEGACY_HMAC_REJECTED_POST_CUTOVER",
          "Legacy v0.2.0 HMAC --owner-ack credentials lose all authority after v0.3.0 cutover.",
        ),
      )
    }
    LegacyV02Lease(lease_id, _ws, _hmac) => {
      let _ = self.audit.emit(
        tenant_id,
        workspace_id,
        self.trust_epoch,
        ws_state.parity.k15_holder_epoch,
        0L,
        "admit.denied.legacy_lease",
        action + "|" + sha256_hex(lease_id),
        @contracts.DenialCode::LeaseFreshnessDenied.exit_code(),
      )
      Err(
        err_lease(
          "LEGACY_LEASE_REJECTED_POST_CUTOVER",
          "Legacy v0.2.0 --lease tokens lose all authority after v0.3.0 cutover.",
        ),
      )
    }
    LegacyHmacAndLease(nonce, _sig, lease_id, _lhmac) => {
      // DMT-018 precedence: when both auth and freshness fail, report exit 3.
      let _ = self.audit.emit(
        tenant_id,
        workspace_id,
        self.trust_epoch,
        ws_state.parity.k15_holder_epoch,
        0L,
        "admit.denied.legacy_hmac_and_lease",
        action + "|" + sha256_hex(nonce) + "|" + sha256_hex(lease_id),
        @contracts.DenialCode::AuthorizationDenied.exit_code(),
      )
      Err(
        err_auth(
          "LEGACY_HMAC_AND_LEASE_REJECTED_POST_CUTOVER",
          "Both legacy HMAC --owner-ack and legacy --lease are rejected post-cutover (admission failure exit 3).",
        ),
      )
    }
    X509VerifiedLeaf(chain_ders, pop_payload, pop_signature, active_lease_id) => {
      // Step 1: Real X.509 v3 DER chain verification against pinned Master anchor (exit 3 on failure).
      let vctx = match self.verifier_ctx {
        Some(v) => v
        None =>
          return Err(
            err_runtime(
              "VERIFIER_CONTEXT_NOT_CONFIGURED",
              "Pinned VerifierTrustContext must be attached before admitting X.509 mutations.",
            ),
          )
      }
      let verified = match
        vctx.verify_chain(
          chain_ders,
          now_ms / 1000L,
          expected_target_role=Some(@pki.PkiRole::Session),
        ) {
        Ok(v) => v
        Err(e) => {
          let me = pki_err_to_migration(e)
          let _ = self.audit.emit(
            tenant_id,
            workspace_id,
            self.trust_epoch,
            ws_state.parity.k15_holder_epoch,
            0L,
            "admit.denied.x509_chain",
            action + "|" + me.code,
            me.exit_code(),
          )
          return Err(me)
        }
      }
      let cert_fp_hex = verified.leaf.der_sha256_hex

      // Step 2: Server-side revocation check (never caller Boolean!).
      if self.revoked_cert_sha256.get(cert_fp_hex) is Some(true) {
        let _ = self.audit.emit(
          tenant_id,
          workspace_id,
          self.trust_epoch,
          ws_state.parity.k15_holder_epoch,
          1L,
          "admit.denied.x509_revoked",
          action + "|" + cert_fp_hex,
          @contracts.DenialCode::AuthorizationDenied.exit_code(),
        )
        return Err(
          err_auth(
            "X509_ADMISSION_DENIED",
            "Presenting X.509 session leaf is revoked.",
          ),
        )
      }

      // Step 3: Cryptographic PureEdDSA PoP verification over DOMAIN_REQUEST_V1 bound to concrete target!
      let expected_prefix = str_to_utf8(
        "dreamscape.mutation.v030|" +
        len_prefixed(tenant_id) +
        "|" +
        len_prefixed(workspace_id) +
        "|" +
        len_prefixed(action) +
        "|",
      )
      if !bytes_has_prefix(pop_payload, expected_prefix) {
        let _ = self.audit.emit(
          tenant_id,
          workspace_id,
          self.trust_epoch,
          ws_state.parity.k15_holder_epoch,
          0L,
          "admit.denied.x509_pop_target",
          action + "|" + cert_fp_hex,
          @contracts.DenialCode::AuthorizationDenied.exit_code(),
        )
        return Err(
          err_auth(
            "X509_ADMISSION_DENIED",
            "Signed PoP payload does not bind concrete (tenant, workspace, action).",
          ),
        )
      }
      let preimage = match
        @pki.build_domain_preimage(@pki.DOMAIN_REQUEST_V1, pop_payload) {
        Ok(p) => p
        Err(e) => return Err(pki_err_to_migration(e))
      }
      match
        @pki.ed25519_verify_strict(
          verified.leaf.public_key,
          preimage,
          pop_signature,
        ) {
        Ok(_) => ()
        Err(_) => {
          let _ = self.audit.emit(
            tenant_id,
            workspace_id,
            self.trust_epoch,
            ws_state.parity.k15_holder_epoch,
            0L,
            "admit.denied.x509_pop_sig",
            action + "|" + cert_fp_hex,
            @contracts.DenialCode::AuthorizationDenied.exit_code(),
          )
          return Err(
            err_auth(
              "X509_ADMISSION_DENIED",
              "PureEdDSA request proof-of-possession signature failed strict verification.",
            ),
          )
        }
      }

      // Step 4: Chain-derived per-rule target-scoped capability, instance, tenant, and limit checks!
      let scope = verified.to_contract_scope_for_target(
        tenant_id,
        Some(workspace_id),
        @pki.ResourceKind::Workspace,
      )
      let scope_ok = scope.role == @contracts.CertRole::SessionLeaf &&
        constant_time_eq_str(scope.instance_id_hex, self.instance_id_hex) &&
        scope.tenant_id == tenant_id &&
        (scope.capability_mask & required_cap) == required_cap &&
        @contracts.TenantLimits::attenuates_within(
          scope.limits,
          tenant_state.limits,
        )
      if !scope_ok {
        let _ = self.audit.emit(
          tenant_id,
          workspace_id,
          self.trust_epoch,
          ws_state.parity.k15_holder_epoch,
          0L,
          "admit.denied.x509_scope",
          action + "|" + cert_fp_hex,
          @contracts.DenialCode::AuthorizationDenied.exit_code(),
        )
        return Err(
          err_auth(
            "X509_ADMISSION_DENIED",
            "Verified X.509 chain failed instance, tenant, target capability, or quota ceiling check.",
          ),
        )
      }

      // Step 5: Server-side bound lease freshness check (exit 5 on failure, AFTER auth per DMT-018).
      if lease_required {
        let lease_ok = match active_lease_id {
          Some(lid) =>
            match self.v030_leases.get(lid) {
              Some(lease) =>
                !lease.fenced &&
                lease.tenant_id == tenant_id &&
                lease.workspace_id == workspace_id &&
                constant_time_eq_str(lease.cert_sha256_hex, cert_fp_hex) &&
                now_ms < lease.expires_ms &&
                lease.used_turns < lease.max_turns
              None => false
            }
          None => false
        }
        if !lease_ok {
          let _ = self.audit.emit(
            tenant_id,
            workspace_id,
            self.trust_epoch,
            ws_state.parity.k15_holder_epoch,
            0L,
            "admit.denied.lease_freshness",
            action + "|" + cert_fp_hex,
            @contracts.DenialCode::LeaseFreshnessDenied.exit_code(),
          )
          return Err(
            err_lease(
              "V030_LEASE_FRESHNESS_DENIED",
              "Fresh server-side certificate-bound v0.3.0 lease required for mutation.",
            ),
          )
        }
        match active_lease_id {
          Some(lid) =>
            match self.v030_leases.get(lid) {
              Some(lease) => lease.used_turns = lease.used_turns + 1
              None => ()
            }
          None => ()
        }
      }
      self.post_cutover_write_count = self.post_cutover_write_count + 1L
      let receipt = self.audit.emit(
        tenant_id,
        workspace_id,
        self.trust_epoch,
        ws_state.parity.k15_holder_epoch,
        0L,
        "admit.ok." + action,
        cert_fp_hex + "|" + self.post_cutover_write_count.to_string(),
        0,
      )
      Ok(receipt)
    }
  }
}

///|
/// Bootstrap a new named tenant and workspace after migration without rebinding
/// or modifying any migrated `tenant:default` workspace (`DMT-026`, `DMT-029`).
pub fn MigrationEngine::bootstrap_named_tenant(
  self : MigrationEngine,
  req : NamedTenantBootstrapRequest,
) -> Result[TenantWorkspaceState, MigrationError] {
  if self.mode != V030Active {
    return Err(
      err_runtime(
        "V030_NOT_ACTIVE",
        "Named tenant bootstrap requires active v0.3.0 authority format.",
      ),
    )
  }
  if req.tenant_id == DEFAULT_TENANT_ID {
    return Err(
      err_auth(
        "DEFAULT_TENANT_RESERVED_FOR_MIGRATION",
        "New named tenants must use an explicit non-default tenant label.",
      ),
    )
  }
  if !is_valid_tenant_label(req.tenant_id) {
    return Err(
      err_invalid(
        "INVALID_TENANT_LABEL",
        "Tenant label must be a lowercase DNS label (1..=32 chars): " +
        req.tenant_id,
      ),
    )
  }
  if !is_valid_workspace_id(req.workspace_id) {
    return Err(
      err_invalid(
        "INVALID_WORKSPACE_ID",
        "Invalid workspace ID: " + req.workspace_id,
      ),
    )
  }
  if req.holder_id.length() == 0 {
    return Err(
      err_invalid(
        "INVALID_HOLDER_ID",
        "Bootstrap requires a non-empty initial holder ID.",
      ),
    )
  }
  if req.issuer_vault_handle_id.length() == 0 ||
    contains_prohibited_secret_material(req.issuer_vault_handle_id) ||
    !is_valid_sha256_hex(req.issuer_public_key_hex) {
    return Err(
      err_invalid(
        "INVALID_ISSUER_BINDING",
        "Named tenant issuer binding requires an opaque vault handle and 64-hex public key.",
      ),
    )
  }
  if !is_valid_abs_path(req.mount_path) ||
    req.mount_dev_id <= 0L ||
    !req.mount_is_tmpfs ||
    !req.mount_noswap ||
    !req.mount_is_private ||
    !req.mount_symlink_free {
    return Err(
      err_runtime(
        "TENANT_MOUNT_INVALID",
        "Named tenant bootstrap requires a verified private tmpfs+noswap mount.",
      ),
    )
  }
  let (stage_enabled, stage_origin, stage_digest) = match req.origin_dir {
    Some(dir) => {
      if !is_valid_abs_path(dir) {
        return Err(
          err_invalid(
            "INVALID_ORIGIN_DIR",
            "Optional staging origin must be a clean absolute path.",
          ),
        )
      }
      (true, dir, sha256_hex("stage|" + req.tenant_id + "|" + req.workspace_id + "|" + dir))
    }
    None => (false, "", "")
  }

  // Idempotent retry vs changed immutable origin check if tenant+workspace exists.
  match self.tenants.get(req.tenant_id) {
    Some(existing_tenant) =>
      match existing_tenant.workspaces.get(req.workspace_id) {
        Some(existing_ws) => {
          if existing_ws.parity.stage_enabled != stage_enabled ||
            existing_ws.parity.stage_origin_dir != stage_origin {
            return Err(
              err_invalid(
                "BOOTSTRAP_IMMUTABLE_INPUT_DRIFT",
                "Duplicate tenant bootstrap attempted to change immutable origin for " +
                req.tenant_id +
                "/" +
                req.workspace_id,
              ),
            )
          }
          return Ok(existing_ws)
        }
        None => ()
      }
    None => ()
  }

  // Build valid empty KG (gen 0, 0 nodes, 0 edges) & anchored K15 genesis (epoch 0).
  let empty_kg_payload = json_kv_obj([
    ("format_version", json_quote(FORMAT_VERSION_V030)),
    ("tenant_id", json_quote(req.tenant_id)),
    ("workspace_id", json_quote(req.workspace_id)),
    ("generation", "0"),
    ("nodes", "[]"),
    ("edges", "[]"),
  ])
  let kg_digest = sha256_hex(empty_kg_payload)
  let kg_graph_digest = sha256_hex(
    "kg-empty|" + req.tenant_id + "|" + req.workspace_id + "|0",
  )

  let auth_payload = json_kv_obj([
    ("format_version", json_quote(FORMAT_VERSION_V030)),
    ("tenant_id", json_quote(req.tenant_id)),
    ("workspace_id", json_quote(req.workspace_id)),
    ("generation", "0"),
  ])
  let auth_digest = sha256_hex(auth_payload)

  let genesis_anchor = compute_k15_genesis_anchor(
    self.instance_id_hex,
    req.tenant_id,
    req.workspace_id,
    req.holder_id,
  )
  let k15_payload = json_kv_obj([
    ("format_version", json_quote(FORMAT_VERSION_V030)),
    ("tenant_id", json_quote(req.tenant_id)),
    ("workspace_id", json_quote(req.workspace_id)),
    ("parent_hash", json_quote(K15_GENESIS_PARENT_SENTINEL)),
    ("holder_id", json_quote(req.holder_id)),
    ("holder_epoch", "0"),
    ("durable_anchor_head_hash", json_quote(genesis_anchor)),
  ])

  let auth_p = tenant_ws_auth_path(req.tenant_id, req.workspace_id)
  let kg_p = tenant_ws_kg_path(req.tenant_id, req.workspace_id)
  let k15_p = tenant_ws_k15_path(req.tenant_id, req.workspace_id)
  self.store.stage_write(auth_p, auth_payload)
  self.store.stage_write(kg_p, empty_kg_payload)
  self.store.stage_write(k15_p, k15_payload)
  self.store.fsync_all()

  let parity : WorkspaceParityRecord = {
    workspace_id: req.workspace_id,
    tenant_id: req.tenant_id,
    authority_present: true,
    authority_digest_hex: auth_digest,
    authority_generation: 0L,
    kg_present: true,
    kg_digest_hex: kg_digest,
    kg_graph_digest_hex: kg_graph_digest,
    kg_node_count: 0,
    kg_edge_count: 0,
    k15_origin: K15MigrationOrigin::AnchoredGenesis,
    k15_payload_digest_hex: sha256_hex(k15_payload),
    k15_head_hash: genesis_anchor,
    k15_holder_id: req.holder_id,
    k15_holder_epoch: 0L,
    stage_enabled,
    stage_origin_dir: stage_origin,
    stage_reg_digest_hex: stage_digest,
    checkpoint_count: 0,
    checkpoints_digest_hex: compute_checkpoints_digest([]),
  }
  let projection : RebuiltProjection = {
    tenant_id: req.tenant_id,
    workspace_id: req.workspace_id,
    storage_origin: "ram_tmpfs_projection",
    projection_path: req.mount_path +
    "/tenants/" +
    req.tenant_id +
    "/context/" +
    req.workspace_id,
    mode_octal: PROJECTION_MODE_READONLY_OCTAL,
    tier0_stripped: true,
    mount_dev_id: req.mount_dev_id,
    derived_digest_hex: sha256_hex(
      "dreamscape.v030.projection|" +
      req.tenant_id +
      "|" +
      req.workspace_id +
      "|" +
      auth_digest +
      "|" +
      kg_graph_digest,
    ),
  }
  let ws_state : TenantWorkspaceState = {
    tenant_id: req.tenant_id,
    workspace_id: req.workspace_id,
    ssd_root_path: "/tenants/" + req.tenant_id + "/workspaces/" + req.workspace_id,
    parity,
    projection,
  }

  match self.tenants.get(req.tenant_id) {
    Some(t) => t.workspaces.set(req.workspace_id, ws_state)
    None => {
      let ws_map : Map[String, TenantWorkspaceState] = Map([])
      ws_map.set(req.workspace_id, ws_state)
      self.tenants.set(req.tenant_id, {
        tenant_id: req.tenant_id,
        broker: {
          tenant_id: req.tenant_id,
          broker_id: "broker-" +
          req.tenant_id +
          "-" +
          sha256_hex(self.instance_id_hex + "|" + req.tenant_id),
          lifecycle_epoch: 0L,
          active_lease_ids: [],
        },
        issuer: {
          tenant_id: req.tenant_id,
          issuer_id: "issuer-" + req.tenant_id + "-" + self.instance_id_hex,
          opaque_vault_handle_id: req.issuer_vault_handle_id,
          public_key_hex: req.issuer_public_key_hex,
          cert_fingerprint_hex: sha256_hex(
            "dreamscape.issuer.cert|" +
            self.instance_id_hex +
            "|" +
            req.tenant_id +
            "|" +
            req.issuer_public_key_hex,
          ),
          path_len: 0,
        },
        mount_path: req.mount_path,
        mount_dev_id: req.mount_dev_id,
        limits: req.limits,
        workspaces: ws_map,
      })
    }
  }

  let _ = self.audit.emit(
    req.tenant_id,
    req.workspace_id,
    self.trust_epoch,
    0L,
    0L,
    "tenant.bootstrap",
    genesis_anchor,
    0,
  )
  Ok(ws_state)
}

///|
/// Moving a migrated `tenant:default` workspace into a named tenant requires an
/// explicit separate owner-authorized migration (`SOL-MULTITENANT-CA-DESIGN.md`
/// Section 6). Any attempt without matching owner approval is refused.
pub fn MigrationEngine::migrate_default_workspace_to_named_tenant(
  self : MigrationEngine,
  workspace_id : String,
  target_tenant_id : String,
  approval : OwnerCrossTenantMigrationApproval?,
) -> Result[TenantWorkspaceState, MigrationError] {
  if self.mode != V030Active {
    return Err(err_runtime("V030_NOT_ACTIVE", "v0.3.0 is not active."))
  }
  let appr = match approval {
    Some(a) => a
    None =>
      return Err(
        err_auth(
          "CROSS_TENANT_REBIND_DENIED",
          "Moving a workspace out of tenant:default requires a separate owner-authorized migration approval.",
        ),
      )
  }
  if appr.owner_principal.length() == 0 ||
    appr.source_tenant_id != DEFAULT_TENANT_ID ||
    appr.target_tenant_id != target_tenant_id ||
    appr.workspace_id != workspace_id {
    return Err(
      err_auth(
        "CROSS_TENANT_APPROVAL_MISMATCH",
        "Cross-tenant migration approval does not match source/target tenant or workspace ID.",
      ),
    )
  }
  let def_tenant = match self.tenants.get(DEFAULT_TENANT_ID) {
    Some(t) => t
    None =>
      return Err(
        err_runtime("DEFAULT_TENANT_MISSING", "tenant:default is not present."),
      )
  }
  let dst_tenant = match self.tenants.get(target_tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_invalid(
          "TARGET_TENANT_NOT_FOUND",
          "Target named tenant must be bootstrapped first: " + target_tenant_id,
        ),
      )
  }
  let src_ws = match def_tenant.workspaces.get(workspace_id) {
    Some(w) => w
    None =>
      return Err(
        err_invalid(
          "DEFAULT_WORKSPACE_NOT_FOUND",
          "Workspace not present in tenant:default: " + workspace_id,
        ),
      )
  }
  let expected_ws_digest = sha256_hex(
    src_ws.parity.authority_digest_hex +
    "|" +
    src_ws.parity.kg_digest_hex +
    "|" +
    src_ws.parity.k15_head_hash,
  )
  if !constant_time_eq_str(appr.workspace_digest_hex, expected_ws_digest) {
    return Err(
      err_auth(
        "CROSS_TENANT_DIGEST_MISMATCH",
        "Owner cross-tenant approval digest does not match current workspace state.",
      ),
    )
  }
  let moved_parity : WorkspaceParityRecord = {
    ..src_ws.parity,
    tenant_id: target_tenant_id,
  }
  let moved_proj : RebuiltProjection = {
    ..src_ws.projection,
    tenant_id: target_tenant_id,
    projection_path: dst_tenant.mount_path +
    "/tenants/" +
    target_tenant_id +
    "/context/" +
    workspace_id,
    mount_dev_id: dst_tenant.mount_dev_id,
  }
  let moved_ws : TenantWorkspaceState = {
    tenant_id: target_tenant_id,
    workspace_id,
    ssd_root_path: "/tenants/" + target_tenant_id + "/workspaces/" + workspace_id,
    parity: moved_parity,
    projection: moved_proj,
  }
  def_tenant.workspaces.remove(workspace_id)
  dst_tenant.workspaces.set(workspace_id, moved_ws)
  let _ = self.audit.emit(
    target_tenant_id,
    workspace_id,
    self.trust_epoch,
    moved_parity.k15_holder_epoch,
    0L,
    "tenant.migrate_from_default",
    expected_ws_digest,
    0,
  )
  Ok(moved_ws)
}
