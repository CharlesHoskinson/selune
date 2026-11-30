///|
/// Dreamscape v0.3.0 Isolated Daemon Service Engine (`libs/ramdisk/service/`).
///
/// Implements:
/// - `DMT-007`: Peer-credential (`SO_PEERCRED`) + Ed25519 Proof-of-Possession binding
/// - `DMT-008`: Durable mutation retry & at-most-once publication intents + restart reconciliation
/// - `DMT-009`: Single-use owner approval consumption against live reviewed plan & revision
/// - `DMT-014`: Revocation at publication boundary (interleaving guard) + durable restart denial
/// - `DMT-015`: Monotonic revocation view + issuer sequence + external protected high-water witness
/// - `DMT-017`: Lifecycle lease fencing (`PreCompact`, `PostCompact`, `Disconnect`, `Close`)
/// - `DMT-018`: Structured denials (`exit 1..5`) with strict precedence & zero target state mutation
/// - `DMT-020`: Scoped hash-chained audit receipts without secrets + cross-tenant isolation
/// - `DMT-024`: Certified cross-model holder transfer (`epoch 0 -> 1`) + provider reservation fencing
/// - `DMT-031`: Wire-version admission (`v1`/`v2`) over Unix socket + MCP adapter

///|
/// Enrolled public certificate & principal binding (ZERO private key material).
#derive(Eq, Debug)
pub(all) struct EnrolledCert {
  cert_sha256_hex : String
  spki_sha256_hex : String
  public_key : Bytes
  issuer_ca_sha256_hex : String
  issuer_ski_serial : String
  scope : @contracts.CertScope
  bound_uid : Int64
  bound_gid : Int64
  launch_id : String
  session_id_hex : String
  is_approval_leaf : Bool
  is_revoker : Bool
}

///|
/// Deterministic write-boundary crash injection hooks for `DMT-008` durability testing.
#derive(Eq, Debug)
pub(all) enum WriteBoundaryFault {
  NoFault
  FailBeforeIntentPersist
  FailAfterIntentBeforeEffect
  FailAfterEffectBeforeReceiptWithEvidence
  FailAfterEffectBeforeReceiptNoEvidence
  FailAfterReceiptCommit
}

///|
#derive(Eq, Debug)
pub(all) enum MutationOutcome {
  Executed(@contracts.ScopedAuditReceipt, String, Int64) // (receipt, effect_digest_hex, generation)
  ReplayedFromReceipt(@contracts.ScopedAuditReceipt, String, Int64)
}

///|
#derive(Eq, Debug)
pub(all) struct RequestExecutionInput {
  connection_id : String
  peer : PeerCredentials
  profile_id : String
  launch_id : String
  envelope : SignedEnvelope
  args_cbor : Bytes
  approval_envelope : SignedEnvelope?
  now_utc_s : Int64
  now_mono_ms : Int64
  requested_bytes : Int64
  requested_inodes : Int64
  turn_cost : Int
  token_cost : Int64
  fault : WriteBoundaryFault
}

///|
/// Pre-publication staged request for deterministic revocation-vs-flush and
/// transfer-vs-publish race testing (`DMT-014`, `DMT-024`).
#derive(Eq, Debug)
pub(all) struct StagedPublication {
  request_body : RequestBody
  cert_sha256_hex : String
  peer : PeerCredentials
  launch_id : String
  args_cbor : Bytes
  intent_digest_hex : String
  approval_body : ApprovalBody?
  approval_sha256_hex : String
  requested_bytes : Int64
  requested_inodes : Int64
  turn_cost : Int
  token_cost : Int64
  staged_at_utc_s : Int64
  staged_at_mono_ms : Int64
}

///|
/// Authoritative Dreamscape isolated daemon service instance backed by SQLite3 WAL
/// and an external fsync'd protected high-water witness file.
pub(all) struct DreamscapeService {
  db : ControlDb
  db_path : String
  high_water_path : String
  instance_id : Bytes
  instance_id_hex : String
  boot_id : String
  policy_digest_hex : String
  max_revocation_sync_age_s : Int64
  mut control_epoch : Int64
  mut trust_epoch : Int64
  mut revocation_epoch : Int64
  mut high_water_utc_s : Int64
  mut rollback_detected : Bool
  high_water : ProtectedHighWater
  challenges : ChallengeRegistry
}

///|
fn role_to_int(r : @contracts.CertRole) -> Int {
  match r {
    MasterCa => 0
    TeamCa => 1
    TenantCa => 2
    CoordinatorCa => 3
    SessionLeaf => 4
  }
}

///|
fn int_to_role(v : Int) -> @contracts.CertRole {
  match v {
    0 => @contracts.CertRole::MasterCa
    1 => @contracts.CertRole::TeamCa
    2 => @contracts.CertRole::TenantCa
    3 => @contracts.CertRole::CoordinatorCa
    _ => @contracts.CertRole::SessionLeaf
  }
}

///|
fn init_service_schema(db : ControlDb) -> Result[Unit, ServiceDenial] {
  let ddl =
    #|CREATE TABLE IF NOT EXISTS service_meta (
    #|  key TEXT PRIMARY KEY,
    #|  int_val INTEGER NOT NULL,
    #|  text_val TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS enrolled_certs (
    #|  cert_sha256_hex TEXT PRIMARY KEY,
    #|  spki_sha256_hex TEXT NOT NULL,
    #|  public_key BLOB NOT NULL,
    #|  issuer_ca_sha256_hex TEXT NOT NULL,
    #|  issuer_ski_serial TEXT NOT NULL,
    #|  role_int INTEGER NOT NULL,
    #|  tenant_id TEXT NOT NULL,
    #|  namespace_prefix TEXT NOT NULL,
    #|  path_len INTEGER NOT NULL,
    #|  cap_mask INTEGER NOT NULL,
    #|  max_bytes INTEGER NOT NULL,
    #|  max_inodes INTEGER NOT NULL,
    #|  max_pinned_gen INTEGER NOT NULL,
    #|  max_lease_turns INTEGER NOT NULL,
    #|  max_lease_tokens INTEGER NOT NULL,
    #|  max_lease_ttl_ms INTEGER NOT NULL,
    #|  not_before_ms INTEGER NOT NULL,
    #|  not_after_ms INTEGER NOT NULL,
    #|  bound_uid INTEGER NOT NULL,
    #|  bound_gid INTEGER NOT NULL,
    #|  launch_id TEXT NOT NULL,
    #|  session_id_hex TEXT NOT NULL,
    #|  is_approval_leaf INTEGER NOT NULL,
    #|  is_revoker INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS revocation_issuers (
    #|  issuer_sha256_hex TEXT PRIMARY KEY,
    #|  last_sequence INTEGER NOT NULL,
    #|  last_batch_sha256_hex TEXT NOT NULL,
    #|  next_update_utc_s INTEGER NOT NULL,
    #|  last_sync_utc_s INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS revoked_entries (
    #|  entry_key TEXT PRIMARY KEY,
    #|  kind INTEGER NOT NULL,
    #|  target_hex TEXT NOT NULL,
    #|  reason INTEGER NOT NULL,
    #|  recorded_epoch INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS workspaces (
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  active_holder_id TEXT NOT NULL,
    #|  holder_epoch INTEGER NOT NULL,
    #|  k15_head_sha256_hex TEXT NOT NULL,
    #|  active_writer_cert_hex TEXT NOT NULL,
    #|  active_writer_spki_hex TEXT NOT NULL,
    #|  signing_delegation_active INTEGER NOT NULL,
    #|  generation INTEGER NOT NULL,
    #|  target_revision_hex TEXT NOT NULL,
    #|  live_plan_hex TEXT NOT NULL,
    #|  used_bytes INTEGER NOT NULL,
    #|  used_inodes INTEGER NOT NULL,
    #|  effect_count INTEGER NOT NULL,
    #|  PRIMARY KEY (tenant_id, workspace_id)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_transfer_events (
    #|  transfer_id_hex TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  from_epoch INTEGER NOT NULL,
    #|  to_epoch INTEGER NOT NULL,
    #|  prev_head_hex TEXT NOT NULL,
    #|  new_head_hex TEXT NOT NULL,
    #|  outgoing_cert_hex TEXT NOT NULL,
    #|  incoming_cert_hex TEXT NOT NULL,
    #|  authorizing_cert_hex TEXT NOT NULL,
    #|  committed_utc_s INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS provider_reservations (
    #|  reservation_id TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  intent_digest_hex TEXT NOT NULL,
    #|  owner_holder_epoch INTEGER NOT NULL,
    #|  owner_cert_hex TEXT NOT NULL,
    #|  status TEXT NOT NULL,
    #|  cost_units INTEGER NOT NULL,
    #|  recovered_by_cert_hex TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS sessions (
    #|  session_id_hex TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  launch_id TEXT NOT NULL,
    #|  lifecycle_epoch INTEGER NOT NULL,
    #|  compaction_pending INTEGER NOT NULL,
    #|  compaction_token TEXT NOT NULL,
    #|  last_checkpoint_hex TEXT NOT NULL,
    #|  closed INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS freshness_leases (
    #|  lease_id_hex TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  launch_id TEXT NOT NULL,
    #|  session_id_hex TEXT NOT NULL,
    #|  cert_sha256_hex TEXT NOT NULL,
    #|  boot_id TEXT NOT NULL,
    #|  policy_digest_hex TEXT NOT NULL,
    #|  authority_rev INTEGER NOT NULL,
    #|  packet_digest_hex TEXT NOT NULL,
    #|  lifecycle_epoch INTEGER NOT NULL,
    #|  revocation_epoch INTEGER NOT NULL,
    #|  holder_epoch INTEGER NOT NULL,
    #|  issued_mono_ms INTEGER NOT NULL,
    #|  issued_utc_ms INTEGER NOT NULL,
    #|  expires_utc_ms INTEGER NOT NULL,
    #|  max_turns INTEGER NOT NULL,
    #|  max_tokens INTEGER NOT NULL,
    #|  used_turns INTEGER NOT NULL,
    #|  used_tokens INTEGER NOT NULL,
    #|  active INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS pending_deliveries (
    #|  delivery_id TEXT PRIMARY KEY,
    #|  session_id_hex TEXT NOT NULL,
    #|  connection_id TEXT NOT NULL,
    #|  packet_digest_hex TEXT NOT NULL,
    #|  active INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS consumed_approvals (
    #|  approval_id_hex TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  request_id_hex TEXT NOT NULL,
    #|  approval_sha256_hex TEXT NOT NULL,
    #|  plan_sha256_hex TEXT NOT NULL,
    #|  target_rev_sha256_hex TEXT NOT NULL,
    #|  consumed_utc_s INTEGER NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS mutation_intents (
    #|  intent_key TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  request_id_hex TEXT NOT NULL,
    #|  intent_digest_hex TEXT NOT NULL,
    #|  status TEXT NOT NULL,
    #|  expected_generation INTEGER NOT NULL,
    #|  committed_generation INTEGER NOT NULL,
    #|  effect_digest_hex TEXT NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  approval_id_hex TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS committed_effects (
    #|  effect_digest_hex TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  generation INTEGER NOT NULL,
    #|  request_id_hex TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS audit_receipts (
    #|  tenant_id TEXT NOT NULL,
    #|  sequence INTEGER NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  trust_epoch INTEGER NOT NULL,
    #|  holder_epoch INTEGER NOT NULL,
    #|  revocation_epoch INTEGER NOT NULL,
    #|  action TEXT NOT NULL,
    #|  request_digest_hex TEXT NOT NULL,
    #|  outcome_code INTEGER NOT NULL,
    #|  principal_uid INTEGER NOT NULL,
    #|  cert_fingerprint_hex TEXT NOT NULL,
    #|  policy_digest_hex TEXT NOT NULL,
    #|  effect_digest_hex TEXT NOT NULL,
    #|  recorded_utc_s INTEGER NOT NULL,
    #|  prev_entry_hash_hex TEXT NOT NULL,
    #|  entry_hash_hex TEXT NOT NULL,
    #|  PRIMARY KEY (tenant_id, sequence)
    #|);
  match db.exec(ddl) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SCHEMA_INIT_FAILED",
          e,
        ),
      )
  }
}

///|
fn db_get_meta(db : ControlDb, key : String) -> Option[(Int64, String)] {
  let stmt = match
    db.prepare("SELECT int_val, text_val FROM service_meta WHERE key = ?1") {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, key)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    Some((db_col_int64(stmt, 0), db_col_text(stmt, 1)))
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
fn db_set_meta(
  db : ControlDb,
  key : String,
  int_val : Int64,
  text_val : String,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    db.prepare(
      "INSERT OR REPLACE INTO service_meta(key, int_val, text_val) VALUES (?1, ?2, ?3)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "META_PREPARE_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, key)
  let _ = db_bind_int64(stmt, 2, int_val)
  let _ = db_bind_text(stmt, 3, text_val)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "META_WRITE_FAILED",
        "failed to persist service metadata",
      ),
    )
  } else {
    Ok(())
  }
}

///|
/// Open or restart a durable `DreamscapeService` backed by SQLite3 WAL and an
/// external protected high-water witness. Verifies rollback protection on open.
pub fn DreamscapeService::open(
  db_path : String,
  high_water_path : String,
  instance_id : Bytes,
  boot_id : String,
  policy_digest_hex : String,
  now_utc_s : Int64,
  max_revocation_sync_age_s : Int64,
) -> Result[DreamscapeService, ServiceDenial] {
  if instance_id.length() != 16 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_INSTANCE_ID",
        "instance_id must be 16 bytes",
      ),
    )
  }
  let db = match ControlDb::open(db_path) {
    Ok(d) => d
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DB_OPEN_FAILED",
          e,
        ),
      )
  }
  match init_service_schema(db) {
    Ok(_) => ()
    Err(e) => {
      db.close()
      return Err(e)
    }
  }
  let instance_id_hex = bytes_to_hex(instance_id)
  let mut control_epoch = 0L
  let mut trust_epoch = 1L
  let mut revocation_epoch = 0L
  let mut high_water_utc_s = now_utc_s
  match db_get_meta(db, "control_epoch") {
    Some((ce, _)) => {
      control_epoch = ce
      trust_epoch = match db_get_meta(db, "trust_epoch") {
        Some((v, _)) => v
        None => 1L
      }
      revocation_epoch = match db_get_meta(db, "revocation_epoch") {
        Some((v, _)) => v
        None => 0L
      }
      high_water_utc_s = match db_get_meta(db, "high_water_utc_s") {
        Some((v, _)) => v
        None => now_utc_s
      }
    }
    None => {
      let _ = db_set_meta(db, "control_epoch", 0L, "")
      let _ = db_set_meta(db, "trust_epoch", 1L, "")
      let _ = db_set_meta(db, "revocation_epoch", 0L, "")
      let _ = db_set_meta(db, "high_water_utc_s", now_utc_s, "")
      let _ = db_set_meta(db, "instance_id_hex", 0L, instance_id_hex)
      let _ = db_set_meta(db, "policy_digest_hex", 0L, policy_digest_hex)
    }
  }
  // Load issuer sequences from SQLite
  let db_issuer_seqs : Map[String, Int64] = Map([])
  match db.prepare("SELECT issuer_sha256_hex, last_sequence FROM revocation_issuers") {
    Ok(stmt) => {
      while db_step(stmt) == 100 {
        db_issuer_seqs.set(db_col_text(stmt, 0), db_col_int64(stmt, 1))
      }
      db_finalize(stmt)
    }
    Err(_) => ()
  }
  // Compare against external protected high-water witness (DMT-015)
  let mut rollback_detected = false
  let hw = match load_protected_high_water(high_water_path) {
    Ok(Some(existing)) => {
      if !constant_time_eq_bytes(existing.instance_id, instance_id) {
        rollback_detected = true
      }
      match
        check_high_water_rollback(
          control_epoch,
          revocation_epoch,
          trust_epoch,
          high_water_utc_s,
          db_issuer_seqs,
          existing,
          now_utc_s,
        ) {
        Ok(_) => ()
        Err(_) => rollback_detected = true
      }
      existing
    }
    Ok(None) => {
      let fresh = ProtectedHighWater::new(instance_id, high_water_utc_s)
      fresh.control_epoch = control_epoch
      fresh.revocation_epoch = revocation_epoch
      fresh.trust_epoch = trust_epoch
      db_issuer_seqs.each(fn(k, v) { fresh.issuer_sequences.set(k, v) })
      let _ = save_protected_high_water(high_water_path, fresh)
      fresh
    }
    Err(_) => {
      rollback_detected = true
      ProtectedHighWater::new(instance_id, high_water_utc_s)
    }
  }
  if !rollback_detected && now_utc_s > high_water_utc_s {
    high_water_utc_s = now_utc_s
    hw.high_water_utc_s = now_utc_s
    let _ = db_set_meta(db, "high_water_utc_s", now_utc_s, "")
    let _ = save_protected_high_water(high_water_path, hw)
  }
  Ok({
    db,
    db_path,
    high_water_path,
    instance_id,
    instance_id_hex,
    boot_id,
    policy_digest_hex,
    max_revocation_sync_age_s,
    control_epoch,
    trust_epoch,
    revocation_epoch,
    high_water_utc_s,
    rollback_detected,
    high_water: hw,
    challenges: ChallengeRegistry::new(),
  })
}

///|
pub fn DreamscapeService::close(self : DreamscapeService) -> Unit {
  self.db.close()
}

///|
fn DreamscapeService::sync_high_water(
  self : DreamscapeService,
  now_utc_s : Int64,
) -> Result[Unit, ServiceDenial] {
  if now_utc_s < self.high_water.high_water_utc_s {
    self.rollback_detected = true
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CLOCK_ROLLBACK_DETECTED",
        "trusted UTC clock regressed below high-water mark",
      ),
    )
  }
  if now_utc_s > self.high_water_utc_s {
    self.high_water_utc_s = now_utc_s
  }
  if self.control_epoch > self.high_water.control_epoch {
    self.high_water.control_epoch = self.control_epoch
  }
  if self.revocation_epoch > self.high_water.revocation_epoch {
    self.high_water.revocation_epoch = self.revocation_epoch
  }
  if self.trust_epoch > self.high_water.trust_epoch {
    self.high_water.trust_epoch = self.trust_epoch
  }
  if self.high_water_utc_s > self.high_water.high_water_utc_s {
    self.high_water.high_water_utc_s = self.high_water_utc_s
  }
  save_protected_high_water(self.high_water_path, self.high_water)
}

///|
fn DreamscapeService::check_authority_available(
  self : DreamscapeService,
  now_utc_s : Int64,
) -> Result[Unit, ServiceDenial] {
  if self.rollback_detected {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "HIGH_WATER_ROLLBACK_DETECTED",
        "service failed closed due to protected high-water rollback",
      ),
    )
  }
  if now_utc_s < self.high_water.high_water_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CLOCK_ROLLBACK_DETECTED",
        "trusted UTC clock regressed below protected high-water mark",
      ),
    )
  }
  // Check external high-water file live in case an out-of-band snapshot restore happened
  match load_protected_high_water(self.high_water_path) {
    Ok(Some(w)) => {
      let cursors = self.load_issuer_cursors()
      let seqs : Map[String, Int64] = Map([])
      cursors.each(fn(k, c) { seqs.set(k, c.last_sequence) })
      match
        check_high_water_rollback(
          self.control_epoch,
          self.revocation_epoch,
          self.trust_epoch,
          self.high_water_utc_s,
          seqs,
          w,
          now_utc_s,
        ) {
        Ok(_) => ()
        Err(e) => {
          self.rollback_detected = true
          return Err(e)
        }
      }
      check_revocation_view_freshness(
        cursors,
        now_utc_s,
        self.max_revocation_sync_age_s,
      )
    }
    Ok(None) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_MISSING",
          "protected high-water witness missing; failing closed",
        ),
      )
    Err(e) => Err(e)
  }
}

///|
fn DreamscapeService::load_issuer_cursors(
  self : DreamscapeService,
) -> Map[String, IssuerRevocationCursor] {
  let out : Map[String, IssuerRevocationCursor] = Map([])
  match
    self.db.prepare(
      "SELECT issuer_sha256_hex, last_sequence, last_batch_sha256_hex, next_update_utc_s, last_sync_utc_s FROM revocation_issuers",
    ) {
    Ok(stmt) => {
      while db_step(stmt) == 100 {
        let iss = db_col_text(stmt, 0)
        out.set(iss, {
          issuer_sha256_hex: iss,
          last_sequence: db_col_int64(stmt, 1),
          last_batch_sha256_hex: db_col_text(stmt, 2),
          next_update_utc_s: db_col_int64(stmt, 3),
          last_sync_utc_s: db_col_int64(stmt, 4),
        })
      }
      db_finalize(stmt)
    }
    Err(_) => ()
  }
  out
}

// ============================================================================
// Certificate Enrollment, Workspace Registration & Revocation Lookups
// ============================================================================

///|
pub fn DreamscapeService::enroll_cert(
  self : DreamscapeService,
  cert : EnrolledCert,
) -> Result[Unit, ServiceDenial] {
  if cert.public_key.length() != 32 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_PUBLIC_KEY",
        "enrolled Ed25519 public key must be 32 bytes",
      ),
    )
  }
  if (cert.scope.capability_mask & CAP_ALL_KNOWN_MASK.lnot()) != 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNKNOWN_CAPABILITY_BIT",
        "certificate contains unknown capability bits",
      ),
    )
  }
  let stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO enrolled_certs(cert_sha256_hex, spki_sha256_hex, public_key, issuer_ca_sha256_hex, issuer_ski_serial, role_int, tenant_id, namespace_prefix, path_len, cap_mask, max_bytes, max_inodes, max_pinned_gen, max_lease_turns, max_lease_tokens, max_lease_ttl_ms, not_before_ms, not_after_ms, bound_uid, bound_gid, launch_id, session_id_hex, is_approval_leaf, is_revoker) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19,?20,?21,?22,?23,?24)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CERT_ENROLL_PREPARE_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, cert.cert_sha256_hex)
  let _ = db_bind_text(stmt, 2, cert.spki_sha256_hex)
  let _ = db_bind_blob(stmt, 3, cert.public_key)
  let _ = db_bind_text(stmt, 4, cert.issuer_ca_sha256_hex)
  let _ = db_bind_text(stmt, 5, cert.issuer_ski_serial)
  let _ = db_bind_int64(stmt, 6, role_to_int(cert.scope.role).to_int64())
  let _ = db_bind_text(stmt, 7, cert.scope.tenant_id)
  let _ = db_bind_text(stmt, 8, cert.scope.namespace_prefix)
  let _ = db_bind_int64(stmt, 9, cert.scope.path_len.to_int64())
  let _ = db_bind_int64(
    stmt,
    10,
    cert.scope.capability_mask.reinterpret_as_int64(),
  )
  let _ = db_bind_int64(stmt, 11, cert.scope.limits.max_bytes)
  let _ = db_bind_int64(stmt, 12, cert.scope.limits.max_inodes)
  let _ = db_bind_int64(
    stmt,
    13,
    cert.scope.limits.max_pinned_generations.to_int64(),
  )
  let _ = db_bind_int64(stmt, 14, cert.scope.limits.max_lease_turns.to_int64())
  let _ = db_bind_int64(stmt, 15, cert.scope.limits.max_lease_tokens)
  let _ = db_bind_int64(stmt, 16, cert.scope.limits.max_lease_ttl_ms)
  let _ = db_bind_int64(stmt, 17, cert.scope.not_before_ms)
  let _ = db_bind_int64(stmt, 18, cert.scope.not_after_ms)
  let _ = db_bind_int64(stmt, 19, cert.bound_uid)
  let _ = db_bind_int64(stmt, 20, cert.bound_gid)
  let _ = db_bind_text(stmt, 21, cert.launch_id)
  let _ = db_bind_text(stmt, 22, cert.session_id_hex)
  let _ = db_bind_int64(stmt, 23, if cert.is_approval_leaf { 1L } else { 0L })
  let _ = db_bind_int64(stmt, 24, if cert.is_revoker { 1L } else { 0L })
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CERT_ENROLL_WRITE_FAILED",
        "failed to persist enrolled certificate",
      ),
    )
  }
  // Ensure session row exists for SessionLeaf
  if cert.scope.role == @contracts.CertRole::SessionLeaf &&
    cert.session_id_hex.length() > 0 {
    let ws = extract_workspace_from_namespace(cert.scope.namespace_prefix)
    let _ = self.ensure_session_row(
      cert.session_id_hex,
      cert.scope.tenant_id,
      ws,
      cert.launch_id,
    )
  }
  Ok(())
}

///|
fn extract_workspace_from_namespace(ns : String) -> String {
  let parts : Array[String] = []
  for p in ns.split("/") {
    parts.push(p.to_owned())
  }
  if parts.length() >= 2 && parts[1] != "*" {
    parts[1]
  } else {
    "*"
  }
}

///|
fn DreamscapeService::lookup_cert(
  self : DreamscapeService,
  cert_sha256_hex : String,
) -> EnrolledCert? {
  let stmt = match
    self.db.prepare(
      "SELECT cert_sha256_hex, spki_sha256_hex, public_key, issuer_ca_sha256_hex, issuer_ski_serial, role_int, tenant_id, namespace_prefix, path_len, cap_mask, max_bytes, max_inodes, max_pinned_gen, max_lease_turns, max_lease_tokens, max_lease_ttl_ms, not_before_ms, not_after_ms, bound_uid, bound_gid, launch_id, session_id_hex, is_approval_leaf, is_revoker FROM enrolled_certs WHERE cert_sha256_hex = ?1",
    ) {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, cert_sha256_hex)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    let limits : @contracts.TenantLimits = {
      max_bytes: db_col_int64(stmt, 10),
      max_inodes: db_col_int64(stmt, 11),
      max_pinned_generations: db_col_int64(stmt, 12).to_int(),
      max_lease_turns: db_col_int64(stmt, 13).to_int(),
      max_lease_tokens: db_col_int64(stmt, 14),
      max_lease_ttl_ms: db_col_int64(stmt, 15),
    }
    let scope : @contracts.CertScope = {
      instance_id_hex: self.instance_id_hex,
      tenant_id: db_col_text(stmt, 6),
      namespace_prefix: db_col_text(stmt, 7),
      role: int_to_role(db_col_int64(stmt, 5).to_int()),
      path_len: db_col_int64(stmt, 8).to_int(),
      capability_mask: db_col_int64(stmt, 9).reinterpret_as_uint64(),
      limits,
      not_before_ms: db_col_int64(stmt, 16),
      not_after_ms: db_col_int64(stmt, 17),
    }
    Some({
      cert_sha256_hex: db_col_text(stmt, 0),
      spki_sha256_hex: db_col_text(stmt, 1),
      public_key: db_col_bytes(stmt, 2),
      issuer_ca_sha256_hex: db_col_text(stmt, 3),
      issuer_ski_serial: db_col_text(stmt, 4),
      scope,
      bound_uid: db_col_int64(stmt, 18),
      bound_gid: db_col_int64(stmt, 19),
      launch_id: db_col_text(stmt, 20),
      session_id_hex: db_col_text(stmt, 21),
      is_approval_leaf: db_col_int64(stmt, 22) != 0L,
      is_revoker: db_col_int64(stmt, 23) != 0L,
    })
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
pub fn DreamscapeService::register_workspace(
  self : DreamscapeService,
  ws : WorkspaceControlState,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO workspaces(tenant_id, workspace_id, active_holder_id, holder_epoch, k15_head_sha256_hex, active_writer_cert_hex, active_writer_spki_hex, signing_delegation_active, generation, target_revision_hex, live_plan_hex, used_bytes, used_inodes, effect_count) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "WORKSPACE_REG_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, ws.tenant_id)
  let _ = db_bind_text(stmt, 2, ws.workspace_id)
  let _ = db_bind_text(stmt, 3, ws.active_holder_id)
  let _ = db_bind_int64(stmt, 4, ws.holder_epoch)
  let _ = db_bind_text(stmt, 5, ws.k15_head_sha256_hex)
  let _ = db_bind_text(stmt, 6, ws.active_writer_cert_hex)
  let _ = db_bind_text(stmt, 7, ws.active_writer_spki_hex)
  let _ = db_bind_int64(
    stmt,
    8,
    if ws.signing_delegation_active { 1L } else { 0L },
  )
  let _ = db_bind_int64(stmt, 9, ws.generation)
  let _ = db_bind_text(stmt, 10, ws.target_revision_hex)
  let _ = db_bind_text(stmt, 11, ws.live_plan_hex)
  let _ = db_bind_int64(stmt, 12, ws.used_bytes)
  let _ = db_bind_int64(stmt, 13, ws.used_inodes)
  let _ = db_bind_int64(stmt, 14, ws.effect_count)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "WORKSPACE_REG_WRITE_FAILED",
        "failed to persist workspace state",
      ),
    )
  } else {
    Ok(())
  }
}

///|
pub fn DreamscapeService::load_workspace(
  self : DreamscapeService,
  tenant_id : String,
  workspace_id : String,
) -> WorkspaceControlState? {
  let stmt = match
    self.db.prepare(
      "SELECT tenant_id, workspace_id, active_holder_id, holder_epoch, k15_head_sha256_hex, active_writer_cert_hex, active_writer_spki_hex, signing_delegation_active, generation, target_revision_hex, live_plan_hex, used_bytes, used_inodes, effect_count FROM workspaces WHERE tenant_id = ?1 AND workspace_id = ?2",
    ) {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, tenant_id)
  let _ = db_bind_text(stmt, 2, workspace_id)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    Some({
      tenant_id: db_col_text(stmt, 0),
      workspace_id: db_col_text(stmt, 1),
      active_holder_id: db_col_text(stmt, 2),
      holder_epoch: db_col_int64(stmt, 3),
      k15_head_sha256_hex: db_col_text(stmt, 4),
      active_writer_cert_hex: db_col_text(stmt, 5),
      active_writer_spki_hex: db_col_text(stmt, 6),
      signing_delegation_active: db_col_int64(stmt, 7) != 0L,
      generation: db_col_int64(stmt, 8),
      target_revision_hex: db_col_text(stmt, 9),
      live_plan_hex: db_col_text(stmt, 10),
      used_bytes: db_col_int64(stmt, 11),
      used_inodes: db_col_int64(stmt, 12),
      effect_count: db_col_int64(stmt, 13),
    })
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
pub fn DreamscapeService::update_live_plan_and_revision(
  self : DreamscapeService,
  tenant_id : String,
  workspace_id : String,
  live_plan_hex : String,
  target_revision_hex : String,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "UPDATE workspaces SET live_plan_hex = ?1, target_revision_hex = ?2 WHERE tenant_id = ?3 AND workspace_id = ?4",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "UPDATE_PLAN_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, live_plan_hex)
  let _ = db_bind_text(stmt, 2, target_revision_hex)
  let _ = db_bind_text(stmt, 3, tenant_id)
  let _ = db_bind_text(stmt, 4, workspace_id)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "UPDATE_PLAN_WRITE_FAILED",
        "failed to update live plan/revision",
      ),
    )
  } else {
    Ok(())
  }
}

///|
fn DreamscapeService::is_revoked_entry(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
) -> Bool {
  let key = revocation_entry_key(kind, target_hex)
  let stmt = match
    self.db.prepare("SELECT 1 FROM revoked_entries WHERE entry_key = ?1") {
    Ok(s) => s
    Err(_) => return true // fail closed
  }
  let _ = db_bind_text(stmt, 1, key)
  let rc = db_step(stmt)
  db_finalize(stmt)
  rc == 100
}

///|
/// Check whether a certificate, its session, or any issuer CA in its chain is revoked (`DMT-014`).
pub fn DreamscapeService::is_cert_or_chain_revoked(
  self : DreamscapeService,
  cert : EnrolledCert,
) -> Bool {
  // 1. Leaf certificate by issuer_ski:serial (kind 0)
  let cert_id_hex = bytes_to_hex(str_to_utf8(cert.issuer_ski_serial))
  if self.is_revoked_entry(REVOKE_KIND_CERT, cert_id_hex) {
    return true
  }
  // 2. Session revocation (kind 1)
  if cert.session_id_hex.length() > 0 &&
    self.is_revoked_entry(REVOKE_KIND_SESSION, cert.session_id_hex) {
    return true
  }
  // 3. Certificate itself if CA version revoked (kind 3)
  if self.is_revoked_entry(REVOKE_KIND_TENANT_CA_VERSION, cert.cert_sha256_hex) {
    return true
  }
  // 4. Walk issuer CA chain (bounded depth 4)
  let mut cur_issuer = cert.issuer_ca_sha256_hex
  let mut depth = 0
  while cur_issuer.length() > 0 && depth < 4 {
    if self.is_revoked_entry(REVOKE_KIND_TENANT_CA_VERSION, cur_issuer) {
      return true
    }
    match self.lookup_cert(cur_issuer) {
      Some(ca_cert) => {
        let ca_ski_hex = bytes_to_hex(str_to_utf8(ca_cert.issuer_ski_serial))
        if self.is_revoked_entry(REVOKE_KIND_CERT, ca_ski_hex) {
          return true
        }
        if ca_cert.issuer_ca_sha256_hex == cur_issuer {
          break
        }
        cur_issuer = ca_cert.issuer_ca_sha256_hex
      }
      None => break
    }
    depth = depth + 1
  }
  false
}

///|
fn DreamscapeService::insert_revocation_entry_tx(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
  reason : Int,
  epoch : Int64,
) -> Result[Bool, ServiceDenial] {
  let key = revocation_entry_key(kind, target_hex)
  let stmt = match
    self.db.prepare(
      "INSERT OR IGNORE INTO revoked_entries(entry_key, kind, target_hex, reason, recorded_epoch) VALUES (?1, ?2, ?3, ?4, ?5)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_INSERT_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, key)
  let _ = db_bind_int64(stmt, 2, kind.to_int64())
  let _ = db_bind_text(stmt, 3, target_hex)
  let _ = db_bind_int64(stmt, 4, reason.to_int64())
  let _ = db_bind_int64(stmt, 5, epoch)
  let rc = db_step(stmt)
  let inserted = self.db.changes() > 0
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "REVOCATION_WRITE_FAILED",
        "failed to persist revocation denial",
      ),
    )
  } else {
    Ok(inserted)
  }
}

///|
fn DreamscapeService::invalidate_leases_for_revocation_tx(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
) -> Unit {
  if kind == REVOKE_KIND_SESSION {
    match
      self.db.prepare(
        "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1",
      ) {
      Ok(st) => {
        let _ = db_bind_text(st, 1, target_hex)
        let _ = db_step(st)
        db_finalize(st)
      }
      Err(_) => ()
    }
  } else if kind == REVOKE_KIND_CERT {
    // target_hex is hex(utf8(issuer_ski_serial))
    match hex_to_bytes(target_hex) {
      Ok(raw) =>
        match utf8_to_str(raw) {
          Ok(ski_serial) =>
            match
              self.db.prepare(
                "UPDATE freshness_leases SET active = 0 WHERE cert_sha256_hex IN (SELECT cert_sha256_hex FROM enrolled_certs WHERE issuer_ski_serial = ?1)",
              ) {
              Ok(st) => {
                let _ = db_bind_text(st, 1, ski_serial)
                let _ = db_step(st)
                db_finalize(st)
              }
              Err(_) => ()
            }
          Err(_) => ()
        }
      Err(_) => ()
    }
  } else if kind == REVOKE_KIND_TENANT_CA_VERSION {
    match
      self.db.prepare(
        "UPDATE freshness_leases SET active = 0 WHERE cert_sha256_hex IN (SELECT cert_sha256_hex FROM enrolled_certs WHERE issuer_ca_sha256_hex = ?1)",
      ) {
      Ok(st) => {
        let _ = db_bind_text(st, 1, target_hex)
        let _ = db_step(st)
        db_finalize(st)
      }
      Err(_) => ()
    }
  }
}

// ============================================================================
// Scoped Audit Receipts (`DMT-020`)
// ============================================================================

///|
fn DreamscapeService::append_audit_tx(
  self : DreamscapeService,
  tenant_id : String,
  workspace_id : String,
  holder_epoch : Int64,
  action : String,
  request_digest_hex : String,
  outcome_code : Int,
  principal_uid : Int64,
  cert_fingerprint_hex : String,
  effect_digest_hex : String,
  recorded_utc_s : Int64,
) -> Result[@contracts.ScopedAuditReceipt, ServiceDenial] {
  let safe_action = redact_sensitive_text(action)
  let safe_ws = redact_sensitive_text(workspace_id)
  let safe_req = redact_sensitive_text(request_digest_hex)
  let safe_cert = redact_sensitive_text(cert_fingerprint_hex)
  let safe_eff = redact_sensitive_text(effect_digest_hex)
  if contains_forbidden_secret_material(safe_action) ||
    contains_forbidden_secret_material(safe_ws) ||
    contains_forbidden_secret_material(safe_req) {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_SECRET_BLOCKED",
        "blocked secret material from entering audit log",
      ),
    )
  }
  let mut last_seq = 0L
  let mut prev_hash = AUDIT_GENESIS_PREV_HASH
  match
    self.db.prepare(
      "SELECT sequence, entry_hash_hex FROM audit_receipts WHERE tenant_id = ?1 ORDER BY sequence DESC LIMIT 1",
    ) {
    Ok(st) => {
      let _ = db_bind_text(st, 1, tenant_id)
      if db_step(st) == 100 {
        last_seq = db_col_int64(st, 0)
        prev_hash = db_col_text(st, 1)
      }
      db_finalize(st)
    }
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "AUDIT_QUERY_FAILED",
          e,
        ),
      )
  }
  let seq = last_seq + 1L
  let receipt_id = "rcpt:" + tenant_id + ":" + seq.to_string()
  let receipt : @contracts.ScopedAuditReceipt = {
    receipt_id,
    tenant_id,
    workspace_id: safe_ws,
    sequence: seq,
    trust_epoch: self.trust_epoch,
    holder_epoch,
    revocation_epoch: self.revocation_epoch,
    action: safe_action,
    request_digest_hex: safe_req,
    outcome_code,
  }
  let entry_hash_hex = compute_audit_entry_hash(
    receipt,
    principal_uid,
    safe_cert,
    self.policy_digest_hex,
    safe_eff,
    recorded_utc_s,
    prev_hash,
  )
  let stmt = match
    self.db.prepare(
      "INSERT INTO audit_receipts(tenant_id, sequence, receipt_id, workspace_id, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code, principal_uid, cert_fingerprint_hex, policy_digest_hex, effect_digest_hex, recorded_utc_s, prev_entry_hash_hex, entry_hash_hex) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "AUDIT_INSERT_PREPARE_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, receipt.tenant_id)
  let _ = db_bind_int64(stmt, 2, receipt.sequence)
  let _ = db_bind_text(stmt, 3, receipt.receipt_id)
  let _ = db_bind_text(stmt, 4, receipt.workspace_id)
  let _ = db_bind_int64(stmt, 5, receipt.trust_epoch)
  let _ = db_bind_int64(stmt, 6, receipt.holder_epoch)
  let _ = db_bind_int64(stmt, 7, receipt.revocation_epoch)
  let _ = db_bind_text(stmt, 8, receipt.action)
  let _ = db_bind_text(stmt, 9, receipt.request_digest_hex)
  let _ = db_bind_int64(stmt, 10, receipt.outcome_code.to_int64())
  let _ = db_bind_int64(stmt, 11, principal_uid)
  let _ = db_bind_text(stmt, 12, safe_cert)
  let _ = db_bind_text(stmt, 13, self.policy_digest_hex)
  let _ = db_bind_text(stmt, 14, safe_eff)
  let _ = db_bind_int64(stmt, 15, recorded_utc_s)
  let _ = db_bind_text(stmt, 16, prev_hash)
  let _ = db_bind_text(stmt, 17, entry_hash_hex)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "AUDIT_INSERT_FAILED",
        "failed to persist audit receipt",
      ),
    )
  } else {
    Ok(receipt)
  }
}

///|
/// Tenant-scoped audit receipt lookup (`DMT-020`). Unrelated tenants are denied (exit 3).
pub fn DreamscapeService::query_audit_receipts(
  self : DreamscapeService,
  requester_tenant : String,
  target_tenant : String,
) -> Result[Array[AuditRecord], ServiceDenial] {
  if requester_tenant != target_tenant {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CROSS_TENANT_AUDIT_DENIED",
        "unrelated tenant cannot inspect another tenant's audit receipts",
      ),
    )
  }
  let out : Array[AuditRecord] = []
  let stmt = match
    self.db.prepare(
      "SELECT tenant_id, sequence, receipt_id, workspace_id, trust_epoch, holder_epoch, revocation_epoch, action, request_digest_hex, outcome_code, principal_uid, cert_fingerprint_hex, policy_digest_hex, effect_digest_hex, recorded_utc_s, prev_entry_hash_hex, entry_hash_hex FROM audit_receipts WHERE tenant_id = ?1 ORDER BY sequence ASC",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "AUDIT_QUERY_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, target_tenant)
  while db_step(stmt) == 100 {
    let receipt : @contracts.ScopedAuditReceipt = {
      receipt_id: db_col_text(stmt, 2),
      tenant_id: db_col_text(stmt, 0),
      workspace_id: db_col_text(stmt, 3),
      sequence: db_col_int64(stmt, 1),
      trust_epoch: db_col_int64(stmt, 4),
      holder_epoch: db_col_int64(stmt, 5),
      revocation_epoch: db_col_int64(stmt, 6),
      action: db_col_text(stmt, 7),
      request_digest_hex: db_col_text(stmt, 8),
      outcome_code: db_col_int64(stmt, 9).to_int(),
    }
    out.push({
      receipt,
      principal_uid: db_col_int64(stmt, 10),
      cert_fingerprint_hex: db_col_text(stmt, 11),
      policy_digest_hex: db_col_text(stmt, 12),
      effect_digest_hex: db_col_text(stmt, 13),
      recorded_utc_s: db_col_int64(stmt, 14),
      prev_entry_hash_hex: db_col_text(stmt, 15),
      entry_hash_hex: db_col_text(stmt, 16),
    })
  }
  db_finalize(stmt)
  Ok(out)
}

///|
fn DreamscapeService::record_denial_audit(
  self : DreamscapeService,
  tenant_id : String,
  workspace_id : String,
  action : String,
  request_digest_hex : String,
  denial : ServiceDenial,
  principal_uid : Int64,
  cert_fingerprint_hex : String,
  now_utc_s : Int64,
) -> Unit {
  if tenant_id.length() == 0 {
    return
  }
  let holder_ep = match self.load_workspace(tenant_id, workspace_id) {
    Some(w) => w.holder_epoch
    None => 0L
  }
  let _ = self.db.exec("BEGIN IMMEDIATE")
  let _ = self.append_audit_tx(
    tenant_id,
    workspace_id,
    holder_ep,
    action + ":denied:" + denial.error_code,
    request_digest_hex,
    denial.exit_code(),
    principal_uid,
    cert_fingerprint_hex,
    "",
    now_utc_s,
  )
  let _ = self.db.exec("COMMIT")
}

// ============================================================================
// Monotonic Revocation Batch Import & Local Immediate Revocation (`DMT-014`, `DMT-015`)
// ============================================================================

///|
/// Import a signed, hash-linked revocation batch for a recognized issuer (`DMT-015`).
/// Enforces contiguous sequence, exact `previous_sha256` link, protected high-water
/// monotonicity, and permanent retention of prior denials (omissions never un-revoke).
pub fn DreamscapeService::import_revocation_batch(
  self : DreamscapeService,
  env : SignedEnvelope,
  now_utc_s : Int64,
) -> Result[RevocationImportOutcome, ServiceDenial] {
  if self.rollback_detected {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "HIGH_WATER_ROLLBACK_DETECTED",
        "service failed closed on high-water rollback",
      ),
    )
  }
  if now_utc_s < self.high_water.high_water_utc_s {
    self.rollback_detected = true
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CLOCK_ROLLBACK_DETECTED",
        "trusted UTC clock regressed below high-water mark",
      ),
    )
  }
  // Decode canonical body first to find issuer cert
  let raw_cbor = match
    cbor_decode_canonical_exact(env.body_bytes, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_BODY", e),
      )
  }
  let batch = match decode_revocation_batch_body(raw_cbor) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !constant_time_eq_bytes(batch.instance_id, self.instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_INSTANCE_MISMATCH",
        "revocation batch targets different instance",
      ),
    )
  }
  if batch.sequence <= 0L {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "REVOCATION_INVALID_SEQUENCE",
        "revocation sequence must be positive",
      ),
    )
  }
  if batch.next_update_utc_s <= batch.issued_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "REVOCATION_INVALID_WINDOW",
        "next_update_utc_s must exceed issued_utc_s",
      ),
    )
  }
  match validate_revocation_entries_canonical(batch.entries) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let issuer_hex = bytes_to_hex(batch.issuer_cert_der_sha256)
  let issuer_cert = match self.lookup_cert(issuer_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "REVOCATION_UNKNOWN_ISSUER",
          "unrecognized revocation issuer certificate",
        ),
      )
  }
  let is_ca_issuer = issuer_cert.scope.role == @contracts.CertRole::MasterCa ||
    issuer_cert.scope.role == @contracts.CertRole::TeamCa ||
    issuer_cert.scope.role == @contracts.CertRole::TenantCa ||
    issuer_cert.scope.role == @contracts.CertRole::CoordinatorCa
  if !is_ca_issuer ||
    (issuer_cert.scope.capability_mask & @contracts.CAP_REVOKE) == 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_ISSUER_UNAUTHORIZED",
        "certificate lacks CA revocation authority",
      ),
    )
  }
  // Verify Ed25519 signature over domain + 0x00 + canonical body
  match verify_signed_envelope(DOMAIN_REVOCATION_V1, env, issuer_cert.public_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let batch_sha256_hex = sha256_bytes_hex(env.body_bytes)
  let prev_hex = bytes_to_hex(batch.previous_sha256)
  // Acquire exclusive publication guard transaction
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  let cursors = self.load_issuer_cursors()
  let cur_opt = cursors.get(issuer_hex)
  let (cur_seq, cur_hash) = match cur_opt {
    Some(c) => (c.last_sequence, c.last_batch_sha256_hex)
    None => (0L, REVOCATION_GENESIS_PREV_HEX)
  }
  // Check external high-water for this issuer too
  let hw_seq = match self.high_water.issuer_sequences.get(issuer_hex) {
    Some(s) => s
    None => 0L
  }
  if cur_seq < hw_seq {
    let _ = self.db.exec("ROLLBACK")
    self.rollback_detected = true
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "ISSUER_REVOCATION_ROLLBACK",
        "issuer sequence in DB lower than protected high-water mark",
      ),
    )
  }
  // Exact duplicate receipt check
  if batch.sequence == cur_seq && constant_time_eq_str(batch_sha256_hex, cur_hash) {
    let _ = self.db.exec("ROLLBACK")
    return Ok(RevocationImportOutcome::DuplicateReceipt(cur_seq))
  }
  // Reject older, conflicting-same, or gapped/reordered sequence
  if batch.sequence <= cur_seq {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_STALE_OR_CONFLICTING_SEQ",
        "revocation batch sequence is older than or conflicts with high-water sequence",
      ),
    )
  }
  if batch.sequence != cur_seq + 1L {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_SEQUENCE_GAP",
        "revocation batch sequence is reordered or has a gap",
      ),
    )
  }
  if !constant_time_eq_str(prev_hex, cur_hash) {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_PREV_HASH_MISMATCH",
        "revocation batch previous_sha256 does not chain to prior batch",
      ),
    )
  }
  // Advance epochs monotonically and insert all denials (INSERT OR IGNORE -> omissions NEVER remove prior denials!)
  let next_rev_epoch = self.revocation_epoch + 1L
  let next_ctrl_epoch = self.control_epoch + 1L
  let mut added = 0
  for entry in batch.entries {
    let tid_hex = bytes_to_hex(entry.target_id)
    match
      self.insert_revocation_entry_tx(
        entry.kind,
        tid_hex,
        entry.reason,
        next_rev_epoch,
      ) {
      Ok(was_new) => {
        if was_new {
          added = added + 1
        }
        self.invalidate_leases_for_revocation_tx(entry.kind, tid_hex)
      }
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  let up_stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO revocation_issuers(issuer_sha256_hex, last_sequence, last_batch_sha256_hex, next_update_utc_s, last_sync_utc_s) VALUES (?1, ?2, ?3, ?4, ?5)",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_CURSOR_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(up_stmt, 1, issuer_hex)
  let _ = db_bind_int64(up_stmt, 2, batch.sequence)
  let _ = db_bind_text(up_stmt, 3, batch_sha256_hex)
  let _ = db_bind_int64(up_stmt, 4, batch.next_update_utc_s)
  let _ = db_bind_int64(up_stmt, 5, now_utc_s)
  let urc = db_step(up_stmt)
  db_finalize(up_stmt)
  if urc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "REVOCATION_CURSOR_WRITE_FAILED",
        "failed to update revocation cursor",
      ),
    )
  }
  let _ = db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "")
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "")
  if now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
  }
  let audit_tenant = if issuer_cert.scope.tenant_id.length() > 0 {
    issuer_cert.scope.tenant_id
  } else {
    "system"
  }
  let _ = self.append_audit_tx(
    audit_tenant,
    "revocation",
    0L,
    "revocation:import_batch",
    batch_sha256_hex,
    0,
    issuer_cert.bound_uid,
    issuer_hex,
    batch_sha256_hex,
    now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.revocation_epoch = next_rev_epoch
  self.control_epoch = next_ctrl_epoch
  self.high_water.issuer_sequences.set(issuer_hex, batch.sequence)
  match self.sync_high_water(now_utc_s) {
    Ok(_) => Ok(RevocationImportOutcome::Applied(batch.sequence, added))
    Err(e) => Err(e)
  }
}

///|
/// Local immediate revocation committed under the same publication guard used by
/// flush/mutation publication (`DMT-014`). Works while Master signer is offline.
/// Supports leaf cert, session, tenant CA version, and optional cascade launch lineage.
pub fn DreamscapeService::commit_local_revocation(
  self : DreamscapeService,
  revoker_cert_sha256_hex : String,
  kind : Int,
  target_id : Bytes,
  reason : Int,
  cascade_launch_id : String?,
  now_utc_s : Int64,
) -> Result[Int64, ServiceDenial] {
  if self.rollback_detected {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "HIGH_WATER_ROLLBACK_DETECTED",
        "service failed closed on high-water rollback",
      ),
    )
  }
  let revoker = match self.lookup_cert(revoker_cert_sha256_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "REVOKER_UNKNOWN",
          "revoker certificate not enrolled",
        ),
      )
  }
  if !revoker.is_revoker ||
    (revoker.scope.capability_mask & @contracts.CAP_REVOKE) == 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOKER_UNAUTHORIZED",
        "principal lacks local revocation authority",
      ),
    )
  }
  if self.is_cert_or_chain_revoked(revoker) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOKER_REVOKED",
        "revoker certificate is itself revoked",
      ),
    )
  }
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  let next_rev_epoch = self.revocation_epoch + 1L
  let next_ctrl_epoch = self.control_epoch + 1L
  let target_hex = bytes_to_hex(target_id)
  match
    self.insert_revocation_entry_tx(kind, target_hex, reason, next_rev_epoch) {
    Ok(_) => self.invalidate_leases_for_revocation_tx(kind, target_hex)
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  // Optional cascade across entire launch lineage
  match cascade_launch_id {
    Some(lid) => {
      let sess_ids : Array[String] = []
      match
        self.db.prepare(
          "SELECT session_id_hex FROM enrolled_certs WHERE launch_id = ?1 AND session_id_hex != ''",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, lid)
          while db_step(st) == 100 {
            sess_ids.push(db_col_text(st, 0))
          }
          db_finalize(st)
        }
        Err(_) => ()
      }
      for sid in sess_ids {
        let _ = self.insert_revocation_entry_tx(
          REVOKE_KIND_SESSION,
          sid,
          reason,
          next_rev_epoch,
        )
        self.invalidate_leases_for_revocation_tx(REVOKE_KIND_SESSION, sid)
      }
    }
    None => ()
  }
  let _ = db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "")
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "")
  if now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
  }
  let audit_tenant = if revoker.scope.tenant_id.length() > 0 {
    revoker.scope.tenant_id
  } else {
    "system"
  }
  let _ = self.append_audit_tx(
    audit_tenant,
    "revocation",
    0L,
    "revocation:local_commit",
    sha256_hex(revocation_entry_key(kind, target_hex)),
    0,
    revoker.bound_uid,
    revoker_cert_sha256_hex,
    target_hex,
    now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.revocation_epoch = next_rev_epoch
  self.control_epoch = next_ctrl_epoch
  match self.sync_high_water(now_utc_s) {
    Ok(_) => Ok(next_rev_epoch)
    Err(e) => Err(e)
  }
}

// ============================================================================
// Sessions, Pending Deliveries, Freshness Leases & Lifecycle Fencing (`DMT-017`)
// ============================================================================

///|
fn DreamscapeService::ensure_session_row(
  self : DreamscapeService,
  session_id_hex : String,
  tenant_id : String,
  workspace_id : String,
  launch_id : String,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT OR IGNORE INTO sessions(session_id_hex, tenant_id, workspace_id, launch_id, lifecycle_epoch, compaction_pending, compaction_token, last_checkpoint_hex, closed) VALUES (?1,?2,?3,?4,0,0,'','',0)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SESSION_INSERT_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, session_id_hex)
  let _ = db_bind_text(stmt, 2, tenant_id)
  let _ = db_bind_text(stmt, 3, workspace_id)
  let _ = db_bind_text(stmt, 4, launch_id)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "SESSION_WRITE_FAILED",
        "failed to create session row",
      ),
    )
  } else {
    Ok(())
  }
}

///|
pub fn DreamscapeService::load_session(
  self : DreamscapeService,
  session_id_hex : String,
) -> SessionState? {
  let stmt = match
    self.db.prepare(
      "SELECT session_id_hex, tenant_id, workspace_id, launch_id, lifecycle_epoch, compaction_pending, compaction_token, last_checkpoint_hex, closed FROM sessions WHERE session_id_hex = ?1",
    ) {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, session_id_hex)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    Some({
      session_id_hex: db_col_text(stmt, 0),
      tenant_id: db_col_text(stmt, 1),
      workspace_id: db_col_text(stmt, 2),
      launch_id: db_col_text(stmt, 3),
      lifecycle_epoch: db_col_int64(stmt, 4),
      compaction_pending: db_col_int64(stmt, 5) != 0L,
      compaction_token: db_col_text(stmt, 6),
      last_checkpoint_hex: db_col_text(stmt, 7),
      closed: db_col_int64(stmt, 8) != 0L,
    })
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
pub fn DreamscapeService::register_pending_delivery(
  self : DreamscapeService,
  delivery_id : String,
  session_id_hex : String,
  connection_id : String,
  packet_digest_hex : String,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO pending_deliveries(delivery_id, session_id_hex, connection_id, packet_digest_hex, active) VALUES (?1,?2,?3,?4,1)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DELIVERY_INSERT_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, delivery_id)
  let _ = db_bind_text(stmt, 2, session_id_hex)
  let _ = db_bind_text(stmt, 3, connection_id)
  let _ = db_bind_text(stmt, 4, packet_digest_hex)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "DELIVERY_WRITE_FAILED",
        "failed to persist pending delivery",
      ),
    )
  } else {
    Ok(())
  }
}

///|
pub fn DreamscapeService::is_pending_delivery_active(
  self : DreamscapeService,
  delivery_id : String,
) -> Bool {
  let stmt = match
    self.db.prepare(
      "SELECT active FROM pending_deliveries WHERE delivery_id = ?1",
    ) {
    Ok(s) => s
    Err(_) => return false
  }
  let _ = db_bind_text(stmt, 1, delivery_id)
  let rc = db_step(stmt)
  let active = rc == 100 && db_col_int64(stmt, 0) != 0L
  db_finalize(stmt)
  active
}

///|
pub fn DreamscapeService::load_lease(
  self : DreamscapeService,
  lease_id_hex : String,
) -> FreshnessLeaseRecord? {
  let stmt = match
    self.db.prepare(
      "SELECT lease_id_hex, tenant_id, workspace_id, launch_id, session_id_hex, cert_sha256_hex, boot_id, policy_digest_hex, authority_rev, packet_digest_hex, lifecycle_epoch, revocation_epoch, holder_epoch, issued_mono_ms, issued_utc_ms, expires_utc_ms, max_turns, max_tokens, used_turns, used_tokens, active FROM freshness_leases WHERE lease_id_hex = ?1",
    ) {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, lease_id_hex)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    Some({
      lease_id_hex: db_col_text(stmt, 0),
      tenant_id: db_col_text(stmt, 1),
      workspace_id: db_col_text(stmt, 2),
      launch_id: db_col_text(stmt, 3),
      session_id_hex: db_col_text(stmt, 4),
      cert_sha256_hex: db_col_text(stmt, 5),
      boot_id: db_col_text(stmt, 6),
      policy_digest_hex: db_col_text(stmt, 7),
      authority_rev: db_col_int64(stmt, 8),
      packet_digest_hex: db_col_text(stmt, 9),
      lifecycle_epoch: db_col_int64(stmt, 10),
      revocation_epoch: db_col_int64(stmt, 11),
      holder_epoch: db_col_int64(stmt, 12),
      issued_mono_ms: db_col_int64(stmt, 13),
      issued_utc_ms: db_col_int64(stmt, 14),
      expires_utc_ms: db_col_int64(stmt, 15),
      max_turns: db_col_int64(stmt, 16).to_int(),
      max_tokens: db_col_int64(stmt, 17),
      used_turns: db_col_int64(stmt, 18).to_int(),
      used_tokens: db_col_int64(stmt, 19),
      active: db_col_int64(stmt, 20) != 0L,
    })
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
/// Issue a fresh leaf-bound freshness lease after authorized recall delivery (`DMT-016`, `DMT-017`).
pub fn DreamscapeService::issue_recall_lease(
  self : DreamscapeService,
  cert_sha256_hex : String,
  peer : PeerCredentials,
  launch_id : String,
  workspace_id : String,
  packet_digest_hex : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
) -> Result[FreshnessLeaseRecord, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let cert = match self.lookup_cert(cert_sha256_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CERT_UNKNOWN",
          "certificate not enrolled",
        ),
      )
  }
  if cert.scope.role != @contracts.CertRole::SessionLeaf {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_ROLE_INVALID",
        "only session leaves can obtain freshness leases",
      ),
    )
  }
  if cert.bound_uid != peer.uid || cert.bound_gid != peer.gid {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "PEER_CREDENTIAL_MISMATCH",
        "SO_PEERCRED mismatch on recall lease issuance",
      ),
    )
  }
  if cert.launch_id != launch_id {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "LAUNCH_MISMATCH",
        "launch identity mismatch on recall lease issuance",
      ),
    )
  }
  if (cert.scope.capability_mask & @contracts.CAP_CONTEXT_RECALL) == 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "MISSING_RECALL_CAPABILITY",
        "certificate lacks context:recall capability",
      ),
    )
  }
  let target : ConcreteTarget = {
    tenant: cert.scope.tenant_id,
    workspace: Some(workspace_id),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  match validate_concrete_target(target) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !target_within_cert_scope(target, cert.scope) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SCOPE_DENIED",
        "workspace outside certificate scope",
      ),
    )
  }
  if self.is_cert_or_chain_revoked(cert) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CREDENTIAL_REVOKED",
        "revoked session or issuer chain cannot obtain recall lease",
      ),
    )
  }
  let now_utc_ms = now_utc_s * 1000L
  if now_utc_ms < cert.scope.not_before_ms ||
    now_utc_ms >= cert.scope.not_after_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "certificate outside validity interval",
      ),
    )
  }
  let _ = self.ensure_session_row(
    cert.session_id_hex,
    cert.scope.tenant_id,
    workspace_id,
    launch_id,
  )
  let sess = match self.load_session(cert.session_id_hex) {
    Some(s) => s
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SESSION_LOAD_FAILED",
          "failed to load session state",
        ),
      )
  }
  if sess.closed {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_CLOSED",
        "closed session cannot renew or obtain recall lease",
      ),
    )
  }
  if sess.compaction_pending {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "COMPACTION_IN_PROGRESS",
        "recall blocked until matching post_compact completes",
      ),
    )
  }
  let ws = match self.load_workspace(cert.scope.tenant_id, workspace_id) {
    Some(w) => w
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not registered",
        ),
      )
  }
  let expires_utc_ms = match
    compute_effective_lease_expiry_ms(
      now_utc_ms,
      cert.scope.not_after_ms,
      cert.scope.limits.max_lease_ttl_ms,
      DEFAULT_POLICY_LEASE_TTL_MS,
    ) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let rand_id = match os_random_bytes(32) {
    Ok(b) => b
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "ENTROPY_UNAVAILABLE",
          e,
        ),
      )
  }
  let lease_id_hex = bytes_to_hex(rand_id)
  let rec : FreshnessLeaseRecord = {
    lease_id_hex,
    tenant_id: cert.scope.tenant_id,
    workspace_id,
    launch_id,
    session_id_hex: cert.session_id_hex,
    cert_sha256_hex: cert.cert_sha256_hex,
    boot_id: self.boot_id,
    policy_digest_hex: self.policy_digest_hex,
    authority_rev: self.control_epoch,
    packet_digest_hex,
    lifecycle_epoch: sess.lifecycle_epoch,
    revocation_epoch: self.revocation_epoch,
    holder_epoch: ws.holder_epoch,
    issued_mono_ms: now_mono_ms,
    issued_utc_ms: now_utc_ms,
    expires_utc_ms,
    max_turns: cert.scope.limits.max_lease_turns,
    max_tokens: cert.scope.limits.max_lease_tokens,
    used_turns: 0,
    used_tokens: 0L,
    active: true,
  }
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  let stmt = match
    self.db.prepare(
      "INSERT INTO freshness_leases(lease_id_hex, tenant_id, workspace_id, launch_id, session_id_hex, cert_sha256_hex, boot_id, policy_digest_hex, authority_rev, packet_digest_hex, lifecycle_epoch, revocation_epoch, holder_epoch, issued_mono_ms, issued_utc_ms, expires_utc_ms, max_turns, max_tokens, used_turns, used_tokens, active) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,0,0,1)",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "LEASE_INSERT_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(stmt, 1, rec.lease_id_hex)
  let _ = db_bind_text(stmt, 2, rec.tenant_id)
  let _ = db_bind_text(stmt, 3, rec.workspace_id)
  let _ = db_bind_text(stmt, 4, rec.launch_id)
  let _ = db_bind_text(stmt, 5, rec.session_id_hex)
  let _ = db_bind_text(stmt, 6, rec.cert_sha256_hex)
  let _ = db_bind_text(stmt, 7, rec.boot_id)
  let _ = db_bind_text(stmt, 8, rec.policy_digest_hex)
  let _ = db_bind_int64(stmt, 9, rec.authority_rev)
  let _ = db_bind_text(stmt, 10, rec.packet_digest_hex)
  let _ = db_bind_int64(stmt, 11, rec.lifecycle_epoch)
  let _ = db_bind_int64(stmt, 12, rec.revocation_epoch)
  let _ = db_bind_int64(stmt, 13, rec.holder_epoch)
  let _ = db_bind_int64(stmt, 14, rec.issued_mono_ms)
  let _ = db_bind_int64(stmt, 15, rec.issued_utc_ms)
  let _ = db_bind_int64(stmt, 16, rec.expires_utc_ms)
  let _ = db_bind_int64(stmt, 17, rec.max_turns.to_int64())
  let _ = db_bind_int64(stmt, 18, rec.max_tokens)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "LEASE_WRITE_FAILED",
        "failed to persist freshness lease",
      ),
    )
  }
  let _ = self.append_audit_tx(
    rec.tenant_id,
    rec.workspace_id,
    ws.holder_epoch,
    "context:recall:lease_issued",
    packet_digest_hex,
    0,
    peer.uid,
    cert.cert_sha256_hex,
    sha256_hex(rec.lease_id_hex),
    now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => Ok(rec)
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
}

///|
/// Handle all four lifecycle lease-fencing events durably across restarts (`DMT-017`):
/// - `PreCompact`: advances fence epoch, invalidates leases & pending deliveries, records compaction_token
/// - `PostCompact`: requires matching outstanding compaction_token, records checkpoint, opens new recall epoch, NEVER revives old leases
/// - `Disconnect`: fences connection challenges, advances fence epoch, invalidates leases & pending deliveries
/// - `Close`: marks session permanently closed, disables renewal & future recall, invalidates all leases & pending deliveries
pub fn DreamscapeService::handle_lifecycle_event(
  self : DreamscapeService,
  event : @contracts.LifecycleEvent,
  session_id_hex : String,
  connection_id : String,
  compaction_token : String,
  checkpoint_digest_hex : String,
  now_utc_s : Int64,
) -> Result[LifecycleFenceOutcome, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let sess = match self.load_session(session_id_hex) {
    Some(s) => s
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "SESSION_NOT_FOUND",
          "session not found for lifecycle event",
        ),
      )
  }
  if sess.closed {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_ALREADY_CLOSED",
        "closed session cannot process further lifecycle events",
      ),
    )
  }
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  let mut new_epoch = sess.lifecycle_epoch
  let mut inv_leases = 0
  let mut cancel_deliv = 0
  let mut out_token = sess.compaction_token
  let mut now_closed = sess.closed
  let event_label = match event {
    PreCompact => {
      if sess.compaction_pending {
        let _ = self.db.exec("ROLLBACK")
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "COMPACTION_ALREADY_PENDING",
            "pre_compact already outstanding for session",
          ),
        )
      }
      new_epoch = sess.lifecycle_epoch + 1L
      out_token = if compaction_token.length() > 0 {
        compaction_token
      } else {
        "compact:" + session_id_hex + ":" + new_epoch.to_string()
      }
      match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 1, compaction_token = ?2 WHERE session_id_hex = ?3",
        ) {
        Ok(st) => {
          let _ = db_bind_int64(st, 1, new_epoch)
          let _ = db_bind_text(st, 2, out_token)
          let _ = db_bind_text(st, 3, session_id_hex)
          let _ = db_step(st)
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_step(st)
          inv_leases = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_step(st)
          cancel_deliv = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      "lifecycle:pre_compact"
    }
    PostCompact => {
      if !sess.compaction_pending ||
        compaction_token.length() == 0 ||
        !constant_time_eq_str(sess.compaction_token, compaction_token) {
        let _ = self.db.exec("ROLLBACK")
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "POST_COMPACT_NO_MATCHING_PRE_COMPACT",
            "post_compact requires matching outstanding pre_compact event",
          ),
        )
      }
      if checkpoint_digest_hex.length() != 64 {
        let _ = self.db.exec("ROLLBACK")
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_CHECKPOINT_DIGEST",
            "post_compact requires 64-hex verified checkpoint digest",
          ),
        )
      }
      new_epoch = sess.lifecycle_epoch + 1L
      out_token = ""
      // NEVER revives old leases — explicitly keeps all prior leases active=0 and opens new recall epoch
      match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 0, compaction_token = '', last_checkpoint_hex = ?2 WHERE session_id_hex = ?3",
        ) {
        Ok(st) => {
          let _ = db_bind_int64(st, 1, new_epoch)
          let _ = db_bind_text(st, 2, checkpoint_digest_hex)
          let _ = db_bind_text(st, 3, session_id_hex)
          let _ = db_step(st)
          db_finalize(st)
        }
        Err(_) => ()
      }
      "lifecycle:post_compact"
    }
    Disconnect => {
      new_epoch = sess.lifecycle_epoch + 1L
      let _ = self.challenges.fence_connection(connection_id)
      match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1 WHERE session_id_hex = ?2",
        ) {
        Ok(st) => {
          let _ = db_bind_int64(st, 1, new_epoch)
          let _ = db_bind_text(st, 2, session_id_hex)
          let _ = db_step(st)
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_step(st)
          inv_leases = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE (session_id_hex = ?1 OR connection_id = ?2) AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_bind_text(st, 2, connection_id)
          let _ = db_step(st)
          cancel_deliv = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      "lifecycle:disconnect"
    }
    Close => {
      new_epoch = sess.lifecycle_epoch + 1L
      now_closed = true
      out_token = ""
      let _ = self.challenges.fence_connection(connection_id)
      match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 0, compaction_token = '', closed = 1 WHERE session_id_hex = ?2",
        ) {
        Ok(st) => {
          let _ = db_bind_int64(st, 1, new_epoch)
          let _ = db_bind_text(st, 2, session_id_hex)
          let _ = db_step(st)
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_step(st)
          inv_leases = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(st) => {
          let _ = db_bind_text(st, 1, session_id_hex)
          let _ = db_step(st)
          cancel_deliv = self.db.changes()
          db_finalize(st)
        }
        Err(_) => ()
      }
      "lifecycle:close"
    }
  }
  let next_ctrl = self.control_epoch + 1L
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl, "")
  if now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
  }
  let _ = self.append_audit_tx(
    sess.tenant_id,
    sess.workspace_id,
    0L,
    event_label,
    sha256_hex(session_id_hex + ":" + new_epoch.to_string()),
    0,
    0L,
    "",
    checkpoint_digest_hex,
    now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.control_epoch = next_ctrl
  let _ = self.sync_high_water(now_utc_s)
  Ok({
    event,
    session_id_hex,
    new_lifecycle_epoch: new_epoch,
    invalidated_leases: inv_leases,
    cancelled_deliveries: cancel_deliv,
    compaction_token: out_token,
    session_closed: now_closed,
  })
}

// ============================================================================
// Certified Cross-Model Holder Transfer & Provider Reservations (`DMT-024`)
// ============================================================================

///|
pub fn DreamscapeService::create_provider_reservation(
  self : DreamscapeService,
  res : ProviderReservation,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO provider_reservations(reservation_id, tenant_id, workspace_id, intent_digest_hex, owner_holder_epoch, owner_cert_hex, status, cost_units, recovered_by_cert_hex) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "RESERVATION_INSERT_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(stmt, 1, res.reservation_id)
  let _ = db_bind_text(stmt, 2, res.tenant_id)
  let _ = db_bind_text(stmt, 3, res.workspace_id)
  let _ = db_bind_text(stmt, 4, res.intent_digest_hex)
  let _ = db_bind_int64(stmt, 5, res.owner_holder_epoch)
  let _ = db_bind_text(stmt, 6, res.owner_cert_hex)
  let _ = db_bind_text(stmt, 7, res.status.label())
  let _ = db_bind_int64(stmt, 8, res.cost_units)
  let _ = db_bind_text(stmt, 9, res.recovered_by_cert_hex)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "RESERVATION_WRITE_FAILED",
        "failed to store provider reservation",
      ),
    )
  } else {
    Ok(())
  }
}

///|
pub fn DreamscapeService::load_provider_reservation(
  self : DreamscapeService,
  reservation_id : String,
) -> ProviderReservation? {
  let stmt = match
    self.db.prepare(
      "SELECT reservation_id, tenant_id, workspace_id, intent_digest_hex, owner_holder_epoch, owner_cert_hex, status, cost_units, recovered_by_cert_hex FROM provider_reservations WHERE reservation_id = ?1",
    ) {
    Ok(s) => s
    Err(_) => return None
  }
  let _ = db_bind_text(stmt, 1, reservation_id)
  let rc = db_step(stmt)
  let res = if rc == 100 {
    Some({
      reservation_id: db_col_text(stmt, 0),
      tenant_id: db_col_text(stmt, 1),
      workspace_id: db_col_text(stmt, 2),
      intent_digest_hex: db_col_text(stmt, 3),
      owner_holder_epoch: db_col_int64(stmt, 4),
      owner_cert_hex: db_col_text(stmt, 5),
      status: parse_provider_reservation_status(db_col_text(stmt, 6)),
      cost_units: db_col_int64(stmt, 7),
      recovered_by_cert_hex: db_col_text(stmt, 8),
    })
  } else {
    None
  }
  db_finalize(stmt)
  res
}

///|
/// Commit a certified cross-model holder transfer (`DMT-024`, `epoch 0 -> 1`).
/// Supports both outgoing-holder authorization (`CAP_HOLDER_TRANSFER`) and
/// authorized Tenant/Master CA override, paired with incoming writer acceptance PoP.
/// Atomically updates K15 head, appends `HandoffEpochTransferEvent`, replaces active holder,
/// revokes outgoing writer cert & signing delegation, and fences outgoing writer leases
/// while preserving active provider reservations until explicit `sign.recover`.
pub fn DreamscapeService::commit_holder_transfer(
  self : DreamscapeService,
  transfer_env : SignedEnvelope,
  accept_env : SignedEnvelope,
  expected_incoming_challenge : Bytes,
  incoming_holder_id : String,
  now_utc_s : Int64,
) -> Result[HandoffEpochTransferEvent, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Decode transfer & accept canonical CBOR
  let t_cbor = match
    cbor_decode_canonical_exact(
      transfer_env.body_bytes,
      MAX_SIGNED_PREIMAGE_BYTES,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_TRANSFER", e),
      )
  }
  let transfer = match decode_holder_transfer_body(t_cbor) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let a_cbor = match
    cbor_decode_canonical_exact(accept_env.body_bytes, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_ACCEPT", e),
      )
  }
  let accept = match decode_holder_accept_body(a_cbor) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if !constant_time_eq_bytes(transfer.instance_id, self.instance_id) ||
    !constant_time_eq_bytes(accept.instance_id, self.instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_INSTANCE_MISMATCH",
        "transfer or accept targets different instance",
      ),
    )
  }
  if now_utc_s > transfer.expires_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_EXPIRED",
        "signed holder transfer expired",
      ),
    )
  }
  // Verify accept binds exact transfer body SHA-256 and incoming challenge
  let transfer_body_hash = sha256_bytes(transfer_env.body_bytes)
  if !constant_time_eq_bytes(accept.transfer_body_sha256, transfer_body_hash) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "ACCEPT_TRANSFER_HASH_MISMATCH",
        "incoming accept record does not bind exact transfer body",
      ),
    )
  }
  if !constant_time_eq_bytes(accept.incoming_challenge, expected_incoming_challenge) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "ACCEPT_CHALLENGE_MISMATCH",
        "incoming accept challenge mismatch",
      ),
    )
  }
  // Lookup authorizing cert (either outgoing writer with CAP_HOLDER_TRANSFER or authorized Tenant/Master CA)
  let auth_hex = bytes_to_hex(transfer.authorizing_cert_sha256)
  let outgoing_hex = bytes_to_hex(transfer.outgoing_writer_cert_sha256)
  let incoming_hex = bytes_to_hex(transfer.incoming_writer_cert_sha256)
  let incoming_spki_hex = bytes_to_hex(transfer.incoming_spki_sha256)
  let auth_cert = match self.lookup_cert(auth_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "TRANSFER_AUTHORIZER_UNKNOWN",
          "authorizing certificate not enrolled",
        ),
      )
  }
  let incoming_cert = match self.lookup_cert(incoming_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "TRANSFER_INCOMING_CERT_UNKNOWN",
          "incoming writer certificate not enrolled",
        ),
      )
  }
  if incoming_cert.scope.role != @contracts.CertRole::SessionLeaf {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_INCOMING_ROLE_INVALID",
        "incoming holder credential must be a designated writer leaf",
      ),
    )
  }
  if !constant_time_eq_str(incoming_cert.spki_sha256_hex, incoming_spki_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_INCOMING_KEY_MISMATCH",
        "incoming public key does not match designated incoming writer leaf",
      ),
    )
  }
  let ws_target : ConcreteTarget = {
    tenant: transfer.tenant,
    workspace: Some(transfer.workspace),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  if !target_within_cert_scope(ws_target, incoming_cert.scope) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_INCOMING_SCOPE_DENIED",
        "incoming writer leaf scope does not cover target workspace",
      ),
    )
  }
  let now_utc_ms = now_utc_s * 1000L
  if now_utc_ms < auth_cert.scope.not_before_ms ||
    now_utc_ms >= auth_cert.scope.not_after_ms ||
    now_utc_ms < incoming_cert.scope.not_before_ms ||
    now_utc_ms >= incoming_cert.scope.not_after_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_CERT_EXPIRED",
        "authorizing or incoming certificate expired",
      ),
    )
  }
  if self.is_cert_or_chain_revoked(auth_cert) ||
    self.is_cert_or_chain_revoked(incoming_cert) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_CERT_REVOKED",
        "authorizing or incoming certificate is revoked",
      ),
    )
  }
  // Verify authorizer role & permission: either outgoing holder with CAP_HOLDER_TRANSFER
  // OR authorized Master/Team/Tenant CA within tenant scope
  let is_ca_override = (
      auth_cert.scope.role == @contracts.CertRole::MasterCa ||
      auth_cert.scope.role == @contracts.CertRole::TeamCa ||
      auth_cert.scope.role == @contracts.CertRole::TenantCa
    ) &&
    (auth_cert.scope.capability_mask & @contracts.CAP_HOLDER_TRANSFER) != 0UL &&
    (
      auth_cert.scope.role == @contracts.CertRole::MasterCa ||
      auth_cert.scope.tenant_id == transfer.tenant
    )
  let is_outgoing_holder_auth = constant_time_eq_str(auth_hex, outgoing_hex) &&
    (auth_cert.scope.capability_mask & @contracts.CAP_HOLDER_TRANSFER) != 0UL &&
    target_within_cert_scope(ws_target, auth_cert.scope)
  if !is_ca_override && !is_outgoing_holder_auth {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_UNAUTHORIZED_SIGNER",
        "signer lacks holder:transfer authority for this workspace",
      ),
    )
  }
  // Verify BOTH cryptographic Ed25519 signatures strictly
  match
    verify_signed_envelope(
      DOMAIN_HOLDER_TRANSFER_V1,
      transfer_env,
      auth_cert.public_key,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    verify_signed_envelope(
      DOMAIN_HOLDER_ACCEPT_V1,
      accept_env,
      incoming_cert.public_key,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let transfer_id_hex = bytes_to_hex(transfer.transfer_id)
  let expected_head_hex = bytes_to_hex(transfer.expected_k15_head_sha256)
  // Execute entire transfer in ONE atomic service control WAL transaction
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  // Reject replay / second commit of same transfer_id
  let dup_check = match
    self.db.prepare(
      "SELECT 1 FROM k15_transfer_events WHERE transfer_id_hex = ?1",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TRANSFER_LOOKUP_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(dup_check, 1, transfer_id_hex)
  let dup_rc = db_step(dup_check)
  db_finalize(dup_check)
  if dup_rc == 100 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_ALREADY_COMMITTED",
        "single-use holder transfer already committed",
      ),
    )
  }
  let ws = match self.load_workspace(transfer.tenant, transfer.workspace) {
    Some(w) => w
    None => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not found",
        ),
      )
    }
  }
  let next_epoch = match
    validate_epoch_advance(
      ws.holder_epoch,
      transfer.expected_epoch,
      transfer.next_epoch,
    ) {
    Ok(e) => e
    Err(err) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(err)
    }
  }
  if !constant_time_eq_str(ws.k15_head_sha256_hex, expected_head_hex) {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_STALE_K15_HEAD",
        "expected K15 head digest does not match live durable head",
      ),
    )
  }
  if !constant_time_eq_str(ws.active_writer_cert_hex, outgoing_hex) {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "TRANSFER_OUTGOING_MISMATCH",
        "outgoing writer certificate does not match current active holder",
      ),
    )
  }
  let new_head_hex = compute_next_k15_head_hex(
    ws.k15_head_sha256_hex,
    transfer_id_hex,
    transfer.tenant,
    transfer.workspace,
    ws.holder_epoch,
    next_epoch,
    outgoing_hex,
    incoming_hex,
    auth_hex,
  )
  // 1. Append typed HandoffEpochTransferEvent
  let ev_stmt = match
    self.db.prepare(
      "INSERT INTO k15_transfer_events(transfer_id_hex, tenant_id, workspace_id, from_epoch, to_epoch, prev_head_hex, new_head_hex, outgoing_cert_hex, incoming_cert_hex, authorizing_cert_hex, committed_utc_s) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11)",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TRANSFER_EVENT_PREPARE_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(ev_stmt, 1, transfer_id_hex)
  let _ = db_bind_text(ev_stmt, 2, transfer.tenant)
  let _ = db_bind_text(ev_stmt, 3, transfer.workspace)
  let _ = db_bind_int64(ev_stmt, 4, ws.holder_epoch)
  let _ = db_bind_int64(ev_stmt, 5, next_epoch)
  let _ = db_bind_text(ev_stmt, 6, ws.k15_head_sha256_hex)
  let _ = db_bind_text(ev_stmt, 7, new_head_hex)
  let _ = db_bind_text(ev_stmt, 8, outgoing_hex)
  let _ = db_bind_text(ev_stmt, 9, incoming_hex)
  let _ = db_bind_text(ev_stmt, 10, auth_hex)
  let _ = db_bind_int64(ev_stmt, 11, now_utc_s)
  let ev_rc = db_step(ev_stmt)
  db_finalize(ev_stmt)
  if ev_rc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "TRANSFER_EVENT_WRITE_FAILED",
        "failed to persist HandoffEpochTransferEvent",
      ),
    )
  }
  // 2. Replace active holder, advance holder_epoch, update K15 head, revoke old signing delegation
  let ws_stmt = match
    self.db.prepare(
      "UPDATE workspaces SET active_holder_id = ?1, holder_epoch = ?2, k15_head_sha256_hex = ?3, active_writer_cert_hex = ?4, active_writer_spki_hex = ?5, signing_delegation_active = 1, generation = generation + 1 WHERE tenant_id = ?6 AND workspace_id = ?7",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TRANSFER_WS_UPDATE_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(ws_stmt, 1, incoming_holder_id)
  let _ = db_bind_int64(ws_stmt, 2, next_epoch)
  let _ = db_bind_text(ws_stmt, 3, new_head_hex)
  let _ = db_bind_text(ws_stmt, 4, incoming_hex)
  let _ = db_bind_text(ws_stmt, 5, incoming_spki_hex)
  let _ = db_bind_text(ws_stmt, 6, transfer.tenant)
  let _ = db_bind_text(ws_stmt, 7, transfer.workspace)
  let ws_rc = db_step(ws_stmt)
  db_finalize(ws_stmt)
  if ws_rc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "TRANSFER_WS_WRITE_FAILED",
        "failed to update workspace active holder",
      ),
    )
  }
  // 3. Revoke outgoing writer certificate + fence ONLY outgoing writer's leases
  //    (independent reader seat leaves keep their read leaves unaffected!)
  let next_rev_epoch = self.revocation_epoch + 1L
  let next_ctrl_epoch = self.control_epoch + 1L
  match self.lookup_cert(outgoing_hex) {
    Some(out_cert) => {
      let out_ski_hex = bytes_to_hex(str_to_utf8(out_cert.issuer_ski_serial))
      let _ = self.insert_revocation_entry_tx(
        REVOKE_KIND_CERT,
        out_ski_hex,
        4, // superseded by holder transfer
        next_rev_epoch,
      )
      if out_cert.session_id_hex.length() > 0 {
        let _ = self.insert_revocation_entry_tx(
          REVOKE_KIND_SESSION,
          out_cert.session_id_hex,
          4,
          next_rev_epoch,
        )
      }
    }
    None => ()
  }
  match
    self.db.prepare(
      "UPDATE freshness_leases SET active = 0 WHERE tenant_id = ?1 AND workspace_id = ?2 AND cert_sha256_hex = ?3",
    ) {
    Ok(st) => {
      let _ = db_bind_text(st, 1, transfer.tenant)
      let _ = db_bind_text(st, 2, transfer.workspace)
      let _ = db_bind_text(st, 3, outgoing_hex)
      let _ = db_step(st)
      db_finalize(st)
    }
    Err(_) => ()
  }
  // Also fence any pre-existing leases held by incoming writer from prior epochs so fresh recall is mandatory!
  match
    self.db.prepare(
      "UPDATE freshness_leases SET active = 0 WHERE tenant_id = ?1 AND workspace_id = ?2 AND cert_sha256_hex = ?3 AND holder_epoch < ?4",
    ) {
    Ok(st) => {
      let _ = db_bind_text(st, 1, transfer.tenant)
      let _ = db_bind_text(st, 2, transfer.workspace)
      let _ = db_bind_text(st, 3, incoming_hex)
      let _ = db_bind_int64(st, 4, next_epoch)
      let _ = db_step(st)
      db_finalize(st)
    }
    Err(_) => ()
  }
  // Note: Provider reservations remain Status=Reserved (charged) until explicit `sign.recover`!
  let _ = db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "")
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "")
  if now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
  }
  let _ = self.append_audit_tx(
    transfer.tenant,
    transfer.workspace,
    next_epoch,
    "holder:transfer",
    bytes_to_hex(transfer_body_hash),
    0,
    auth_cert.bound_uid,
    auth_hex,
    new_head_hex,
    now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.revocation_epoch = next_rev_epoch
  self.control_epoch = next_ctrl_epoch
  let _ = self.sync_high_water(now_utc_s)
  Ok({
    transfer_id_hex,
    tenant_id: transfer.tenant,
    workspace_id: transfer.workspace,
    from_epoch: ws.holder_epoch,
    to_epoch: next_epoch,
    prev_k15_head_hex: ws.k15_head_sha256_hex,
    new_k15_head_hex: new_head_hex,
    outgoing_writer_cert_hex: outgoing_hex,
    incoming_writer_cert_hex: incoming_hex,
    authorizing_cert_hex: auth_hex,
    committed_utc_s: now_utc_s,
  })
}

///|
/// Reconcile / recover a retained provider reservation after holder transfer (`DMT-024` Scenario 2).
/// Requires incoming holder to be the active writer at the current holder epoch,
/// hold `CAP_PROVIDER_RECOVER` (`sign:recover` provider policy), AND present a
/// fresh recall lease issued AT the current holder epoch!
pub fn DreamscapeService::recover_provider_reservation(
  self : DreamscapeService,
  reservation_id : String,
  input : RequestExecutionInput,
) -> Result[ProviderReservation, ServiceDenial] {
  let staged = match self.admit_and_stage_request(input) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if staged.request_body.operation.command_verb != "sign:recover" {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RECOVERY_POLICY_MISMATCH",
        "provider reservation recovery requires sign:recover authorization",
      ),
    )
  }
  let res = match self.load_provider_reservation(reservation_id) {
    Some(r) => r
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "RESERVATION_NOT_FOUND",
          "provider reservation not found",
        ),
      )
  }
  let target_ws = match staged.request_body.target.workspace {
    Some(w) => w
    None => ""
  }
  if res.tenant_id != staged.request_body.target.tenant ||
    res.workspace_id != target_ws {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RESERVATION_SCOPE_MISMATCH",
        "provider reservation belongs to a different tenant or workspace",
      ),
    )
  }
  if res.status != ProviderReservationStatus::Reserved {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "RESERVATION_NOT_PENDING",
        "provider reservation already resolved",
      ),
    )
  }
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_BEGIN_FAILED",
          e,
        ),
      )
  }
  let ws = match self.load_workspace(res.tenant_id, res.workspace_id) {
    Some(w) => w
    None => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not found",
        ),
      )
    }
  }
  if !constant_time_eq_str(ws.active_writer_cert_hex, staged.cert_sha256_hex) {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "NOT_ACTIVE_HOLDER",
        "only active holder can resolve retained provider reservation",
      ),
    )
  }
  let stmt = match
    self.db.prepare(
      "UPDATE provider_reservations SET status = 'reconciled', recovered_by_cert_hex = ?1 WHERE reservation_id = ?2",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "RESERVATION_UPDATE_FAILED",
          e,
        ),
      )
    }
  }
  let _ = db_bind_text(stmt, 1, staged.cert_sha256_hex)
  let _ = db_bind_text(stmt, 2, reservation_id)
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "RESERVATION_WRITE_FAILED",
        "failed to reconcile provider reservation",
      ),
    )
  }
  let next_ctrl = self.control_epoch + 1L
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl, "")
  if input.now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", input.now_utc_s, "")
  }
  let _ = self.append_audit_tx(
    res.tenant_id,
    res.workspace_id,
    ws.holder_epoch,
    "sign:recover",
    staged.intent_digest_hex,
    0,
    input.peer.uid,
    staged.cert_sha256_hex,
    sha256_hex(reservation_id),
    input.now_utc_s,
  )
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.control_epoch = next_ctrl
  let _ = self.sync_high_water(input.now_utc_s)
  res.status = ProviderReservationStatus::Reconciled
  res.recovered_by_cert_hex = staged.cert_sha256_hex
  Ok(res)
}

// ============================================================================
// Core Admission, Owner Approval Verification, Publication Guard & Retry (`DMT-007/008/009/014/018`)
// ============================================================================

///|
fn compute_intent_digest_hex(
  peer_uid : Int64,
  cert_sha256_hex : String,
  op : OperationSpec,
  target : ConcreteTarget,
  args_sha256 : Bytes,
) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("dreamscape.intent.v1")
  sb.write_char('\u0000')
  sb.write_string(peer_uid.to_string())
  sb.write_char('|')
  sb.write_string(cert_sha256_hex)
  sb.write_char('|')
  sb.write_string(op.capability_bit.to_string())
  sb.write_char(':')
  sb.write_string(op.command_verb)
  sb.write_char('|')
  sb.write_string(target.tenant)
  sb.write_char('|')
  match target.workspace {
    Some(w) => sb.write_string(w)
    None => sb.write_string("<null>")
  }
  sb.write_char('|')
  sb.write_string(target.kind.to_string())
  sb.write_char('|')
  match target.resource_id {
    Some(r) => sb.write_string(r)
    None => sb.write_string("<null>")
  }
  sb.write_char('|')
  sb.write_string(bytes_to_hex(args_sha256))
  sha256_hex(sb.to_string())
}

///|
fn DreamscapeService::verify_owner_approval_live(
  self : DreamscapeService,
  req : RequestBody,
  approval_env : SignedEnvelope,
  ws : WorkspaceControlState,
  now_utc_s : Int64,
) -> Result[(ApprovalBody, String), ServiceDenial] {
  let expected_hash = match req.approval_sha256 {
    Some(h) => h
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "APPROVAL_REQUIRED",
          "operation requires signed owner approval",
        ),
      )
  }
  let actual_hash = sha256_bytes(approval_env.body_bytes)
  if !constant_time_eq_bytes(actual_hash, expected_hash) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_HASH_MISMATCH",
        "approval envelope hash does not match request approval_sha256",
      ),
    )
  }
  let raw_cbor = match
    cbor_decode_canonical_exact(
      approval_env.body_bytes,
      MAX_SIGNED_PREIMAGE_BYTES,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_APPROVAL", e),
      )
  }
  let appr = match decode_approval_body(raw_cbor) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if !constant_time_eq_bytes(appr.instance_id, self.instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_INSTANCE_MISMATCH",
        "approval targets different instance",
      ),
    )
  }
  let appr_cert_hex = bytes_to_hex(appr.approval_cert_der_sha256)
  let appr_cert = match self.lookup_cert(appr_cert_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "APPROVAL_CERT_UNKNOWN",
          "approval leaf certificate not enrolled",
        ),
      )
  }
  if !appr_cert.is_approval_leaf ||
    (appr_cert.scope.capability_mask & CAP_PLAN_APPROVE) == 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_CERT_UNAUTHORIZED",
        "certificate lacks approval leaf EKU or plan:approve",
      ),
    )
  }
  let now_utc_ms = now_utc_s * 1000L
  if now_utc_ms < appr_cert.scope.not_before_ms ||
    now_utc_ms >= appr_cert.scope.not_after_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_CERT_EXPIRED",
        "approval leaf certificate expired",
      ),
    )
  }
  if self.is_cert_or_chain_revoked(appr_cert) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_CERT_REVOKED",
        "approval leaf or issuer chain revoked",
      ),
    )
  }
  match
    verify_signed_envelope(DOMAIN_APPROVAL_V1, approval_env, appr_cert.public_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if now_utc_s > appr.expires_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_EXPIRED",
        "owner approval expired",
      ),
    )
  }
  if appr.expires_utc_s - now_utc_s > MAX_APPROVAL_TTL_S {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_TTL_EXCEEDS_MAX",
        "owner approval exceeds 5-minute maximum lifetime",
      ),
    )
  }
  if !constant_time_eq_bytes(appr.session_cert_der_sha256, req.cert_der_sha256) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_LEAF_MISMATCH",
        "approval bound to a different requesting session leaf",
      ),
    )
  }
  if appr.operation != req.operation ||
    appr.target != req.target ||
    !constant_time_eq_bytes(appr.args_sha256, req.args_sha256) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_REQUEST_MISMATCH",
        "approval operation, target, or args mismatch",
      ),
    )
  }
  let plan_hex = bytes_to_hex(appr.reviewed_plan_sha256)
  if !constant_time_eq_str(plan_hex, ws.live_plan_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_PLAN_CHANGED",
        "live reviewed plan changed after approval was signed",
      ),
    )
  }
  let rev_hex = bytes_to_hex(appr.target_revision_sha256)
  if !constant_time_eq_str(rev_hex, ws.target_revision_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_TARGET_REVISION_CHANGED",
        "live target revision changed after approval was signed",
      ),
    )
  }
  // Check whether approval_id has already been consumed (by another request or a completed request)
  let appr_id_hex = bytes_to_hex(appr.approval_id)
  let req_id_hex = bytes_to_hex(req.request_id)
  let cstmt = match
    self.db.prepare(
      "SELECT request_id_hex FROM consumed_approvals WHERE approval_id_hex = ?1",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "APPROVAL_CHECK_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(cstmt, 1, appr_id_hex)
  let crc = db_step(cstmt)
  let consumed_by_req = if crc == 100 { db_col_text(cstmt, 0) } else { "" }
  db_finalize(cstmt)
  if crc == 100 && !constant_time_eq_str(consumed_by_req, req_id_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_ALREADY_CONSUMED",
        "single-use owner approval already consumed",
      ),
    )
  }
  Ok((appr, bytes_to_hex(actual_hash)))
}

///|
/// Phase 1: Full admission validation (availability -> canonical input ->
/// peer/launch/PoP/scope/revocation/holder/approval -> quota -> freshness lease)
/// producing a `StagedPublication` with ZERO target state mutation (`DMT-007`, `DMT-018`).
pub fn DreamscapeService::admit_and_stage_request(
  self : DreamscapeService,
  input : RequestExecutionInput,
) -> Result[StagedPublication, ServiceDenial] {
  // Precedence 1: Authority availability (exit 1)
  match self.check_authority_available(input.now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Precedence 2: Canonical CBOR & concrete target validation (exit 2)
  let req_cbor = match
    cbor_decode_canonical_exact(
      input.envelope.body_bytes,
      MAX_SIGNED_PREIMAGE_BYTES,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_REQUEST", e),
      )
  }
  let req = match decode_request_body(req_cbor) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match validate_concrete_target(req.target) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    cbor_decode_canonical_exact(input.args_cbor, @contracts.MAX_WIRE_FRAME_BYTES) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_ARGS", e),
      )
  }
  let req_digest_hex = sha256_bytes_hex(input.envelope.body_bytes)
  let target_ws = match req.target.workspace {
    Some(w) => w
    None => "*"
  }
  let cert_hex = bytes_to_hex(req.cert_der_sha256)
  // Helper to emit redacted audit denial without mutating target state
  let deny = fn(d : ServiceDenial) -> Result[StagedPublication, ServiceDenial] {
    self.record_denial_audit(
      req.target.tenant,
      target_ws,
      req.operation.command_verb,
      req_digest_hex,
      d,
      input.peer.uid,
      cert_hex,
      input.now_utc_s,
    )
    Err(d)
  }

  // Precedence 3: Authentication, Peer, Launch, PoP, Challenge, Scope, Revocation, Holder, Approval (exit 3)
  if !constant_time_eq_bytes(req.instance_id, self.instance_id) {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "request targets wrong Dreamscape instance",
      ),
    )
  }
  let cert = match self.lookup_cert(cert_hex) {
    Some(c) => c
    None =>
      return deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CERT_UNKNOWN",
          "requesting certificate not enrolled",
        ),
      )
  }
  if cert.scope.role != @contracts.CertRole::SessionLeaf {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_ROLE_INVALID",
        "only session leaves may invoke session RPCs",
      ),
    )
  }
  let now_utc_ms = input.now_utc_s * 1000L
  if now_utc_ms < cert.scope.not_before_ms ||
    now_utc_ms >= cert.scope.not_after_ms {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "session certificate expired or not yet valid",
      ),
    )
  }
  if cert.bound_uid != input.peer.uid || cert.bound_gid != input.peer.gid {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "PEER_CREDENTIAL_MISMATCH",
        "SO_PEERCRED principal does not match enrolled certificate peer",
      ),
    )
  }
  if cert.launch_id != input.launch_id {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "LAUNCH_MISMATCH",
        "request launch identity does not match certificate binding",
      ),
    )
  }
  if bytes_to_hex(req.session_id) != cert.session_id_hex {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_ID_MISMATCH",
        "request session_id does not match enrolled leaf",
      ),
    )
  }
  // Strict Ed25519 PoP verification BEFORE challenge consumption
  match
    verify_signed_envelope(DOMAIN_REQUEST_V1, input.envelope, cert.public_key) {
    Ok(_) => ()
    Err(e) => return deny(e)
  }
  let actual_args_sha = sha256_bytes(input.args_cbor)
  if !constant_time_eq_bytes(actual_args_sha, req.args_sha256) {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "ARGS_DIGEST_MISMATCH",
        "canonical arguments digest does not match signed args_sha256",
      ),
    )
  }
  if input.now_utc_s > req.expires_utc_s {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REQUEST_EXPIRED",
        "signed request expired",
      ),
    )
  }
  let cap_bit_mask = match validate_operation_spec(req.operation) {
    Ok(m) => m
    Err(e) => return deny(e)
  }
  if (cert.scope.capability_mask & cap_bit_mask) == 0UL {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CAPABILITY_DENIED",
        "certificate lacks required capability bit",
      ),
    )
  }
  if !target_within_cert_scope(req.target, cert.scope) {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SCOPE_DENIED",
        "concrete target lies outside certificate namespace",
      ),
    )
  }
  if self.is_cert_or_chain_revoked(cert) {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CREDENTIAL_REVOKED",
        "session certificate, session, or issuer CA is revoked",
      ),
    )
  }
  let sess = match self.load_session(cert.session_id_hex) {
    Some(s) => s
    None =>
      return deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "SESSION_UNKNOWN",
          "session not registered",
        ),
      )
  }
  if sess.closed {
    return deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_CLOSED",
        "closed session denied",
      ),
    )
  }
  // Single-use connection challenge bound to peer, instance, boot_id, connection_id, profile
  match
    self.challenges.validate_and_consume(
      req.connection_challenge,
      input.peer,
      self.instance_id,
      self.boot_id,
      input.connection_id,
      input.profile_id,
      input.now_utc_s,
      input.now_mono_ms,
    ) {
    Ok(_) => ()
    Err(e) => return deny(e)
  }
  let ws = match self.load_workspace(req.target.tenant, target_ws) {
    Some(w) => w
    None =>
      return deny(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "target workspace not registered",
        ),
      )
  }
  // Active holder check for writer / seat-issuance operations (`DMT-024`)
  if operation_requires_active_holder(req.operation) {
    if !constant_time_eq_str(ws.active_writer_cert_hex, cert_hex) {
      return deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "WRITER_FENCED_OR_NOT_HOLDER",
          "requester is not the active workspace holder at current epoch",
        ),
      )
    }
    if req.operation.command_verb == "cert:issue_seat" &&
      !ws.signing_delegation_active {
      return deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "SIGNING_DELEGATION_REVOKED",
          "workspace coordinator signing delegation has been revoked",
        ),
      )
    }
  }
  // Check durable retry intent for (tenant, request_id) BEFORE approval/quota/lease
  // consumption so retries of already-committed or interrupted mutations resolve
  // directly against durable intent/receipt state (`DMT-008`).
  let intent_digest_hex = compute_intent_digest_hex(
    input.peer.uid,
    cert_hex,
    req.operation,
    req.target,
    req.args_sha256,
  )
  let req_id_hex = bytes_to_hex(req.request_id)
  let intent_key = req.target.tenant + ":" + req_id_hex
  let mut existing_intent_status = ""
  match
    self.db.prepare(
      "SELECT intent_digest_hex, status FROM mutation_intents WHERE intent_key = ?1",
    ) {
    Ok(st) => {
      let _ = db_bind_text(st, 1, intent_key)
      if db_step(st) == 100 {
        let prev_dig = db_col_text(st, 0)
        let prev_st = db_col_text(st, 1)
        db_finalize(st)
        if !constant_time_eq_str(prev_dig, intent_digest_hex) {
          return deny(
            make_denial(
              @contracts.DenialCode::AuthorizationDenied,
              "RETRY_INTENT_MISMATCH",
              "retry presented different intent for an existing request_id",
            ),
          )
        }
        existing_intent_status = prev_st
      } else {
        db_finalize(st)
      }
    }
    Err(_) => ()
  }
  let is_terminal_or_pending_retry = existing_intent_status == "committed" ||
    existing_intent_status == "pending_effect" ||
    existing_intent_status == "uncertain"

  // Exact owner approval validation (`DMT-009`)
  let mut verified_approval : ApprovalBody? = None
  let mut verified_approval_hash = ""
  if operation_requires_owner_approval(req.operation) &&
    !is_terminal_or_pending_retry {
    let aenv = match input.approval_envelope {
      Some(a) => a
      None =>
        return deny(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "APPROVAL_REQUIRED",
            "operation requires owner approval envelope",
          ),
        )
    }
    match self.verify_owner_approval_live(req, aenv, ws, input.now_utc_s) {
      Ok((ab, ah)) => {
        verified_approval = Some(ab)
        verified_approval_hash = ah
      }
      Err(e) => return deny(e)
    }
  }
  // Precedence 4: Resource Quotas (exit 4)
  if input.requested_bytes < 0L || input.requested_inodes < 0L {
    return deny(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "NEGATIVE_QUOTA_REQUEST",
        "negative resource request",
      ),
    )
  }
  if !is_terminal_or_pending_retry &&
    (
      ws.used_bytes + input.requested_bytes > cert.scope.limits.max_bytes ||
      ws.used_inodes + input.requested_inodes > cert.scope.limits.max_inodes
    ) {
    return deny(
      make_denial(
        @contracts.DenialCode::QuotaExceeded,
        "QUOTA_EXCEEDED",
        "tenant or session byte/inode ceiling exceeded",
      ),
    )
  }
  // Precedence 5: Leaf-bound freshness lease check (exit 5)
  // Note: If auth (exit 3) failed above, we already returned exit 3 (DMT-018 precedence rule!).
  if operation_requires_fresh_lease(req.operation) &&
    !is_terminal_or_pending_retry {
    let lid_bytes = match req.lease_id {
      Some(b) => b
      None =>
        return deny(
          make_denial(
            @contracts.DenialCode::LeaseFreshnessDenied,
            "LEASE_MISSING",
            "freshness lease required for operation",
          ),
        )
    }
    let lid_hex = bytes_to_hex(lid_bytes)
    let lease = match self.load_lease(lid_hex) {
      Some(l) => l
      None =>
        return deny(
          make_denial(
            @contracts.DenialCode::LeaseFreshnessDenied,
            "LEASE_UNKNOWN",
            "presented freshness lease not found",
          ),
        )
    }
    match
      validate_lease_freshness(
        lease,
        req.target.tenant,
        target_ws,
        input.launch_id,
        cert.session_id_hex,
        cert_hex,
        self.boot_id,
        self.policy_digest_hex,
        sess.lifecycle_epoch,
        self.revocation_epoch,
        ws.holder_epoch,
        operation_requires_active_holder(req.operation),
        now_utc_ms,
        input.now_mono_ms,
        input.turn_cost,
        input.token_cost,
      ) {
      Ok(_) => ()
      Err(e) => return deny(e)
    }
  }
  Ok({
    request_body: req,
    cert_sha256_hex: cert_hex,
    peer: input.peer,
    launch_id: input.launch_id,
    args_cbor: input.args_cbor,
    intent_digest_hex,
    approval_body: verified_approval,
    approval_sha256_hex: verified_approval_hash,
    requested_bytes: input.requested_bytes,
    requested_inodes: input.requested_inodes,
    turn_cost: input.turn_cost,
    token_cost: input.token_cost,
    staged_at_utc_s: input.now_utc_s,
    staged_at_mono_ms: input.now_mono_ms,
  })
}

///|
/// Phase 2: Acquire the exclusive service publication guard (`BEGIN IMMEDIATE`),
/// RE-VALIDATE live revocation, live holder epoch, live session lifecycle, live
/// lease, live plan & revision, single-use approval consumption, and durable
/// mutation retry intent, then publish atomically (`DMT-008`, `DMT-009`, `DMT-014`, `DMT-024`).
pub fn DreamscapeService::commit_staged_publication(
  self : DreamscapeService,
  staged : StagedPublication,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  fault : WriteBoundaryFault,
) -> Result[MutationOutcome, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let req = staged.request_body
  let target_ws = match req.target.workspace {
    Some(w) => w
    None => "*"
  }
  let req_id_hex = bytes_to_hex(req.request_id)
  let intent_key = req.target.tenant + ":" + req_id_hex

  // Enter exclusive publication guard (same guard acquired by revocation & holder transfer!)
  match self.db.exec("BEGIN IMMEDIATE") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "PUBLICATION_GUARD_FAILED",
          e,
        ),
      )
  }
  let abort_deny = fn(d : ServiceDenial) -> Result[MutationOutcome, ServiceDenial] {
    let _ = self.db.exec("ROLLBACK")
    self.record_denial_audit(
      req.target.tenant,
      target_ws,
      req.operation.command_verb,
      staged.intent_digest_hex,
      d,
      staged.peer.uid,
      staged.cert_sha256_hex,
      now_utc_s,
    )
    Err(d)
  }

  // 1. Re-read live cert & revocation state INSIDE publication guard (`DMT-014`)
  let cert = match self.lookup_cert(staged.cert_sha256_hex) {
    Some(c) => c
    None =>
      return abort_deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CERT_UNKNOWN",
          "certificate no longer enrolled at publication boundary",
        ),
      )
  }
  if self.is_cert_or_chain_revoked(cert) {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOKED_AT_PUBLICATION_BOUNDARY",
        "credential or issuer chain revoked before publication boundary",
      ),
    )
  }
  // 2. Re-read live session & workspace state INSIDE publication guard (`DMT-017`, `DMT-024`)
  let sess = match self.load_session(cert.session_id_hex) {
    Some(s) => s
    None =>
      return abort_deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "SESSION_UNKNOWN",
          "session missing at publication boundary",
        ),
      )
  }
  if sess.closed {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_CLOSED_AT_PUBLISH",
        "session closed before publication boundary",
      ),
    )
  }
  let ws = match self.load_workspace(req.target.tenant, target_ws) {
    Some(w) => w
    None =>
      return abort_deny(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace missing at publication boundary",
        ),
      )
  }
  if operation_requires_active_holder(req.operation) {
    if !constant_time_eq_str(ws.active_writer_cert_hex, staged.cert_sha256_hex) {
      return abort_deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "HOLDER_FENCED_AT_PUBLISH",
          "outgoing holder fenced before publication boundary",
        ),
      )
    }
  }
  // 3. Durable mutation retry lookup & reconciliation (`DMT-008`)
  let lookup_stmt = match
    self.db.prepare(
      "SELECT intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id FROM mutation_intents WHERE intent_key = ?1",
    ) {
    Ok(s) => s
    Err(e) =>
      return abort_deny(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "INTENT_LOOKUP_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(lookup_stmt, 1, intent_key)
  let has_existing = db_step(lookup_stmt) == 100
  let existing_digest = if has_existing { db_col_text(lookup_stmt, 0) } else { "" }
  let existing_status = if has_existing { db_col_text(lookup_stmt, 1) } else { "" }
  let existing_comm_gen = if has_existing {
    db_col_int64(lookup_stmt, 3)
  } else {
    0L
  }
  let existing_eff_dig = if has_existing { db_col_text(lookup_stmt, 4) } else { "" }
  let existing_rcpt_id = if has_existing { db_col_text(lookup_stmt, 5) } else { "" }
  db_finalize(lookup_stmt)

  if has_existing {
    // Reject changed intent for the same request_id!
    if !constant_time_eq_str(existing_digest, staged.intent_digest_hex) {
      return abort_deny(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "RETRY_INTENT_MISMATCH",
          "retry presented different intent for an existing request_id",
        ),
      )
    }
    if existing_status == "committed" {
      let _ = self.db.exec("ROLLBACK")
      let rcpt : @contracts.ScopedAuditReceipt = {
        receipt_id: existing_rcpt_id,
        tenant_id: req.target.tenant,
        workspace_id: target_ws,
        sequence: existing_comm_gen,
        trust_epoch: self.trust_epoch,
        holder_epoch: ws.holder_epoch,
        revocation_epoch: self.revocation_epoch,
        action: req.operation.command_verb,
        request_digest_hex: staged.intent_digest_hex,
        outcome_code: 0,
      }
      return Ok(
        MutationOutcome::ReplayedFromReceipt(
          rcpt,
          existing_eff_dig,
          existing_comm_gen,
        ),
      )
    }
    if existing_status == "uncertain" {
      return abort_deny(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "OUTCOME_UNCERTAIN",
          "previous interrupted mutation outcome cannot be established; automatic replay refused",
        ),
      )
    }
    if existing_status == "pending_effect" {
      // Reconcile against committed_effects durable evidence table!
      let ev_check = match
        self.db.prepare(
          "SELECT generation FROM committed_effects WHERE effect_digest_hex = ?1 AND request_id_hex = ?2",
        ) {
        Ok(s) => s
        Err(e) =>
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "RECONCILE_QUERY_FAILED",
              e,
            ),
          )
      }
      let _ = db_bind_text(ev_check, 1, existing_eff_dig)
      let _ = db_bind_text(ev_check, 2, req_id_hex)
      let found_ev = db_step(ev_check) == 100
      let found_gen = if found_ev { db_col_int64(ev_check, 0) } else { 0L }
      db_finalize(ev_check)
      if found_ev {
        // Durable evidence confirms effect ALREADY landed -> finalize receipt without re-executing!
        let rcpt = match
          self.append_audit_tx(
            req.target.tenant,
            target_ws,
            ws.holder_epoch,
            req.operation.command_verb + ":reconciled",
            staged.intent_digest_hex,
            0,
            staged.peer.uid,
            staged.cert_sha256_hex,
            existing_eff_dig,
            now_utc_s,
          ) {
          Ok(r) => r
          Err(e) => return abort_deny(e)
        }
        match
          self.db.prepare(
            "UPDATE mutation_intents SET status = 'committed', committed_generation = ?1, receipt_id = ?2 WHERE intent_key = ?3",
          ) {
          Ok(up) => {
            let _ = db_bind_int64(up, 1, found_gen)
            let _ = db_bind_text(up, 2, rcpt.receipt_id)
            let _ = db_bind_text(up, 3, intent_key)
            let _ = db_step(up)
            db_finalize(up)
          }
          Err(_) => ()
        }
        let next_ctrl = self.control_epoch + 1L
        let _ = db_set_meta(self.db, "control_epoch", next_ctrl, "")
        if now_utc_s > self.high_water_utc_s {
          let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
        }
        let _ = self.db.exec("COMMIT")
        self.control_epoch = next_ctrl
        let _ = self.sync_high_water(now_utc_s)
        return Ok(
          MutationOutcome::ReplayedFromReceipt(rcpt, existing_eff_dig, found_gen),
        )
      } else {
        // Evidence CANNOT establish outcome -> mark Uncertain and REFUSE automatic replay!
        match
          self.db.prepare(
            "UPDATE mutation_intents SET status = 'uncertain' WHERE intent_key = ?1",
          ) {
          Ok(up) => {
            let _ = db_bind_text(up, 1, intent_key)
            let _ = db_step(up)
            db_finalize(up)
          }
          Err(_) => ()
        }
        let _ = self.db.exec("COMMIT")
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "OUTCOME_UNCERTAIN",
            "cannot establish whether interrupted effect committed; refusing automatic replay",
          ),
        )
      }
    }
    // existing_status == "prepared": effect never entered irreversible boundary;
    // safe to continue from prepared intent without double execution.
  }

  // 4. Re-validate live lease inside publication guard
  let mut active_lease_hex = ""
  if operation_requires_fresh_lease(req.operation) {
    let lid_bytes = match req.lease_id {
      Some(b) => b
      None =>
        return abort_deny(
          make_denial(
            @contracts.DenialCode::LeaseFreshnessDenied,
            "LEASE_MISSING",
            "missing freshness lease at publication boundary",
          ),
        )
    }
    active_lease_hex = bytes_to_hex(lid_bytes)
    let lease = match self.load_lease(active_lease_hex) {
      Some(l) => l
      None =>
        return abort_deny(
          make_denial(
            @contracts.DenialCode::LeaseFreshnessDenied,
            "LEASE_UNKNOWN",
            "unknown freshness lease at publication boundary",
          ),
        )
    }
    match
      validate_lease_freshness(
        lease,
        req.target.tenant,
        target_ws,
        staged.launch_id,
        cert.session_id_hex,
        staged.cert_sha256_hex,
        self.boot_id,
        self.policy_digest_hex,
        sess.lifecycle_epoch,
        self.revocation_epoch,
        ws.holder_epoch,
        operation_requires_active_holder(req.operation),
        now_utc_s * 1000L,
        now_mono_ms,
        staged.turn_cost,
        staged.token_cost,
      ) {
      Ok(_) => ()
      Err(e) => return abort_deny(e)
    }
  }

  // 5. Re-validate live plan & target revision and atomically consume single-use approval (`DMT-009`)
  let mut appr_id_hex = ""
  match staged.approval_body {
    Some(appr) => {
      if !constant_time_eq_str(
        bytes_to_hex(appr.reviewed_plan_sha256),
        ws.live_plan_hex,
      ) {
        return abort_deny(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "APPROVAL_PLAN_CHANGED_AT_PUBLISH",
            "live reviewed plan changed before publication",
          ),
        )
      }
      if !constant_time_eq_str(
        bytes_to_hex(appr.target_revision_sha256),
        ws.target_revision_hex,
      ) {
        return abort_deny(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "APPROVAL_REVISION_CHANGED_AT_PUBLISH",
            "live target revision changed before publication",
          ),
        )
      }
      appr_id_hex = bytes_to_hex(appr.approval_id)
      // Single-use atomic consumption via PRIMARY KEY uniqueness!
      if !has_existing {
        let ins_appr = match
          self.db.prepare(
            "INSERT INTO consumed_approvals(approval_id_hex, tenant_id, request_id_hex, approval_sha256_hex, plan_sha256_hex, target_rev_sha256_hex, consumed_utc_s) VALUES (?1,?2,?3,?4,?5,?6,?7)",
          ) {
          Ok(s) => s
          Err(e) =>
            return abort_deny(
              make_denial(
                @contracts.DenialCode::RuntimeUnavailable,
                "APPROVAL_CONSUME_PREPARE_FAILED",
                e,
              ),
            )
        }
        let _ = db_bind_text(ins_appr, 1, appr_id_hex)
        let _ = db_bind_text(ins_appr, 2, req.target.tenant)
        let _ = db_bind_text(ins_appr, 3, req_id_hex)
        let _ = db_bind_text(ins_appr, 4, staged.approval_sha256_hex)
        let _ = db_bind_text(ins_appr, 5, ws.live_plan_hex)
        let _ = db_bind_text(ins_appr, 6, ws.target_revision_hex)
        let _ = db_bind_int64(ins_appr, 7, now_utc_s)
        let arc = db_step(ins_appr)
        db_finalize(ins_appr)
        if arc != 101 {
          return abort_deny(
            make_denial(
              @contracts.DenialCode::AuthorizationDenied,
              "APPROVAL_ALREADY_CONSUMED",
              "concurrent or repeat consumption of single-use owner approval denied",
            ),
          )
        }
      }
    }
    None =>
      if operation_requires_owner_approval(req.operation) {
        return abort_deny(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "APPROVAL_REQUIRED",
            "operation requires owner approval at publication boundary",
          ),
        )
      }
  }

  // Write Boundary 1: Crash before intent persistence
  match fault {
    FailBeforeIntentPersist => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CRASH_BEFORE_INTENT_PERSIST",
          "simulated crash before persisting publication intent",
        ),
      )
    }
    _ => ()
  }

  let next_gen = ws.generation + 1L
  let effect_digest_hex = sha256_hex(
    "dreamscape.effect.v1|" +
    req.target.tenant +
    "|" +
    target_ws +
    "|" +
    req_id_hex +
    "|" +
    staged.intent_digest_hex,
  )

  // Write Boundary 2: Persist intent as `prepared` and simulate crash BEFORE effect runs
  match fault {
    FailAfterIntentBeforeEffect => {
      let istmt = match
        self.db.prepare(
          "INSERT OR REPLACE INTO mutation_intents(intent_key, tenant_id, workspace_id, request_id_hex, intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id, approval_id_hex) VALUES (?1,?2,?3,?4,?5,'prepared',?6,0,?7,'',?8)",
        ) {
        Ok(s) => s
        Err(e) =>
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "INTENT_WRITE_FAILED",
              e,
            ),
          )
      }
      let _ = db_bind_text(istmt, 1, intent_key)
      let _ = db_bind_text(istmt, 2, req.target.tenant)
      let _ = db_bind_text(istmt, 3, target_ws)
      let _ = db_bind_text(istmt, 4, req_id_hex)
      let _ = db_bind_text(istmt, 5, staged.intent_digest_hex)
      let _ = db_bind_int64(istmt, 6, next_gen)
      let _ = db_bind_text(istmt, 7, effect_digest_hex)
      let _ = db_bind_text(istmt, 8, appr_id_hex)
      let _ = db_step(istmt)
      db_finalize(istmt)
      let _ = self.db.exec("COMMIT")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CRASH_AFTER_INTENT_BEFORE_EFFECT",
          "simulated crash after intent persist before irreversible effect",
        ),
      )
    }
    _ => ()
  }

  // Write Boundary 3A & 3B: Effect entered (`pending_effect`), crash before receipt committed
  match fault {
    FailAfterEffectBeforeReceiptWithEvidence => {
      // Persist pending_effect + apply workspace effect + record committed_effects evidence,
      // then crash BEFORE finalizing mutation_intents='committed' and audit receipt!
      let istmt = match
        self.db.prepare(
          "INSERT OR REPLACE INTO mutation_intents(intent_key, tenant_id, workspace_id, request_id_hex, intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id, approval_id_hex) VALUES (?1,?2,?3,?4,?5,'pending_effect',?6,0,?7,'',?8)",
        ) {
        Ok(s) => s
        Err(e) =>
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "INTENT_WRITE_FAILED",
              e,
            ),
          )
      }
      let _ = db_bind_text(istmt, 1, intent_key)
      let _ = db_bind_text(istmt, 2, req.target.tenant)
      let _ = db_bind_text(istmt, 3, target_ws)
      let _ = db_bind_text(istmt, 4, req_id_hex)
      let _ = db_bind_text(istmt, 5, staged.intent_digest_hex)
      let _ = db_bind_int64(istmt, 6, next_gen)
      let _ = db_bind_text(istmt, 7, effect_digest_hex)
      let _ = db_bind_text(istmt, 8, appr_id_hex)
      let _ = db_step(istmt)
      db_finalize(istmt)

      // Apply workspace effect exactly ONCE
      let _ = self.apply_workspace_effect_tx(
        req.target.tenant,
        target_ws,
        next_gen,
        effect_digest_hex,
        req_id_hex,
        staged.requested_bytes,
        staged.requested_inodes,
        active_lease_hex,
        staged.turn_cost,
        staged.token_cost,
        true,
      )
      let _ = self.db.exec("COMMIT")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CRASH_AFTER_EFFECT_BEFORE_RECEIPT",
          "simulated crash after effect commit before receipt persistence",
        ),
      )
    }
    FailAfterEffectBeforeReceiptNoEvidence => {
      // Persist pending_effect WITHOUT durable confirmation evidence -> restart MUST report OUTCOME_UNCERTAIN!
      let istmt = match
        self.db.prepare(
          "INSERT OR REPLACE INTO mutation_intents(intent_key, tenant_id, workspace_id, request_id_hex, intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id, approval_id_hex) VALUES (?1,?2,?3,?4,?5,'pending_effect',?6,0,?7,'',?8)",
        ) {
        Ok(s) => s
        Err(e) =>
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "INTENT_WRITE_FAILED",
              e,
            ),
          )
      }
      let _ = db_bind_text(istmt, 1, intent_key)
      let _ = db_bind_text(istmt, 2, req.target.tenant)
      let _ = db_bind_text(istmt, 3, target_ws)
      let _ = db_bind_text(istmt, 4, req_id_hex)
      let _ = db_bind_text(istmt, 5, staged.intent_digest_hex)
      let _ = db_bind_int64(istmt, 6, next_gen)
      let _ = db_bind_text(istmt, 7, effect_digest_hex)
      let _ = db_bind_text(istmt, 8, appr_id_hex)
      let _ = db_step(istmt)
      db_finalize(istmt)
      let _ = self.db.exec("COMMIT")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CRASH_UNCONFIRMED_EFFECT",
          "simulated crash during unconfirmed external effect",
        ),
      )
    }
    _ => ()
  }

  // Normal durable commit: apply workspace effect + committed_effects + audit receipt + mutation_intents='committed'
  match
    self.apply_workspace_effect_tx(
      req.target.tenant,
      target_ws,
      next_gen,
      effect_digest_hex,
      req_id_hex,
      staged.requested_bytes,
      staged.requested_inodes,
      active_lease_hex,
      staged.turn_cost,
      staged.token_cost,
      true,
    ) {
    Ok(_) => ()
    Err(e) => return abort_deny(e)
  }
  let rcpt = match
    self.append_audit_tx(
      req.target.tenant,
      target_ws,
      ws.holder_epoch,
      req.operation.command_verb,
      staged.intent_digest_hex,
      0,
      staged.peer.uid,
      staged.cert_sha256_hex,
      effect_digest_hex,
      now_utc_s,
    ) {
    Ok(r) => r
    Err(e) => return abort_deny(e)
  }
  let fin_stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO mutation_intents(intent_key, tenant_id, workspace_id, request_id_hex, intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id, approval_id_hex) VALUES (?1,?2,?3,?4,?5,'committed',?6,?6,?7,?8,?9)",
    ) {
    Ok(s) => s
    Err(e) =>
      return abort_deny(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "INTENT_FINALIZE_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_text(fin_stmt, 1, intent_key)
  let _ = db_bind_text(fin_stmt, 2, req.target.tenant)
  let _ = db_bind_text(fin_stmt, 3, target_ws)
  let _ = db_bind_text(fin_stmt, 4, req_id_hex)
  let _ = db_bind_text(fin_stmt, 5, staged.intent_digest_hex)
  let _ = db_bind_int64(fin_stmt, 6, next_gen)
  let _ = db_bind_text(fin_stmt, 7, effect_digest_hex)
  let _ = db_bind_text(fin_stmt, 8, rcpt.receipt_id)
  let _ = db_bind_text(fin_stmt, 9, appr_id_hex)
  let frc = db_step(fin_stmt)
  db_finalize(fin_stmt)
  if frc != 101 {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "INTENT_FINALIZE_WRITE_FAILED",
        "failed to persist committed intent receipt",
      ),
    )
  }
  let next_ctrl = self.control_epoch + 1L
  let _ = db_set_meta(self.db, "control_epoch", next_ctrl, "")
  if now_utc_s > self.high_water_utc_s {
    let _ = db_set_meta(self.db, "high_water_utc_s", now_utc_s, "")
  }
  match self.db.exec("COMMIT") {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "TX_COMMIT_FAILED",
          e,
        ),
      )
  }
  self.control_epoch = next_ctrl
  let _ = self.sync_high_water(now_utc_s)
  // Write Boundary 4: Crash AFTER receipt committed (wire reply dropped) -> retry returns ReplayedFromReceipt!
  match fault {
    FailAfterReceiptCommit =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CRASH_AFTER_RECEIPT_COMMIT",
          "simulated disconnect after durable receipt commit",
        ),
      )
    _ => Ok(MutationOutcome::Executed(rcpt, effect_digest_hex, next_gen))
  }
}

///|
fn DreamscapeService::apply_workspace_effect_tx(
  self : DreamscapeService,
  tenant_id : String,
  workspace_id : String,
  next_gen : Int64,
  effect_digest_hex : String,
  req_id_hex : String,
  delta_bytes : Int64,
  delta_inodes : Int64,
  lease_id_hex : String,
  turn_cost : Int,
  token_cost : Int64,
  record_effect_evidence : Bool,
) -> Result[Unit, ServiceDenial] {
  let ws_up = match
    self.db.prepare(
      "UPDATE workspaces SET generation = ?1, target_revision_hex = ?2, used_bytes = used_bytes + ?3, used_inodes = used_inodes + ?4, effect_count = effect_count + 1 WHERE tenant_id = ?5 AND workspace_id = ?6",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "EFFECT_UPDATE_FAILED",
          e,
        ),
      )
  }
  let _ = db_bind_int64(ws_up, 1, next_gen)
  let _ = db_bind_text(ws_up, 2, effect_digest_hex)
  let _ = db_bind_int64(ws_up, 3, delta_bytes)
  let _ = db_bind_int64(ws_up, 4, delta_inodes)
  let _ = db_bind_text(ws_up, 5, tenant_id)
  let _ = db_bind_text(ws_up, 6, workspace_id)
  let rc = db_step(ws_up)
  db_finalize(ws_up)
  if rc != 101 {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "EFFECT_WRITE_FAILED",
        "failed to apply workspace effect",
      ),
    )
  }
  if lease_id_hex.length() > 0 && (turn_cost > 0 || token_cost > 0L) {
    match
      self.db.prepare(
        "UPDATE freshness_leases SET used_turns = used_turns + ?1, used_tokens = used_tokens + ?2 WHERE lease_id_hex = ?3",
      ) {
      Ok(ls) => {
        let _ = db_bind_int64(ls, 1, turn_cost.to_int64())
        let _ = db_bind_int64(ls, 2, token_cost)
        let _ = db_bind_text(ls, 3, lease_id_hex)
        let _ = db_step(ls)
        db_finalize(ls)
      }
      Err(_) => ()
    }
  }
  if record_effect_evidence {
    match
      self.db.prepare(
        "INSERT OR IGNORE INTO committed_effects(effect_digest_hex, tenant_id, workspace_id, generation, request_id_hex) VALUES (?1,?2,?3,?4,?5)",
      ) {
      Ok(es) => {
        let _ = db_bind_text(es, 1, effect_digest_hex)
        let _ = db_bind_text(es, 2, tenant_id)
        let _ = db_bind_text(es, 3, workspace_id)
        let _ = db_bind_int64(es, 4, next_gen)
        let _ = db_bind_text(es, 5, req_id_hex)
        let _ = db_step(es)
        db_finalize(es)
      }
      Err(_) => ()
    }
  }
  Ok(())
}

///|
/// End-to-end single-call request execution (stage + publish inside guard).
pub fn DreamscapeService::execute_request(
  self : DreamscapeService,
  input : RequestExecutionInput,
) -> Result[MutationOutcome, ServiceDenial] {
  let staged = match self.admit_and_stage_request(input) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  self.commit_staged_publication(
    staged,
    input.now_utc_s,
    input.now_mono_ms,
    input.fault,
  )
}

///|
/// Execute one negotiated wire request frame received over a `WireConnection`
/// (validating request_id parity, peer credentials, PoP, and returning a
/// version-matched `WireResultFrame` or redacted `WireErrorFrame`).
pub fn DreamscapeService::dispatch_wire_request_frame(
  self : DreamscapeService,
  conn : WireConnection,
  raw_frame : Bytes,
  launch_id : String,
  approval_envelope : SignedEnvelope?,
  now_utc_s : Int64,
  now_mono_ms : Int64,
) -> Result[Bytes, ServiceDenial] {
  let req_frame = match conn.decode_command_frame(raw_frame) {
    Ok(r) => r
    Err(d) => return conn.encode_error_frame(None, d)
  }
  let env = match decode_signed_envelope(req_frame.envelope_cbor) {
    Ok(e) => e
    Err(d) => return conn.encode_error_frame(Some(req_frame.request_id), d)
  }
  // Ensure wire frame request_id matches signed body request_id!
  let body_cbor = match
    cbor_decode_canonical_exact(env.body_bytes, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return conn.encode_error_frame(
        Some(req_frame.request_id),
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_BODY", e),
      )
  }
  let body = match decode_request_body(body_cbor) {
    Ok(b) => b
    Err(d) => return conn.encode_error_frame(Some(req_frame.request_id), d)
  }
  if !constant_time_eq_bytes(body.request_id, req_frame.request_id) {
    return conn.encode_error_frame(
      Some(req_frame.request_id),
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "WIRE_REQUEST_ID_MISMATCH",
        "wire frame request_id does not match signed request body",
      ),
    )
  }
  let outcome = self.execute_request({
    connection_id: conn.connection_id,
    peer: conn.peer,
    profile_id: conn.negotiated_profile,
    launch_id,
    envelope: env,
    args_cbor: req_frame.args_cbor,
    approval_envelope,
    now_utc_s,
    now_mono_ms,
    requested_bytes: 0L,
    requested_inodes: 0L,
    turn_cost: 1,
    token_cost: 100L,
    fault: WriteBoundaryFault::NoFault,
  })
  match outcome {
    Ok(Executed(rcpt, eff, _gen)) | Ok(ReplayedFromReceipt(rcpt, eff, _gen)) => {
      let payload = str_to_utf8(rcpt.receipt_id + ":" + eff)
      let dig_opt = match conn.selected_version {
        Some(v) =>
          if v == @contracts.DREAMSCAPE_WIRE_V2 {
            Some(eff)
          } else {
            None
          }
        None => None
      }
      conn.encode_result_frame({
        request_id: req_frame.request_id,
        outcome_code: 0,
        payload,
        receipt_digest_hex: dig_opt,
      })
    }
    Err(d) => conn.encode_error_frame(Some(req_frame.request_id), d)
  }
}
