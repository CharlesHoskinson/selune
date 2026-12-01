///|
/// Dreamscape v0.3.0 Isolated Daemon Service Engine (`libs/ramdisk/service/`).
///
/// Implements:
/// - `DMT-004`/`DMT-005` integration: Chain-verified enrollment via `@pki.verify_certificate_chain`,
///   per-rule concrete authorization via `@pki.cap_authorizes_concrete`, plain `INSERT` enforcement
/// - `DMT-007`: Peer-credential (`SO_PEERCRED`) + Ed25519 Proof-of-Possession binding
/// - `DMT-008`: Durable mutation retry & at-most-once publication intents + restart reconciliation
/// - `DMT-009`: Single-use owner approval consumption against live reviewed plan, revision & tenant scope
/// - `DMT-014`: Fail-closed revocation at publication boundary + durable restart denial
/// - `DMT-015`: Monotonic revocation view + per-issuer freshness + external protected high-water witness
/// - `DMT-016`/`DMT-017`: Signed recall lease issuance & lifecycle lease fencing (`PreCompact`..`Close`)
/// - `DMT-018`: Structured denials (`exit 1..5`) with strict precedence & zero target state mutation
/// - `DMT-020`: Scoped hash-chained audit receipts without secrets + cross-tenant isolation
/// - `DMT-024`: Certified cross-model holder transfer (`epoch 0 -> 1`) + signed provider reservations
/// - `DMT-031`: Wire-version admission (`v1`/`v2`) over Unix socket daemon loop + MCP adapter

///|
/// Enrolled public certificate & principal binding (ZERO private key material).
/// Read-only public struct (`pub struct`, NOT `pub(all)`): external packages can
/// inspect fields, while ONLY `DreamscapeService::enroll_verified_cert_chain` can
/// produce an enrolled certificate (`RB-01`).
#derive(Eq, Debug)
pub struct EnrolledCert {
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
/// Overflow-safe Int64 ceiling comparison (`used + delta > max`) rejecting negative
/// inputs and avoiding signed wrap-around (`Probe P3` regression fix).
fn exceeds_ceiling_i64(used : Int64, delta : Int64, max : Int64) -> Bool {
  used < 0L || delta < 0L || max < 0L || used > max || delta > max - used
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

// ============================================================================
// Checked SQLite Binding Helpers (Note 10: zero discarded bind errors)
// ============================================================================

///|
fn bind_t(stmt : Int64, idx : Int, val : String) -> Result[Unit, ServiceDenial] {
  match db_bind_text(stmt, idx, val) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DB_BIND_FAILED",
          e,
        ),
      )
  }
}

///|
fn bind_b(stmt : Int64, idx : Int, val : Bytes) -> Result[Unit, ServiceDenial] {
  match db_bind_blob(stmt, idx, val) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DB_BIND_FAILED",
          e,
        ),
      )
  }
}

///|
fn bind_i(stmt : Int64, idx : Int, val : Int64) -> Result[Unit, ServiceDenial] {
  match db_bind_int64(stmt, idx, val) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DB_BIND_FAILED",
          e,
        ),
      )
  }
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
    #|CREATE TABLE IF NOT EXISTS enrolled_cert_caps (
    #|  cert_sha256_hex TEXT PRIMARY KEY,
    #|  cap_cbor BLOB NOT NULL,
    #|  cert_der BLOB NOT NULL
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
  match bind_t(stmt, 1, key) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
fn db_has_existing_state(db : ControlDb) -> Bool {
  let queries = [
    "SELECT 1 FROM service_meta LIMIT 1",
    "SELECT 1 FROM enrolled_certs LIMIT 1",
    "SELECT 1 FROM workspaces LIMIT 1",
    "SELECT 1 FROM revoked_entries LIMIT 1",
    "SELECT 1 FROM audit_receipts LIMIT 1",
  ]
  for q in queries {
    match db.prepare(q) {
      Ok(st) => {
        let rc = db_step(st)
        db_finalize(st)
        if rc == 100 {
          return true
        }
      }
      Err(_) => return true // fail closed
    }
  }
  false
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
  match bind_t(stmt, 1, key) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
  match bind_i(stmt, 2, int_val) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
  match bind_t(stmt, 3, text_val) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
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
/// external protected high-water witness.
///
/// Fail-closed witness rule (`RB-10`):
/// - Brand-new empty DB + missing witness -> creates initial witness.
/// - Existing DB + missing witness -> sets `rollback_detected = true` and FAILS CLOSED
///   (NEVER silently recreates the witness from a possibly rolled-back DB!).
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
  let is_existing_db = db_has_existing_state(db)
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
    None =>
      if !is_existing_db {
        match db_set_meta(db, "control_epoch", 0L, "") {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
        match db_set_meta(db, "trust_epoch", 1L, "") {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
        match db_set_meta(db, "revocation_epoch", 0L, "") {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
        match db_set_meta(db, "high_water_utc_s", now_utc_s, "") {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
        match db_set_meta(db, "instance_id_hex", 0L, instance_id_hex) {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
        match db_set_meta(db, "policy_digest_hex", 0L, policy_digest_hex) {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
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
  // Compare against external protected high-water witness (`DMT-015`, `RB-10`)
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
    Ok(None) =>
      if is_existing_db {
        // RB-10: Existing database with missing witness MUST fail closed!
        rollback_detected = true
        ProtectedHighWater::new(instance_id, high_water_utc_s)
      } else {
        let fresh = ProtectedHighWater::new(instance_id, high_water_utc_s)
        fresh.control_epoch = control_epoch
        fresh.revocation_epoch = revocation_epoch
        fresh.trust_epoch = trust_epoch
        db_issuer_seqs.each(fn(k, v) { fresh.issuer_sequences.set(k, v) })
        match save_protected_high_water(high_water_path, fresh) {
          Ok(_) => ()
          Err(e) => {
            db.close()
            return Err(e)
          }
        }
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
    match db_set_meta(db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        db.close()
        return Err(e)
      }
    }
    match save_protected_high_water(high_water_path, hw) {
      Ok(_) => ()
      Err(e) => {
        db.close()
        return Err(e)
      }
    }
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
/// Read live monotonic control/revocation/trust/clock epochs from SQLite `service_meta`.
/// Fails closed if any required meta row is missing (cannot silently fall back to 0).
fn DreamscapeService::load_live_db_epochs(
  self : DreamscapeService,
) -> Result[(Int64, Int64, Int64, Int64), ServiceDenial] {
  let db_ctrl = match db_get_meta(self.db, "control_epoch") {
    Some((v, _)) => v
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_ROLLBACK_DETECTED",
          "missing control_epoch metadata in SQLite; failing closed",
        ),
      )
  }
  let db_rev = match db_get_meta(self.db, "revocation_epoch") {
    Some((v, _)) => v
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_ROLLBACK_DETECTED",
          "missing revocation_epoch metadata in SQLite; failing closed",
        ),
      )
  }
  let db_trust = match db_get_meta(self.db, "trust_epoch") {
    Some((v, _)) => v
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_ROLLBACK_DETECTED",
          "missing trust_epoch metadata in SQLite; failing closed",
        ),
      )
  }
  let db_hw_s = match db_get_meta(self.db, "high_water_utc_s") {
    Some((v, _)) => v
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_ROLLBACK_DETECTED",
          "missing high_water_utc_s metadata in SQLite; failing closed",
        ),
      )
  }
  Ok((db_ctrl, db_rev, db_trust, db_hw_s))
}

///|
/// Merge a validated forward on-disk witness into `self.high_water` (monotonic max).
fn DreamscapeService::merge_forward_witness(
  self : DreamscapeService,
  w : ProtectedHighWater,
) -> Unit {
  if w.control_epoch > self.high_water.control_epoch {
    self.high_water.control_epoch = w.control_epoch
  }
  if w.revocation_epoch > self.high_water.revocation_epoch {
    self.high_water.revocation_epoch = w.revocation_epoch
  }
  if w.trust_epoch > self.high_water.trust_epoch {
    self.high_water.trust_epoch = w.trust_epoch
  }
  if w.high_water_utc_s > self.high_water.high_water_utc_s {
    self.high_water.high_water_utc_s = w.high_water_utc_s
  }
  if w.high_water_utc_s > self.high_water_utc_s {
    self.high_water_utc_s = w.high_water_utc_s
  }
  w.issuer_sequences.each(fn(iss, w_seq) {
    let prev = match self.high_water.issuer_sequences.get(iss) {
      Some(v) => v
      None => 0L
    }
    if w_seq > prev {
      self.high_water.issuer_sequences.set(iss, w_seq)
    }
  })
}

///|
fn DreamscapeService::sync_high_water(
  self : DreamscapeService,
  now_utc_s : Int64,
) -> Result[Unit, ServiceDenial] {
  match load_protected_high_water(self.high_water_path) {
    Ok(Some(w)) => {
      if !constant_time_eq_bytes(w.instance_id, self.instance_id) {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGH_WATER_INSTANCE_MISMATCH",
            "protected high-water witness belongs to a different instance",
          ),
        )
      }
      if w.control_epoch < self.high_water.control_epoch ||
        w.revocation_epoch < self.high_water.revocation_epoch ||
        w.trust_epoch < self.high_water.trust_epoch ||
        w.high_water_utc_s < self.high_water.high_water_utc_s {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGH_WATER_ROLLBACK_DETECTED",
            "on-disk protected high-water witness regressed below cached high-water",
          ),
        )
      }
      if now_utc_s < w.high_water_utc_s {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "CLOCK_ROLLBACK_DETECTED",
            "trusted UTC clock regressed below high-water mark",
          ),
        )
      }
      self.merge_forward_witness(w)
    }
    Ok(None) => {
      self.rollback_detected = true
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_MISSING",
          "protected high-water witness missing; failing closed",
        ),
      )
    }
    Err(e) => {
      self.rollback_detected = true
      return Err(e)
    }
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
/// Global authority availability check (rollback & clock high-water ONLY;
/// per-issuer revocation freshness is enforced per certificate chain per `RB-11`).
///
/// Multi-process witness refresh (`RB-01` daemon concurrency):
/// - If another authorized CLI process (`enroll`, `renew`, `tenant bootstrap`, etc.)
///   opens the same state directory and legitimately advances SQLite metadata and the
///   shared on-disk witness forward in time (`disk_hw > self.high_water_utc_s` and
///   `now_utc_s >= disk_hw`), validates witness integrity & instance binding, checks
///   live SQLite metadata against the witness, and advances cached epochs/high-water
///   monotonically WITHOUT latching `rollback_detected`.
/// - Latches `rollback_detected = true` and fails closed ONLY on a real regression:
///   missing/corrupt/wrong-instance witness, backward witness regression
///   (`disk_hw < cached`), backward SQLite regression (`db < cached` or `db < disk`),
///   or backward UTC clock (`now_utc_s < disk_hw`).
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
  if now_utc_s < self.high_water.high_water_utc_s ||
    now_utc_s < self.high_water_utc_s {
    self.rollback_detected = true
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CLOCK_ROLLBACK_DETECTED",
        "trusted UTC clock regressed below protected high-water mark",
      ),
    )
  }
  match load_protected_high_water(self.high_water_path) {
    Ok(Some(w)) => {
      if !constant_time_eq_bytes(w.instance_id, self.instance_id) {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGH_WATER_INSTANCE_MISMATCH",
            "protected high-water witness belongs to a different instance",
          ),
        )
      }
      // Reject real backward witness regression below this daemon's previously observed high-water!
      if w.control_epoch < self.high_water.control_epoch ||
        w.revocation_epoch < self.high_water.revocation_epoch ||
        w.trust_epoch < self.high_water.trust_epoch ||
        w.high_water_utc_s < self.high_water.high_water_utc_s ||
        w.high_water_utc_s < self.high_water_utc_s {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGH_WATER_ROLLBACK_DETECTED",
            "on-disk protected high-water witness regressed below cached high-water",
          ),
        )
      }
      let mut witness_issuer_regressed = false
      self.high_water.issuer_sequences.each(fn(iss, cached_seq) {
        let disk_seq = match w.issuer_sequences.get(iss) {
          Some(v) => v
          None => 0L
        }
        if disk_seq < cached_seq {
          witness_issuer_regressed = true
        }
      })
      if witness_issuer_regressed {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "ISSUER_REVOCATION_ROLLBACK",
            "on-disk witness issuer revocation sequence regressed below cached high-water",
          ),
        )
      }
      // Reject real UTC clock regression below the valid on-disk witness!
      if now_utc_s < w.high_water_utc_s {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "CLOCK_ROLLBACK_DETECTED",
            "trusted UTC clock regressed below protected high-water mark",
          ),
        )
      }
      // Compare LIVE SQLite metadata (seeing peer CLI commits in WAL) against both cached & on-disk witness!
      let (db_ctrl, db_rev, db_trust, db_hw_s) = match
        self.load_live_db_epochs() {
        Ok(v) => v
        Err(e) => {
          self.rollback_detected = true
          return Err(e)
        }
      }
      if db_ctrl < self.control_epoch ||
        db_rev < self.revocation_epoch ||
        db_trust < self.trust_epoch ||
        db_hw_s < self.high_water_utc_s {
        self.rollback_detected = true
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGH_WATER_ROLLBACK_DETECTED",
            "SQLite control metadata regressed below cached high-water",
          ),
        )
      }
      let cursors = self.load_issuer_cursors()
      let seqs : Map[String, Int64] = Map([])
      cursors.each(fn(k, c) { seqs.set(k, c.last_sequence) })
      match
        check_high_water_rollback(
          db_ctrl,
          db_rev,
          db_trust,
          db_hw_s,
          seqs,
          w,
          now_utc_s,
        ) {
        Ok(_) => {
          // Valid forward advancement by peer process: advance cached high-water & epochs monotonically!
          if db_ctrl > self.control_epoch {
            self.control_epoch = db_ctrl
          }
          if db_rev > self.revocation_epoch {
            self.revocation_epoch = db_rev
          }
          if db_trust > self.trust_epoch {
            self.trust_epoch = db_trust
          }
          if db_hw_s > self.high_water_utc_s {
            self.high_water_utc_s = db_hw_s
          }
          self.merge_forward_witness(w)
          Ok(())
        }
        Err(e) => {
          self.rollback_detected = true
          Err(e)
        }
      }
    }
    Ok(None) => {
      self.rollback_detected = true
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGH_WATER_MISSING",
          "protected high-water witness missing; failing closed",
        ),
      )
    }
    Err(e) => {
      self.rollback_detected = true
      Err(e)
    }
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
// Fail-Closed Revocation Checking & Chain Walking (`RB-10`, `RB-11`)
// ============================================================================

///|
/// Fail-closed revocation lookup (`RB-10`):
/// - Returns `Ok(true)` on `SQLITE_ROW` (`100`)
/// - Returns `Ok(false)` ONLY on `SQLITE_DONE` (`101`)
/// - Returns `Err(RuntimeUnavailable)` on `SQLITE_BUSY`, `SQLITE_IOERR`, or any other error!
fn DreamscapeService::is_revoked_entry_checked(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
) -> Result[Bool, ServiceDenial] {
  let key = revocation_entry_key(kind, target_hex)
  let stmt = match
    self.db.prepare("SELECT 1 FROM revoked_entries WHERE entry_key = ?1") {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_DB_ERROR",
          e,
        ),
      )
  }
  match bind_t(stmt, 1, key) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc == 100 {
    Ok(true)
  } else if rc == 101 {
    Ok(false)
  } else {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "REVOCATION_DB_ERROR",
        "SQLite error checking revocation entry; failing closed",
      ),
    )
  }
}

///|
/// Public boolean convenience wrapper that ALWAYS fails closed (`true`) on DB error.
pub fn DreamscapeService::is_revoked_entry(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
) -> Bool {
  match self.is_revoked_entry_checked(kind, target_hex) {
    Ok(v) => v
    Err(_) => true
  }
}

///|
/// Walk `cert`'s complete issuer chain in `enrolled_certs`, enforcing:
/// 1. Fail-closed DB checks (`SQLITE_DONE` required for not-revoked, `RB-10`).
/// 2. Fail-closed missing issuer (`ISSUER_CA_MISSING` whenever non-empty issuer is not enrolled, `RB-10`).
/// 3. Per-issuer-chain revocation view freshness (`REVOCATION_VIEW_STALE`, `RB-11`).
/// Returns the ordered enrolled chain `[cert, issuer_1, ..., root]` on success.
fn DreamscapeService::verify_chain_revocation_and_freshness(
  self : DreamscapeService,
  cert : EnrolledCert,
  now_utc_s : Int64,
  revoked_error_code : String,
) -> Result[Array[EnrolledCert], ServiceDenial] {
  let chain : Array[EnrolledCert] = [cert]
  let issuer_ids : Array[String] = []
  if cert.scope.role != @contracts.CertRole::SessionLeaf {
    issuer_ids.push(cert.cert_sha256_hex)
  }
  // 1. Leaf certificate by issuer_ski:serial (kind 0)
  let cert_id_hex = bytes_to_hex(str_to_utf8(cert.issuer_ski_serial))
  match self.is_revoked_entry_checked(REVOKE_KIND_CERT, cert_id_hex) {
    Ok(true) =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          revoked_error_code,
          "certificate is revoked",
        ),
      )
    Ok(false) => ()
    Err(e) => return Err(e)
  }
  // 2. Session revocation (kind 1)
  if cert.session_id_hex.length() > 0 {
    match self.is_revoked_entry_checked(REVOKE_KIND_SESSION, cert.session_id_hex) {
      Ok(true) =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            revoked_error_code,
            "session is revoked",
          ),
        )
      Ok(false) => ()
      Err(e) => return Err(e)
    }
  }
  // 3. Certificate itself if CA version revoked (kind 3)
  match
    self.is_revoked_entry_checked(
      REVOKE_KIND_TENANT_CA_VERSION,
      cert.cert_sha256_hex,
    ) {
    Ok(true) =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          revoked_error_code,
          "CA certificate version is revoked",
        ),
      )
    Ok(false) => ()
    Err(e) => return Err(e)
  }
  // 4. Walk issuer CA chain strictly (bounded depth 4; missing non-empty issuer FAILS CLOSED!)
  let mut cur_issuer = cert.issuer_ca_sha256_hex
  let mut depth = 0
  while cur_issuer.length() > 0 {
    if depth >= 4 {
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CHAIN_DEPTH_EXCEEDED",
          "certificate chain depth exceeded maximum 4",
        ),
      )
    }
    issuer_ids.push(cur_issuer)
    match
      self.is_revoked_entry_checked(REVOKE_KIND_TENANT_CA_VERSION, cur_issuer) {
      Ok(true) =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            revoked_error_code,
            "issuing CA version is revoked",
          ),
        )
      Ok(false) => ()
      Err(e) => return Err(e)
    }
    let ca_cert = match self.lookup_cert(cur_issuer) {
      Some(c) => c
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "ISSUER_CA_MISSING",
            "non-root certificate issuer CA is not enrolled; failing closed",
          ),
        )
    }
    let ca_ski_hex = bytes_to_hex(str_to_utf8(ca_cert.issuer_ski_serial))
    match self.is_revoked_entry_checked(REVOKE_KIND_CERT, ca_ski_hex) {
      Ok(true) =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            revoked_error_code,
            "issuing CA certificate is revoked",
          ),
        )
      Ok(false) => ()
      Err(e) => return Err(e)
    }
    chain.push(ca_cert)
    if ca_cert.issuer_ca_sha256_hex == "" ||
      ca_cert.issuer_ca_sha256_hex == cur_issuer {
      break
    }
    cur_issuer = ca_cert.issuer_ca_sha256_hex
    depth = depth + 1
  }
  // 5. Enforce revocation view freshness STRICTLY on THIS cert's issuer chain (`RB-11`)
  let cursors = self.load_issuer_cursors()
  match
    check_issuer_chain_freshness(
      issuer_ids,
      cursors,
      now_utc_s,
      self.max_revocation_sync_age_s,
    ) {
    Ok(_) => Ok(chain)
    Err(e) => Err(e)
  }
}

///|
/// Check whether a certificate, its session, or any issuer CA in its chain is revoked
/// or missing an issuer (`RB-10`: ALWAYS fails closed).
pub fn DreamscapeService::is_cert_or_chain_revoked(
  self : DreamscapeService,
  cert : EnrolledCert,
) -> Bool {
  let cert_id_hex = bytes_to_hex(str_to_utf8(cert.issuer_ski_serial))
  if self.is_revoked_entry(REVOKE_KIND_CERT, cert_id_hex) {
    return true
  }
  if cert.session_id_hex.length() > 0 &&
    self.is_revoked_entry(REVOKE_KIND_SESSION, cert.session_id_hex) {
    return true
  }
  if self.is_revoked_entry(REVOKE_KIND_TENANT_CA_VERSION, cert.cert_sha256_hex) {
    return true
  }
  let mut cur_issuer = cert.issuer_ca_sha256_hex
  let mut depth = 0
  while cur_issuer.length() > 0 {
    if depth >= 4 {
      return true
    }
    if self.is_revoked_entry(REVOKE_KIND_TENANT_CA_VERSION, cur_issuer) {
      return true
    }
    match self.lookup_cert(cur_issuer) {
      Some(ca_cert) => {
        let ca_ski_hex = bytes_to_hex(str_to_utf8(ca_cert.issuer_ski_serial))
        if self.is_revoked_entry(REVOKE_KIND_CERT, ca_ski_hex) {
          return true
        }
        if ca_cert.issuer_ca_sha256_hex == "" ||
          ca_cert.issuer_ca_sha256_hex == cur_issuer {
          break
        }
        cur_issuer = ca_cert.issuer_ca_sha256_hex
      }
      None => return true // RB-10: missing non-empty issuer fails closed!
    }
    depth = depth + 1
  }
  false
}

// ============================================================================
// Certificate Enrollment (`enroll_verified_cert_chain` + hardened `enroll_cert`)
// & Per-Rule PKI Authorization (`RB-01`, `RB-04`)
// ============================================================================

///|
/// Fail-closed lookup of canonical PKI `CapPayload` CBOR for an enrolled certificate.
/// Returns `Ok(None)` ONLY on `SQLITE_DONE` (`101`); any prepare/bind/step error fails closed!
fn DreamscapeService::lookup_cert_cap_cbor(
  self : DreamscapeService,
  cert_sha256_hex : String,
) -> Result[Bytes?, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "SELECT cap_cbor FROM enrolled_cert_caps WHERE cert_sha256_hex = ?1",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CERT_CAPS_LOOKUP_FAILED",
          e,
        ),
      )
  }
  match bind_t(stmt, 1, cert_sha256_hex) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
  let rc = db_step(stmt)
  let res : Result[Bytes?, ServiceDenial] = if rc == 100 {
    let raw = db_col_bytes(stmt, 0)
    if raw.length() > 0 {
      Ok(Some(raw))
    } else {
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CORRUPT_CERT_CAPS",
          "empty stored certificate capability payload",
        ),
      )
    }
  } else if rc == 101 {
    Ok(None)
  } else {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CERT_CAPS_LOOKUP_FAILED",
        "sqlite step failed with rc=" + rc.to_string(),
      ),
    )
  }
  db_finalize(stmt)
  res
}

///|
fn pki_cap_has_any_rule_with_bit(cap : @pki.CapPayload, pki_bit : UInt64) -> Bool {
  for r in cap.rules {
    if (r.mask & pki_bit) == pki_bit {
      return true
    }
  }
  false
}

///|
fn verified_chain_has_any_rule_with_bit(
  verified : @pki.VerifiedChain,
  pki_bit : UInt64,
) -> Bool {
  if verified.chain.length() == 0 {
    return false
  }
  for c in verified.chain {
    if !pki_cap_has_any_rule_with_bit(c.capabilities, pki_bit) {
      return false
    }
  }
  true
}

///|
/// Per-rule concrete target authorization across the enrolled certificate chain (`RB-04`).
/// When a certificate was enrolled via `enroll_verified_cert_chain`, decodes the stored
/// canonical PKI `CapPayload` for EVERY certificate in the chain and calls
/// `@pki.cap_authorizes_concrete` on the exact `(tenant, workspace, kind, resource_id)` target.
/// A multi-rule leaf with `recall` on ws-A and `checkpoint` on ws-B CANNOT get `checkpoint` on ws-A!
fn DreamscapeService::authorize_chain_for_target_op(
  self : DreamscapeService,
  chain : Array[EnrolledCert],
  target : ConcreteTarget,
  op : OperationSpec,
  scope_err_code : String,
) -> Result[Unit, ServiceDenial] {
  if chain.length() == 0 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_UNKNOWN",
        "empty certificate chain",
      ),
    )
  }
  let leaf = chain[0]
  let cap_bit_mask = match validate_operation_spec(op) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let leaf_cbor_opt = match self.lookup_cert_cap_cbor(leaf.cert_sha256_hex) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match leaf_cbor_opt {
    Some(leaf_cbor) => {
      let pki_kind = match target_kind_to_pki(target.kind) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      let pki_bit = contract_bit_to_pki_bit(op.capability_bit)
      if pki_bit == 0UL {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "UNKNOWN_CAPABILITY_BIT",
            "unmapped capability bit rejected",
          ),
        )
      }
      // First check leaf's tenant/namespace confinement to give clean SCOPE_DENIED vs CAPABILITY_DENIED
      let leaf_cap = match @pki.decode_cap_payload_cbor(leaf_cbor) {
        Ok(c) => c
        Err(_) =>
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "CORRUPT_CERT_CAPS",
              "stored certificate capabilities corrupt; failing closed",
            ),
          )
      }
      match leaf_cap.tenant {
        Some(ct) =>
          if ct != target.tenant {
            return Err(
              make_denial(
                @contracts.DenialCode::AuthorizationDenied,
                scope_err_code,
                "target tenant lies outside certificate tenant scope",
              ),
            )
          }
        None => ()
      }
      if leaf.scope.tenant_id.length() > 0 &&
        !target_within_cert_scope(target, leaf.scope) {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            scope_err_code,
            "concrete target lies outside certificate namespace",
          ),
        )
      }
      // Now verify EVERY certificate in the enrolled chain authorizes this EXACT concrete target + bit!
      for c in chain {
        let cap_opt = match self.lookup_cert_cap_cbor(c.cert_sha256_hex) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match cap_opt {
          Some(raw_cbor) => {
            let cap = match @pki.decode_cap_payload_cbor(raw_cbor) {
              Ok(p) => p
              Err(_) =>
                return Err(
                  make_denial(
                    @contracts.DenialCode::RuntimeUnavailable,
                    "CORRUPT_CERT_CAPS",
                    "stored CA capabilities corrupt; failing closed",
                  ),
                )
            }
            if !@pki.cap_authorizes_concrete(
              cap,
              target.tenant,
              target.workspace,
              pki_kind,
              target.resource_id,
              pki_bit,
            ) {
              return Err(
                make_denial(
                  @contracts.DenialCode::AuthorizationDenied,
                  "CAPABILITY_DENIED",
                  "certificate chain lacks per-rule capability for concrete target",
                ),
              )
            }
          }
          None =>
            // Fallback for mixed parent enrolled via legacy enroll_cert
            if (c.scope.capability_mask & cap_bit_mask) == 0UL {
              return Err(
                make_denial(
                  @contracts.DenialCode::AuthorizationDenied,
                  "CAPABILITY_DENIED",
                  "parent certificate lacks required capability bit",
                ),
              )
            }
        }
      }
      Ok(())
    }
    None => {
      // Legacy `enroll_cert` path without PKI DER capabilities extension
      if (leaf.scope.capability_mask & cap_bit_mask) == 0UL {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "CAPABILITY_DENIED",
            "certificate lacks required capability bit",
          ),
        )
      }
      if leaf.scope.tenant_id.length() > 0 &&
        !target_within_cert_scope(target, leaf.scope) {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            scope_err_code,
            "concrete target lies outside certificate namespace",
          ),
        )
      }
      Ok(())
    }
  }
}

///|
/// Enforce that a single-certificate chain MUST carry the pinned Master root role (`RB-01`).
fn validate_single_cert_root_role(
  chain_len : Int,
  role : @pki.PkiRole,
) -> Result[Unit, ServiceDenial] {
  if chain_len == 1 && role != @pki.PkiRole::Master {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "NON_ROOT_MISSING_ISSUER",
        "single-cert chain must be pinned Master root",
      ),
    )
  }
  Ok(())
}

///|
/// Cryptographically verify an X.509 v3 Ed25519 certificate chain via `@pki.verify_certificate_chain`
/// and enroll the leaf strictly from the verified chain (`RB-01`, `RB-04`).
///
/// Security invariants:
/// - SOLE public certificate enrollment API on `DreamscapeService`.
/// - Pins the service's trusted Master root anchor, verifier `policy_digest_hex`, and
///   monotonic `trust_epoch` in SQLite `service_meta` on first root enrollment; rejects any
///   unrelated second Master (`TRUST_ANCHOR_MISMATCH`), mismatched policy (`TRUST_POLICY_MISMATCH`),
///   or regressed trust epoch (`TRUST_EPOCH_ROLLBACK`).
/// - Derives EVERY scope, capability, quota, role, `is_approval_leaf`, and `is_revoker` field
///   STRICTLY from the verified X.509 chain (ZERO caller-supplied widening!).
/// - Refuses any non-root certificate whose issuer CA is not already enrolled (or is revoked!).
/// - Persists with plain `INSERT` (never `INSERT OR REPLACE` — cannot overwrite an enrolled cert!).
/// - Stores canonical `CapPayload` CBOR & DER in `enrolled_cert_caps` for per-rule authorization.
pub fn DreamscapeService::enroll_verified_cert_chain(
  self : DreamscapeService,
  chain_ders : Array[Bytes],
  verifier_ctx : @pki.VerifierTrustContext,
  peer : PeerCredentials,
  launch_id : String,
  now_utc_s : Int64,
  is_coordinator? : Bool = false,
) -> Result[EnrolledCert, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !constant_time_eq_bytes(verifier_ctx.instance_id, self.instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "verifier context instance_id does not match service instance",
      ),
    )
  }
  if verifier_ctx.policy_digest_hex.length() != 64 ||
    verifier_ctx.trust_epoch < 1L {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_TRUST_CONTEXT",
        "verifier context requires valid 64-hex policy_digest_hex and positive trust_epoch",
      ),
    )
  }
  let verified = match verifier_ctx.verify_chain(chain_ders, now_utc_s) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(
          e.denial_code(),
          "CERT_CHAIN_INVALID",
          pki_err_msg(e),
        ),
      )
  }
  let leaf = verified.leaf
  if !constant_time_eq_bytes(leaf.capabilities.instance_id, self.instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "certificate instance_id does not match service instance",
      ),
    )
  }
  if verified.chain.length() == 0 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_CHAIN_INVALID",
        "verified certificate chain is empty",
      ),
    )
  }
  let root_hex = verified.chain[verified.chain.length() - 1].der_sha256_hex
  let pinned_anchor_opt = db_get_meta(self.db, "pinned_anchor_sha256_hex")
  let mut should_pin_anchor = false
  let mut should_advance_trust_epoch = false
  match pinned_anchor_opt {
    Some((pinned_epoch, pinned_anchor_hex)) => {
      if !constant_time_eq_str(root_hex, pinned_anchor_hex) {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "TRUST_ANCHOR_MISMATCH",
            "certificate chain root does not match service pinned trust anchor",
          ),
        )
      }
      match db_get_meta(self.db, "pinned_verifier_policy_hex") {
        Some((_, pinned_pol_hex)) =>
          if !constant_time_eq_str(
            verifier_ctx.policy_digest_hex,
            pinned_pol_hex,
          ) {
            return Err(
              make_denial(
                @contracts.DenialCode::AuthorizationDenied,
                "TRUST_POLICY_MISMATCH",
                "verifier context policy_digest_hex does not match pinned trust policy",
              ),
            )
          }
        None =>
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "TRUST_POLICY_MISSING",
              "pinned verifier trust policy missing; failing closed",
            ),
          )
      }
      if verifier_ctx.trust_epoch < pinned_epoch {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "TRUST_EPOCH_ROLLBACK",
            "verifier context trust_epoch regressed below pinned trust_epoch",
          ),
        )
      }
      if verifier_ctx.trust_epoch > pinned_epoch {
        should_advance_trust_epoch = true
      }
    }
    None =>
      if verified.chain.length() == 1 {
        should_pin_anchor = true
      }
  }
  // Enforce issuer enrollment & non-revocation for every non-root certificate!
  let issuer_ca_sha256_hex = if verified.chain.length() == 1 {
    match
      validate_single_cert_root_role(
        verified.chain.length(),
        leaf.capabilities.role,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    ""
  } else {
    let parent_hex = verified.chain[1].der_sha256_hex
    let parent_cert = match self.lookup_cert(parent_hex) {
      Some(c) => c
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "ISSUER_CA_NOT_ENROLLED",
            "non-root certificate issuer CA must be enrolled before child enrollment",
          ),
        )
    }
    match pinned_anchor_opt {
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "UNPINNED_ANCHOR",
            "service trust anchor must be pinned by verified Master enrollment first",
          ),
        )
      Some(_) => ()
    }
    match
      self.verify_chain_revocation_and_freshness(
        parent_cert,
        now_utc_s,
        "ISSUER_CA_REVOKED",
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    parent_hex
  }
  // Derive EVERY field strictly from the verified X.509 chain!
  let scope = verified.to_contract_scope(is_coordinator~)
  let session_id_hex = match leaf.capabilities.session_id {
    Some(sid) => bytes_to_hex(sid)
    None => ""
  }
  let is_approval_leaf = leaf.capabilities.role == @pki.PkiRole::Approval &&
    leaf.eku_oid == Some(@pki.OID_EKU_APPROVAL)
  let is_revoker = verified_chain_has_any_rule_with_bit(
    verified,
    @pki.PKI_CAP_CERT_REVOKE,
  )
  let issuer_ski_serial = bytes_to_hex(leaf.aki) +
    ":" +
    bytes_to_hex(leaf.serial_magnitude)
  let cap_cbor = match @pki.encode_cap_payload_cbor(leaf.capabilities) {
    Ok(b) => b
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "CAP_ENCODE_FAILED",
          pki_err_msg(e),
        ),
      )
  }
  let cert : EnrolledCert = {
    cert_sha256_hex: leaf.der_sha256_hex,
    spki_sha256_hex: sha256_bytes_hex(leaf.spki_der),
    public_key: leaf.public_key,
    issuer_ca_sha256_hex,
    issuer_ski_serial,
    scope,
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id,
    session_id_hex,
    is_approval_leaf,
    is_revoker,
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
  match self.insert_enrolled_cert_tx(cert) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  let cstmt = match
    self.db.prepare(
      "INSERT INTO enrolled_cert_caps(cert_sha256_hex, cap_cbor, cert_der) VALUES (?1, ?2, ?3)",
    ) {
    Ok(s) => s
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "CERT_CAP_PREPARE_FAILED",
          e,
        ),
      )
    }
  }
  match bind_t(cstmt, 1, cert.cert_sha256_hex) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(cstmt)
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  match bind_b(cstmt, 2, cap_cbor) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(cstmt)
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  match bind_b(cstmt, 3, leaf.raw_der) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(cstmt)
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  let crc = db_step(cstmt)
  db_finalize(cstmt)
  if crc != 101 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_ALREADY_ENROLLED",
        "certificate already enrolled",
      ),
    )
  }
  if should_pin_anchor {
    match
      db_set_meta(
        self.db,
        "pinned_anchor_sha256_hex",
        verifier_ctx.trust_epoch,
        root_hex,
      ) {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
    match
      db_set_meta(
        self.db,
        "pinned_verifier_policy_hex",
        0L,
        verifier_ctx.policy_digest_hex,
      ) {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  } else if should_advance_trust_epoch {
    match
      db_set_meta(
        self.db,
        "pinned_anchor_sha256_hex",
        verifier_ctx.trust_epoch,
        root_hex,
      ) {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  let next_trust_epoch = if verifier_ctx.trust_epoch > self.trust_epoch {
    verifier_ctx.trust_epoch
  } else {
    self.trust_epoch
  }
  if next_trust_epoch > self.trust_epoch {
    match db_set_meta(self.db, "trust_epoch", next_trust_epoch, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
    if now_utc_s > self.high_water_utc_s {
      match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
        Ok(_) => ()
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
    }
  }
  if cert.scope.role == @contracts.CertRole::SessionLeaf &&
    !cert.is_approval_leaf &&
    cert.session_id_hex.length() > 0 {
    let ws = extract_workspace_from_namespace(cert.scope.namespace_prefix)
    match
      self.ensure_session_row(
        cert.session_id_hex,
        cert.scope.tenant_id,
        ws,
        cert.launch_id,
      ) {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  match self.db.exec("COMMIT") {
    Ok(_) => {
      if next_trust_epoch > self.trust_epoch {
        self.trust_epoch = next_trust_epoch
        match self.sync_high_water(now_utc_s) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(cert)
    }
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
fn DreamscapeService::insert_enrolled_cert_tx(
  self : DreamscapeService,
  cert : EnrolledCert,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT INTO enrolled_certs(cert_sha256_hex, spki_sha256_hex, public_key, issuer_ca_sha256_hex, issuer_ski_serial, role_int, tenant_id, namespace_prefix, path_len, cap_mask, max_bytes, max_inodes, max_pinned_gen, max_lease_turns, max_lease_tokens, max_lease_ttl_ms, not_before_ms, not_after_ms, bound_uid, bound_gid, launch_id, session_id_hex, is_approval_leaf, is_revoker) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19,?20,?21,?22,?23,?24)",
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, cert.cert_sha256_hex),
    bind_t(stmt, 2, cert.spki_sha256_hex),
    bind_b(stmt, 3, cert.public_key),
    bind_t(stmt, 4, cert.issuer_ca_sha256_hex),
    bind_t(stmt, 5, cert.issuer_ski_serial),
    bind_i(stmt, 6, role_to_int(cert.scope.role).to_int64()),
    bind_t(stmt, 7, cert.scope.tenant_id),
    bind_t(stmt, 8, cert.scope.namespace_prefix),
    bind_i(stmt, 9, cert.scope.path_len.to_int64()),
    bind_i(stmt, 10, cert.scope.capability_mask.reinterpret_as_int64()),
    bind_i(stmt, 11, cert.scope.limits.max_bytes),
    bind_i(stmt, 12, cert.scope.limits.max_inodes),
    bind_i(stmt, 13, cert.scope.limits.max_pinned_generations.to_int64()),
    bind_i(stmt, 14, cert.scope.limits.max_lease_turns.to_int64()),
    bind_i(stmt, 15, cert.scope.limits.max_lease_tokens),
    bind_i(stmt, 16, cert.scope.limits.max_lease_ttl_ms),
    bind_i(stmt, 17, cert.scope.not_before_ms),
    bind_i(stmt, 18, cert.scope.not_after_ms),
    bind_i(stmt, 19, cert.bound_uid),
    bind_i(stmt, 20, cert.bound_gid),
    bind_t(stmt, 21, cert.launch_id),
    bind_t(stmt, 22, cert.session_id_hex),
    bind_i(stmt, 23, if cert.is_approval_leaf { 1L } else { 0L }),
    bind_i(stmt, 24, if cert.is_revoker { 1L } else { 0L }),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_ALREADY_ENROLLED",
        "certificate already enrolled or constraint failed",
      ),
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
  match bind_t(stmt, 1, cert_sha256_hex) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
/// Register a new workspace using plain `INSERT` (`RB-01`, Note 10: never overwrites
/// an existing workspace or lowers its `holder_epoch`!).
pub fn DreamscapeService::register_workspace(
  self : DreamscapeService,
  ws : WorkspaceControlState,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT INTO workspaces(tenant_id, workspace_id, active_holder_id, holder_epoch, k15_head_sha256_hex, active_writer_cert_hex, active_writer_spki_hex, signing_delegation_active, generation, target_revision_hex, live_plan_hex, used_bytes, used_inodes, effect_count) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14)",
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, ws.tenant_id),
    bind_t(stmt, 2, ws.workspace_id),
    bind_t(stmt, 3, ws.active_holder_id),
    bind_i(stmt, 4, ws.holder_epoch),
    bind_t(stmt, 5, ws.k15_head_sha256_hex),
    bind_t(stmt, 6, ws.active_writer_cert_hex),
    bind_t(stmt, 7, ws.active_writer_spki_hex),
    bind_i(stmt, 8, if ws.signing_delegation_active { 1L } else { 0L }),
    bind_i(stmt, 9, ws.generation),
    bind_t(stmt, 10, ws.target_revision_hex),
    bind_t(stmt, 11, ws.live_plan_hex),
    bind_i(stmt, 12, ws.used_bytes),
    bind_i(stmt, 13, ws.used_inodes),
    bind_i(stmt, 14, ws.effect_count),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "WORKSPACE_ALREADY_REGISTERED",
        "workspace already registered; cannot overwrite or roll back epoch",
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
  match bind_t(stmt, 1, tenant_id) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
  match bind_t(stmt, 2, workspace_id) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, live_plan_hex),
    bind_t(stmt, 2, target_revision_hex),
    bind_t(stmt, 3, tenant_id),
    bind_t(stmt, 4, workspace_id),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, key),
    bind_i(stmt, 2, kind.to_int64()),
    bind_t(stmt, 3, target_hex),
    bind_i(stmt, 4, reason.to_int64()),
    bind_i(stmt, 5, epoch),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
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
) -> Result[Unit, ServiceDenial] {
  if kind == REVOKE_KIND_SESSION {
    let st = match
      self.db.prepare(
        "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "LEASE_INVALIDATE_FAILED",
            e,
          ),
        )
    }
    match bind_t(st, 1, target_hex) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st)
        return Err(e)
      }
    }
    let rc = db_step(st)
    db_finalize(st)
    if rc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "LEASE_INVALIDATE_FAILED",
          "failed to invalidate session leases",
        ),
      )
    }
  } else if kind == REVOKE_KIND_CERT {
    match hex_to_bytes(target_hex) {
      Ok(raw) =>
        match utf8_to_str(raw) {
          Ok(ski_serial) => {
            let st = match
              self.db.prepare(
                "UPDATE freshness_leases SET active = 0 WHERE cert_sha256_hex IN (SELECT cert_sha256_hex FROM enrolled_certs WHERE issuer_ski_serial = ?1)",
              ) {
              Ok(s) => s
              Err(e) =>
                return Err(
                  make_denial(
                    @contracts.DenialCode::RuntimeUnavailable,
                    "LEASE_INVALIDATE_FAILED",
                    e,
                  ),
                )
            }
            match bind_t(st, 1, ski_serial) {
              Ok(_) => ()
              Err(e) => {
                db_finalize(st)
                return Err(e)
              }
            }
            let rc = db_step(st)
            db_finalize(st)
            if rc != 101 {
              return Err(
                make_denial(
                  @contracts.DenialCode::RuntimeUnavailable,
                  "LEASE_INVALIDATE_FAILED",
                  "failed to invalidate cert leases",
                ),
              )
            }
          }
          Err(_) => ()
        }
      Err(_) => ()
    }
  } else if kind == REVOKE_KIND_TENANT_CA_VERSION {
    let st = match
      self.db.prepare(
        "UPDATE freshness_leases SET active = 0 WHERE cert_sha256_hex IN (SELECT cert_sha256_hex FROM enrolled_certs WHERE issuer_ca_sha256_hex = ?1)",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "LEASE_INVALIDATE_FAILED",
            e,
          ),
        )
    }
    match bind_t(st, 1, target_hex) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st)
        return Err(e)
      }
    }
    let rc = db_step(st)
    db_finalize(st)
    if rc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "LEASE_INVALIDATE_FAILED",
          "failed to invalidate CA leases",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Resolve which tenant owns a revocation target so non-Master revokers are
/// strictly confined to their own tenant (`RB-11`).
fn DreamscapeService::resolve_revocation_target_tenant(
  self : DreamscapeService,
  kind : Int,
  target_hex : String,
) -> Result[String?, ServiceDenial] {
  if kind == REVOKE_KIND_SESSION {
    let st1 = match
      self.db.prepare(
        "SELECT tenant_id FROM sessions WHERE session_id_hex = ?1",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "REVOCATION_SCOPE_QUERY_FAILED",
            e,
          ),
        )
    }
    match bind_t(st1, 1, target_hex) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st1)
        return Err(e)
      }
    }
    let rc1 = db_step(st1)
    if rc1 == 100 {
      let t = db_col_text(st1, 0)
      db_finalize(st1)
      return Ok(Some(t))
    }
    db_finalize(st1)
    if rc1 != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_SCOPE_QUERY_FAILED",
          "SQLite error resolving session tenant",
        ),
      )
    }
    let st2 = match
      self.db.prepare(
        "SELECT tenant_id FROM enrolled_certs WHERE session_id_hex = ?1",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "REVOCATION_SCOPE_QUERY_FAILED",
            e,
          ),
        )
    }
    match bind_t(st2, 1, target_hex) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st2)
        return Err(e)
      }
    }
    let rc2 = db_step(st2)
    let out = if rc2 == 100 { Some(db_col_text(st2, 0)) } else { None }
    db_finalize(st2)
    if rc2 != 100 && rc2 != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_SCOPE_QUERY_FAILED",
          "SQLite error resolving cert session tenant",
        ),
      )
    }
    Ok(out)
  } else if kind == REVOKE_KIND_CERT {
    let raw = match hex_to_bytes(target_hex) {
      Ok(b) => b
      Err(_) => return Ok(None)
    }
    let ski_serial = match utf8_to_str(raw) {
      Ok(s) => s
      Err(_) => return Ok(None)
    }
    let st = match
      self.db.prepare(
        "SELECT tenant_id FROM enrolled_certs WHERE issuer_ski_serial = ?1",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "REVOCATION_SCOPE_QUERY_FAILED",
            e,
          ),
        )
    }
    match bind_t(st, 1, ski_serial) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st)
        return Err(e)
      }
    }
    let rc = db_step(st)
    let out = if rc == 100 { Some(db_col_text(st, 0)) } else { None }
    db_finalize(st)
    if rc != 100 && rc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_SCOPE_QUERY_FAILED",
          "SQLite error resolving cert tenant",
        ),
      )
    }
    Ok(out)
  } else if kind == REVOKE_KIND_TENANT_CA_VERSION {
    let st = match
      self.db.prepare(
        "SELECT tenant_id FROM enrolled_certs WHERE cert_sha256_hex = ?1",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "REVOCATION_SCOPE_QUERY_FAILED",
            e,
          ),
        )
    }
    match bind_t(st, 1, target_hex) {
      Ok(_) => ()
      Err(e) => {
        db_finalize(st)
        return Err(e)
      }
    }
    let rc = db_step(st)
    let out = if rc == 100 { Some(db_col_text(st, 0)) } else { None }
    db_finalize(st)
    if rc != 100 && rc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_SCOPE_QUERY_FAILED",
          "SQLite error resolving CA tenant",
        ),
      )
    }
    Ok(out)
  } else {
    Ok(None)
  }
}

///|
/// Confine revocation targets strictly to the revoker's tenant (Master CA excepted, `RB-11`).
fn DreamscapeService::authorize_revoker_for_target(
  self : DreamscapeService,
  revoker : EnrolledCert,
  kind : Int,
  target_hex : String,
) -> Result[Unit, ServiceDenial] {
  if revoker.scope.role == @contracts.CertRole::MasterCa &&
    revoker.scope.tenant_id == "" {
    return Ok(())
  }
  let revoker_tenant = revoker.scope.tenant_id
  if revoker_tenant.length() == 0 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REVOCATION_CROSS_TENANT_DENIED",
        "non-Master revoker must carry an explicit tenant scope",
      ),
    )
  }
  let target_tenant_opt = match
    self.resolve_revocation_target_tenant(kind, target_hex) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match target_tenant_opt {
    Some(target_tenant) =>
      if target_tenant != revoker_tenant {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "REVOCATION_CROSS_TENANT_DENIED",
            "revoker cannot revoke a credential outside its own tenant",
          ),
        )
      } else {
        Ok(())
      }
    None =>
      if kind == REVOKE_KIND_GRANT {
        Ok(())
      } else {
        Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "REVOCATION_CROSS_TENANT_DENIED",
            "revocation target not registered within revoker's tenant",
          ),
        )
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
      match bind_t(st, 1, tenant_id) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st)
          return Err(e)
        }
      }
      let qrc = db_step(st)
      if qrc == 100 {
        last_seq = db_col_int64(st, 0)
        prev_hash = db_col_text(st, 1)
      }
      db_finalize(st)
      if qrc != 100 && qrc != 101 {
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "AUDIT_QUERY_FAILED",
            "SQLite error querying audit head",
          ),
        )
      }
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, receipt.tenant_id),
    bind_i(stmt, 2, receipt.sequence),
    bind_t(stmt, 3, receipt.receipt_id),
    bind_t(stmt, 4, receipt.workspace_id),
    bind_i(stmt, 5, receipt.trust_epoch),
    bind_i(stmt, 6, receipt.holder_epoch),
    bind_i(stmt, 7, receipt.revocation_epoch),
    bind_t(stmt, 8, receipt.action),
    bind_t(stmt, 9, receipt.request_digest_hex),
    bind_i(stmt, 10, receipt.outcome_code.to_int64()),
    bind_i(stmt, 11, principal_uid),
    bind_t(stmt, 12, safe_cert),
    bind_t(stmt, 13, self.policy_digest_hex),
    bind_t(stmt, 14, safe_eff),
    bind_i(stmt, 15, recorded_utc_s),
    bind_t(stmt, 16, prev_hash),
    bind_t(stmt, 17, entry_hash_hex),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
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
  match bind_t(stmt, 1, target_tenant) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(stmt)
      return Err(e)
    }
  }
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
// Monotonic Revocation Batch Import & Local Immediate Revocation (`DMT-014`, `DMT-015`, `RB-11`)
// ============================================================================

///|
/// Import a signed, hash-linked revocation batch for a recognized issuer (`DMT-015`).
/// Enforces:
/// - Strict Ed25519 signature over `dreamscape.revocation.v1`
/// - Tenant confinement on EVERY revocation target (Master CA excepted, `RB-11`)
/// - Contiguous issuer sequence & exact `previous_sha256` chaining
/// - Protected high-water monotonicity & permanent retention of prior denials
pub fn DreamscapeService::import_revocation_batch(
  self : DreamscapeService,
  env : SignedEnvelope,
  now_utc_s : Int64,
) -> Result[RevocationImportOutcome, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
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
  let issuer_cap_opt = match self.lookup_cert_cap_cbor(issuer_hex) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let has_revoke_cap = match issuer_cap_opt {
    Some(raw_cap) =>
      match @pki.decode_cap_payload_cbor(raw_cap) {
        Ok(cp) => pki_cap_has_any_rule_with_bit(cp, @pki.PKI_CAP_CERT_REVOKE)
        Err(_) => false
      }
    None => (issuer_cert.scope.capability_mask & @contracts.CAP_REVOKE) != 0UL
  }
  if !is_ca_issuer || !has_revoke_cap {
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
  // RB-11: Confine EVERY revocation target to the issuer's tenant (Master CA excepted)!
  for entry in batch.entries {
    let tid_hex = bytes_to_hex(entry.target_id)
    match self.authorize_revoker_for_target(issuer_cert, entry.kind, tid_hex) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let batch_sha256_hex = sha256_bytes_hex(env.body_bytes)
  let prev_hex = bytes_to_hex(batch.previous_sha256)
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
  if batch.sequence == cur_seq && constant_time_eq_str(batch_sha256_hex, cur_hash) {
    let _ = self.db.exec("ROLLBACK")
    return Ok(RevocationImportOutcome::DuplicateReceipt(cur_seq))
  }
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
        match self.invalidate_leases_for_revocation_tx(entry.kind, tid_hex) {
          Ok(_) => ()
          Err(e) => {
            let _ = self.db.exec("ROLLBACK")
            return Err(e)
          }
        }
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
  let ubinds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(up_stmt, 1, issuer_hex),
    bind_i(up_stmt, 2, batch.sequence),
    bind_t(up_stmt, 3, batch_sha256_hex),
    bind_i(up_stmt, 4, batch.next_update_utc_s),
    bind_i(up_stmt, 5, now_utc_s),
  ]
  for b in ubinds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(up_stmt)
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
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
  match db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  match db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  let audit_tenant = if issuer_cert.scope.tenant_id.length() > 0 {
    issuer_cert.scope.tenant_id
  } else {
    "system"
  }
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
/// flush/mutation publication (`DMT-014`, `RB-11`). Works while Master signer is offline.
/// Strictly confines revocation targets (and optional cascade) to the revoker's tenant!
pub fn DreamscapeService::commit_local_revocation(
  self : DreamscapeService,
  revoker_cert_sha256_hex : String,
  kind : Int,
  target_id : Bytes,
  reason : Int,
  cascade_launch_id : String?,
  now_utc_s : Int64,
) -> Result[Int64, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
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
  let revoker_cap_opt = match
    self.lookup_cert_cap_cbor(revoker_cert_sha256_hex) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let has_revoke_cap = match revoker_cap_opt {
    Some(raw_cap) =>
      match @pki.decode_cap_payload_cbor(raw_cap) {
        Ok(cp) => pki_cap_has_any_rule_with_bit(cp, @pki.PKI_CAP_CERT_REVOKE)
        Err(_) => false
      }
    None => (revoker.scope.capability_mask & @contracts.CAP_REVOKE) != 0UL
  }
  if !revoker.is_revoker || !has_revoke_cap {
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
  let target_hex = bytes_to_hex(target_id)
  // RB-11: Confine target strictly to revoker's tenant (Master CA excepted)!
  match self.authorize_revoker_for_target(revoker, kind, target_hex) {
    Ok(_) => ()
    Err(e) => return Err(e)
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
  match
    self.insert_revocation_entry_tx(kind, target_hex, reason, next_rev_epoch) {
    Ok(_) =>
      match self.invalidate_leases_for_revocation_tx(kind, target_hex) {
        Ok(_) => ()
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  // Optional cascade across launch lineage (tenant-confined for non-Master revokers!)
  match cascade_launch_id {
    Some(lid) => {
      let sess_ids : Array[String] = []
      let is_master = revoker.scope.role == @contracts.CertRole::MasterCa &&
        revoker.scope.tenant_id == ""
      let sql = if is_master {
        "SELECT session_id_hex FROM enrolled_certs WHERE launch_id = ?1 AND session_id_hex != ''"
      } else {
        "SELECT session_id_hex FROM enrolled_certs WHERE launch_id = ?1 AND tenant_id = ?2 AND session_id_hex != ''"
      }
      match self.db.prepare(sql) {
        Ok(st) => {
          match bind_t(st, 1, lid) {
            Ok(_) => ()
            Err(e) => {
              db_finalize(st)
              let _ = self.db.exec("ROLLBACK")
              return Err(e)
            }
          }
          if !is_master {
            match bind_t(st, 2, revoker.scope.tenant_id) {
              Ok(_) => ()
              Err(e) => {
                db_finalize(st)
                let _ = self.db.exec("ROLLBACK")
                return Err(e)
              }
            }
          }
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
        let _ = self.invalidate_leases_for_revocation_tx(
          REVOKE_KIND_SESSION,
          sid,
        )
      }
    }
    None => ()
  }
  match db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  match db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  let audit_tenant = if revoker.scope.tenant_id.length() > 0 {
    revoker.scope.tenant_id
  } else {
    "system"
  }
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
  self.revocation_epoch = next_rev_epoch
  self.control_epoch = next_ctrl_epoch
  match self.sync_high_water(now_utc_s) {
    Ok(_) => Ok(next_rev_epoch)
    Err(e) => Err(e)
  }
}

// ============================================================================
// Sessions, Pending Deliveries, Freshness Leases & Lifecycle Fencing (`DMT-016`, `DMT-017`, `RB-13`)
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, session_id_hex),
    bind_t(stmt, 2, tenant_id),
    bind_t(stmt, 3, workspace_id),
    bind_t(stmt, 4, launch_id),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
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
  match bind_t(stmt, 1, session_id_hex) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, delivery_id),
    bind_t(stmt, 2, session_id_hex),
    bind_t(stmt, 3, connection_id),
    bind_t(stmt, 4, packet_digest_hex),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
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
  match bind_t(stmt, 1, delivery_id) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return false
    }
  }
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
  match bind_t(stmt, 1, lease_id_hex) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
fn DreamscapeService::persist_new_lease_tx(
  self : DreamscapeService,
  cert : EnrolledCert,
  peer : PeerCredentials,
  launch_id : String,
  workspace_id : String,
  packet_digest_hex : String,
  sess : SessionState,
  ws : WorkspaceControlState,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  delivery_record_opt : (String, String)?,
) -> Result[FreshnessLeaseRecord, ServiceDenial] {
  let now_utc_ms = now_utc_s * 1000L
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
  // Optional verified delivery record binding (`DMT-016`, `RB-13`)
  match delivery_record_opt {
    Some((delivery_id, conn_id)) => {
      let dst = match
        self.db.prepare(
          "INSERT OR REPLACE INTO pending_deliveries(delivery_id, session_id_hex, connection_id, packet_digest_hex, active) VALUES (?1,?2,?3,?4,0)",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DELIVERY_RECORD_FAILED",
              e,
            ),
          )
        }
      }
      let dbinds : Array[Result[Unit, ServiceDenial]] = [
        bind_t(dst, 1, delivery_id),
        bind_t(dst, 2, cert.session_id_hex),
        bind_t(dst, 3, conn_id),
        bind_t(dst, 4, packet_digest_hex),
      ]
      for b in dbinds {
        match b {
          Ok(_) => ()
          Err(e) => {
            db_finalize(dst)
            let _ = self.db.exec("ROLLBACK")
            return Err(e)
          }
        }
      }
      let drc = db_step(dst)
      db_finalize(dst)
      if drc != 101 {
        let _ = self.db.exec("ROLLBACK")
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "DELIVERY_RECORD_WRITE_FAILED",
            "failed to record recall delivery",
          ),
        )
      }
    }
    None => ()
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, rec.lease_id_hex),
    bind_t(stmt, 2, rec.tenant_id),
    bind_t(stmt, 3, rec.workspace_id),
    bind_t(stmt, 4, rec.launch_id),
    bind_t(stmt, 5, rec.session_id_hex),
    bind_t(stmt, 6, rec.cert_sha256_hex),
    bind_t(stmt, 7, rec.boot_id),
    bind_t(stmt, 8, rec.policy_digest_hex),
    bind_i(stmt, 9, rec.authority_rev),
    bind_t(stmt, 10, rec.packet_digest_hex),
    bind_i(stmt, 11, rec.lifecycle_epoch),
    bind_i(stmt, 12, rec.revocation_epoch),
    bind_i(stmt, 13, rec.holder_epoch),
    bind_i(stmt, 14, rec.issued_mono_ms),
    bind_i(stmt, 15, rec.issued_utc_ms),
    bind_i(stmt, 16, rec.expires_utc_ms),
    bind_i(stmt, 17, rec.max_turns.to_int64()),
    bind_i(stmt, 18, rec.max_tokens),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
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
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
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
/// Issue a fresh leaf-bound freshness lease strictly from an admitted, PoP-signed
/// `context:recall` request with challenge + delivery binding (`DMT-016`, `RB-13`).
/// Does NOT modify workspace `generation`, `target_revision_hex`, or `effect_count`!
pub fn DreamscapeService::issue_signed_recall_lease(
  self : DreamscapeService,
  input : RequestExecutionInput,
  delivery_id : String,
  packet_digest_hex : String,
) -> Result[FreshnessLeaseRecord, ServiceDenial] {
  if delivery_id.length() == 0 || packet_digest_hex.length() != 64 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_RECALL_DELIVERY",
        "signed recall requires non-empty delivery_id and 64-hex packet_digest",
      ),
    )
  }
  let staged = match self.admit_and_stage_request(input) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if staged.request_body.operation.command_verb != "context:recall" {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RECALL_VERB_REQUIRED",
        "freshness lease can only be issued from a signed context:recall request",
      ),
    )
  }
  // Verify canonical args_cbor explicitly binds the delivery_id / packet_digest_hex!
  let args_val = match
    cbor_decode_canonical_exact(staged.args_cbor, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_ARGS", e),
      )
  }
  let args_bound = match args_val {
    CArray(items) =>
      if items.length() == 2 {
        match (items[0], items[1]) {
          (CText(did), CText(pdig)) =>
            constant_time_eq_str(did, delivery_id) &&
            constant_time_eq_str(pdig, packet_digest_hex)
          _ => false
        }
      } else if items.length() == 1 {
        match items[0] {
          CText(pdig) => constant_time_eq_str(pdig, packet_digest_hex)
          _ => false
        }
      } else {
        false
      }
    _ => false
  }
  if !args_bound {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RECALL_DELIVERY_ARGS_MISMATCH",
        "signed recall args_cbor does not bind delivery_id and packet_digest",
      ),
    )
  }
  let workspace_id = match staged.request_body.target.workspace {
    Some(w) => w
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_REQUIRED",
          "recall requires concrete workspace target",
        ),
      )
  }
  let cert = match self.lookup_cert(staged.cert_sha256_hex) {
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
  let sess = match self.load_session(cert.session_id_hex) {
    Some(s) => s
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SESSION_LOAD_FAILED",
          "session missing",
        ),
      )
  }
  if sess.closed {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_CLOSED",
        "closed session cannot obtain recall lease",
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
  self.persist_new_lease_tx(
    cert,
    input.peer,
    input.launch_id,
    workspace_id,
    packet_digest_hex,
    sess,
    ws,
    input.now_utc_s,
    input.now_mono_ms,
    Some((delivery_id, input.connection_id)),
  )
}

///|
/// Handle all four lifecycle lease-fencing events durably across restarts (`DMT-017`).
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
      let st1 = match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 1, compaction_token = ?2 WHERE session_id_hex = ?3",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match
        (
          bind_i(st1, 1, new_epoch),
          bind_t(st1, 2, out_token),
          bind_t(st1, 3, session_id_hex),
        ) {
        (Ok(_), Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(st1)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind pre_compact",
            ),
          )
        }
      }
      let _ = db_step(st1)
      db_finalize(st1)

      let st2 = match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match bind_t(st2, 1, session_id_hex) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st2)
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
      let _ = db_step(st2)
      inv_leases = self.db.changes()
      db_finalize(st2)

      let st3 = match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match bind_t(st3, 1, session_id_hex) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st3)
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
      let _ = db_step(st3)
      cancel_deliv = self.db.changes()
      db_finalize(st3)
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
      let st = match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 0, compaction_token = '', last_checkpoint_hex = ?2 WHERE session_id_hex = ?3",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match
        (
          bind_i(st, 1, new_epoch),
          bind_t(st, 2, checkpoint_digest_hex),
          bind_t(st, 3, session_id_hex),
        ) {
        (Ok(_), Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(st)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind post_compact",
            ),
          )
        }
      }
      let _ = db_step(st)
      db_finalize(st)
      "lifecycle:post_compact"
    }
    Disconnect => {
      new_epoch = sess.lifecycle_epoch + 1L
      let _ = self.challenges.fence_connection(connection_id)
      let st1 = match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1 WHERE session_id_hex = ?2",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match (bind_i(st1, 1, new_epoch), bind_t(st1, 2, session_id_hex)) {
        (Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(st1)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind disconnect",
            ),
          )
        }
      }
      let _ = db_step(st1)
      db_finalize(st1)

      let st2 = match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match bind_t(st2, 1, session_id_hex) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st2)
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
      let _ = db_step(st2)
      inv_leases = self.db.changes()
      db_finalize(st2)

      let st3 = match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE (session_id_hex = ?1 OR connection_id = ?2) AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match (bind_t(st3, 1, session_id_hex), bind_t(st3, 2, connection_id)) {
        (Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(st3)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind disconnect deliveries",
            ),
          )
        }
      }
      let _ = db_step(st3)
      cancel_deliv = self.db.changes()
      db_finalize(st3)
      "lifecycle:disconnect"
    }
    Close => {
      new_epoch = sess.lifecycle_epoch + 1L
      now_closed = true
      out_token = ""
      let _ = self.challenges.fence_connection(connection_id)
      let st1 = match
        self.db.prepare(
          "UPDATE sessions SET lifecycle_epoch = ?1, compaction_pending = 0, compaction_token = '', closed = 1 WHERE session_id_hex = ?2",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match (bind_i(st1, 1, new_epoch), bind_t(st1, 2, session_id_hex)) {
        (Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(st1)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind close",
            ),
          )
        }
      }
      let _ = db_step(st1)
      db_finalize(st1)

      let st2 = match
        self.db.prepare(
          "UPDATE freshness_leases SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match bind_t(st2, 1, session_id_hex) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st2)
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
      let _ = db_step(st2)
      inv_leases = self.db.changes()
      db_finalize(st2)

      let st3 = match
        self.db.prepare(
          "UPDATE pending_deliveries SET active = 0 WHERE session_id_hex = ?1 AND active = 1",
        ) {
        Ok(s) => s
        Err(e) => {
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LIFECYCLE_UPDATE_FAILED",
              e,
            ),
          )
        }
      }
      match bind_t(st3, 1, session_id_hex) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st3)
          let _ = self.db.exec("ROLLBACK")
          return Err(e)
        }
      }
      let _ = db_step(st3)
      cancel_deliv = self.db.changes()
      db_finalize(st3)
      "lifecycle:close"
    }
  }
  let next_ctrl = self.control_epoch + 1L
  match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
// Certified Cross-Model Holder Transfer & Signed Provider Reservations (`DMT-024`, `RB-05`)
// ============================================================================

///|
/// Extract `(signed_reservation_id, optional_signed_intent_digest)` from a signed request's
/// `target.resource_id` and canonical `args_cbor` (`RB-05`).
fn extract_signed_reservation_binding(
  req : RequestBody,
  args_cbor : Bytes,
) -> Result[(String, String?), ServiceDenial] {
  let args_val = match
    cbor_decode_canonical_exact(args_cbor, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_ARGS", e),
      )
  }
  let (args_res_id, args_intent_opt) = match args_val {
    CArray(items) =>
      if items.length() == 2 {
        match (items[0], items[1]) {
          (CText(rid), CText(intent_hex)) => (Some(rid), Some(intent_hex))
          _ => (None, None)
        }
      } else if items.length() == 1 {
        match items[0] {
          CText(rid) => (Some(rid), None)
          _ => (None, None)
        }
      } else {
        (None, None)
      }
    _ => (None, None)
  }
  match (req.target.resource_id, args_res_id) {
    (Some(trid), Some(arid)) =>
      if !constant_time_eq_str(trid, arid) {
        Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "RESERVATION_ID_MISMATCH",
            "signed target resource_id conflicts with signed args reservation_id",
          ),
        )
      } else {
        Ok((trid, args_intent_opt))
      }
    (Some(trid), None) => Ok((trid, args_intent_opt))
    (None, Some(arid)) => Ok((arid, args_intent_opt))
    (None, None) =>
      Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "RESERVATION_BINDING_MISSING",
          "signed request must bind reservation_id in target or canonical args",
        ),
      )
  }
}

///|
/// Package-private plain-`INSERT` reservation persistence helper (`RB-05`: NOT `pub`!).
/// Production and external callers MUST use `create_signed_provider_reservation`.
fn DreamscapeService::create_provider_reservation(
  self : DreamscapeService,
  res : ProviderReservation,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT INTO provider_reservations(reservation_id, tenant_id, workspace_id, intent_digest_hex, owner_holder_epoch, owner_cert_hex, status, cost_units, recovered_by_cert_hex) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9)",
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
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, res.reservation_id),
    bind_t(stmt, 2, res.tenant_id),
    bind_t(stmt, 3, res.workspace_id),
    bind_t(stmt, 4, res.intent_digest_hex),
    bind_i(stmt, 5, res.owner_holder_epoch),
    bind_t(stmt, 6, res.owner_cert_hex),
    bind_t(stmt, 7, res.status.label()),
    bind_i(stmt, 8, res.cost_units),
    bind_t(stmt, 9, res.recovered_by_cert_hex),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "RESERVATION_ALREADY_EXISTS",
        "provider reservation already exists",
      ),
    )
  } else {
    Ok(())
  }
}

///|
/// Authenticated creation of a provider signing reservation bound to an active
/// holder session's PoP-signed request (`RB-05`).
pub fn DreamscapeService::create_signed_provider_reservation(
  self : DreamscapeService,
  reservation_id : String,
  cost_units : Int64,
  input : RequestExecutionInput,
) -> Result[ProviderReservation, ServiceDenial] {
  if reservation_id.length() == 0 || cost_units <= 0L {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_RESERVATION_PARAMS",
        "reservation_id must be non-empty and cost_units positive",
      ),
    )
  }
  let staged = match self.admit_and_stage_request(input) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let (signed_res_id, _) = match
    extract_signed_reservation_binding(staged.request_body, staged.args_cbor) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !constant_time_eq_str(signed_res_id, reservation_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RESERVATION_ID_MISMATCH",
        "signed request reservation_id does not match requested reservation",
      ),
    )
  }
  let target_ws = match staged.request_body.target.workspace {
    Some(w) => w
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_REQUIRED",
          "provider reservation requires concrete workspace",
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
  let cert = match self.lookup_cert(staged.cert_sha256_hex) {
    Some(c) => c
    None => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CERT_UNKNOWN",
          "certificate missing",
        ),
      )
    }
  }
  match
    self.verify_chain_revocation_and_freshness(
      cert,
      input.now_utc_s,
      "CREDENTIAL_REVOKED",
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  let ws = match self.load_workspace(staged.request_body.target.tenant, target_ws) {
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
        "WRITER_FENCED_OR_NOT_HOLDER",
        "only active workspace holder may create a provider reservation",
      ),
    )
  }
  let res : ProviderReservation = {
    reservation_id,
    tenant_id: staged.request_body.target.tenant,
    workspace_id: target_ws,
    intent_digest_hex: staged.intent_digest_hex,
    owner_holder_epoch: ws.holder_epoch,
    owner_cert_hex: staged.cert_sha256_hex,
    status: ProviderReservationStatus::Reserved,
    cost_units,
    recovered_by_cert_hex: "",
  }
  match self.create_provider_reservation(res) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  let next_ctrl = self.control_epoch + 1L
  match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if input.now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", input.now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  match
    self.append_audit_tx(
      res.tenant_id,
      res.workspace_id,
      ws.holder_epoch,
      "provider:reserve",
      staged.intent_digest_hex,
      0,
      input.peer.uid,
      staged.cert_sha256_hex,
      sha256_hex(reservation_id),
      input.now_utc_s,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
  let _ = self.sync_high_water(input.now_utc_s)
  Ok(res)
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
  match bind_t(stmt, 1, reservation_id) {
    Ok(_) => ()
    Err(_) => {
      db_finalize(stmt)
      return None
    }
  }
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
  if incoming_cert.scope.role != @contracts.CertRole::SessionLeaf ||
    incoming_cert.is_approval_leaf {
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
  let auth_chain = match
    self.verify_chain_revocation_and_freshness(
      auth_cert,
      now_utc_s,
      "TRANSFER_CERT_REVOKED",
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match
    self.verify_chain_revocation_and_freshness(
      incoming_cert,
      now_utc_s,
      "TRANSFER_CERT_REVOKED",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let transfer_op : OperationSpec = {
    capability_bit: 10,
    command_verb: "holder:transfer",
  }
  let has_transfer_authority = match
    self.authorize_chain_for_target_op(
      auth_chain,
      ws_target,
      transfer_op,
      "TRANSFER_UNAUTHORIZED_SIGNER",
    ) {
    Ok(_) => true
    Err(_) => false
  }
  let is_ca_override = (
      auth_cert.scope.role == @contracts.CertRole::MasterCa ||
      auth_cert.scope.role == @contracts.CertRole::TeamCa ||
      auth_cert.scope.role == @contracts.CertRole::TenantCa ||
      auth_cert.scope.role == @contracts.CertRole::CoordinatorCa
    ) &&
    has_transfer_authority &&
    (
      auth_cert.scope.role == @contracts.CertRole::MasterCa ||
      auth_cert.scope.tenant_id == transfer.tenant
    )
  let is_outgoing_holder_auth = constant_time_eq_str(auth_hex, outgoing_hex) &&
    has_transfer_authority &&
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
  match bind_t(dup_check, 1, transfer_id_hex) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(dup_check)
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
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
  let ebinds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(ev_stmt, 1, transfer_id_hex),
    bind_t(ev_stmt, 2, transfer.tenant),
    bind_t(ev_stmt, 3, transfer.workspace),
    bind_i(ev_stmt, 4, ws.holder_epoch),
    bind_i(ev_stmt, 5, next_epoch),
    bind_t(ev_stmt, 6, ws.k15_head_sha256_hex),
    bind_t(ev_stmt, 7, new_head_hex),
    bind_t(ev_stmt, 8, outgoing_hex),
    bind_t(ev_stmt, 9, incoming_hex),
    bind_t(ev_stmt, 10, auth_hex),
    bind_i(ev_stmt, 11, now_utc_s),
  ]
  for b in ebinds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(ev_stmt)
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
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
  // 2. Replace active holder, advance holder_epoch, update K15 head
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
  let wbinds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(ws_stmt, 1, incoming_holder_id),
    bind_i(ws_stmt, 2, next_epoch),
    bind_t(ws_stmt, 3, new_head_hex),
    bind_t(ws_stmt, 4, incoming_hex),
    bind_t(ws_stmt, 5, incoming_spki_hex),
    bind_t(ws_stmt, 6, transfer.tenant),
    bind_t(ws_stmt, 7, transfer.workspace),
  ]
  for b in wbinds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(ws_stmt)
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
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
  // 3. Revoke outgoing writer cert & session + fence outgoing & pre-epoch incoming leases
  let next_rev_epoch = self.revocation_epoch + 1L
  let next_ctrl_epoch = self.control_epoch + 1L
  match self.lookup_cert(outgoing_hex) {
    Some(out_cert) => {
      let out_ski_hex = bytes_to_hex(str_to_utf8(out_cert.issuer_ski_serial))
      let _ = self.insert_revocation_entry_tx(
        REVOKE_KIND_CERT,
        out_ski_hex,
        4,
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
      match
        (
          bind_t(st, 1, transfer.tenant),
          bind_t(st, 2, transfer.workspace),
          bind_t(st, 3, outgoing_hex),
        ) {
        (Ok(_), Ok(_), Ok(_)) => {
          let _ = db_step(st)
          db_finalize(st)
        }
        _ => {
          db_finalize(st)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to fence outgoing leases",
            ),
          )
        }
      }
    }
    Err(_) => ()
  }
  match
    self.db.prepare(
      "UPDATE freshness_leases SET active = 0 WHERE tenant_id = ?1 AND workspace_id = ?2 AND cert_sha256_hex = ?3 AND holder_epoch < ?4",
    ) {
    Ok(st) => {
      match
        (
          bind_t(st, 1, transfer.tenant),
          bind_t(st, 2, transfer.workspace),
          bind_t(st, 3, incoming_hex),
          bind_i(st, 4, next_epoch),
        ) {
        (Ok(_), Ok(_), Ok(_), Ok(_)) => {
          let _ = db_step(st)
          db_finalize(st)
        }
        _ => {
          db_finalize(st)
          let _ = self.db.exec("ROLLBACK")
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to fence pre-epoch incoming leases",
            ),
          )
        }
      }
    }
    Err(_) => ()
  }
  // Provider reservations remain Status=Reserved (charged) until explicit signed `sign:recover`!
  match db_set_meta(self.db, "revocation_epoch", next_rev_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  match db_set_meta(self.db, "control_epoch", next_ctrl_epoch, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
/// Reconcile / recover a retained provider reservation after holder transfer (`DMT-024`, `RB-05`).
/// Security invariants:
/// - Extracts `reservation_id` (and optional `intent_digest_hex`) from the SIGNED request
///   (`target.resource_id` / canonical `args_cbor`) and rejects if it does not match `reservation_id`
///   or the stored reservation's `intent_digest_hex`!
/// - Performs reservation lookup, status verification, and `UPDATE ... WHERE status = 'reserved'`
///   with `changes() == 1` STRICTLY INSIDE `BEGIN IMMEDIATE`!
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
  // RB-05: Bind reservation_id & optional intent_digest_hex from signed request!
  let (signed_res_id, signed_intent_opt) = match
    extract_signed_reservation_binding(staged.request_body, staged.args_cbor) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !constant_time_eq_str(signed_res_id, reservation_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RESERVATION_ID_MISMATCH",
        "signed sign:recover request is bound to a different reservation_id",
      ),
    )
  }
  let target_ws = match staged.request_body.target.workspace {
    Some(w) => w
    None => ""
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
  let res = match self.load_provider_reservation(reservation_id) {
    Some(r) => r
    None => {
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "RESERVATION_NOT_FOUND",
          "provider reservation not found",
        ),
      )
    }
  }
  if res.tenant_id != staged.request_body.target.tenant ||
    res.workspace_id != target_ws {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "RESERVATION_SCOPE_MISMATCH",
        "provider reservation belongs to a different tenant or workspace",
      ),
    )
  }
  match signed_intent_opt {
    Some(sig_intent) =>
      if !constant_time_eq_str(sig_intent, res.intent_digest_hex) {
        let _ = self.db.exec("ROLLBACK")
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "RESERVATION_INTENT_MISMATCH",
            "signed sign:recover intent_digest_hex does not match stored reservation",
          ),
        )
      }
    None => ()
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
  // RB-05: Atomic guarded UPDATE inside BEGIN IMMEDIATE with changes() == 1!
  let stmt = match
    self.db.prepare(
      "UPDATE provider_reservations SET status = 'reconciled', recovered_by_cert_hex = ?1 WHERE reservation_id = ?2 AND status = 'reserved'",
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
  match
    (
      bind_t(stmt, 1, staged.cert_sha256_hex),
      bind_t(stmt, 2, reservation_id),
    ) {
    (Ok(_), Ok(_)) => ()
    _ => {
      db_finalize(stmt)
      let _ = self.db.exec("ROLLBACK")
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "DB_BIND_FAILED",
          "failed to bind reservation recovery",
        ),
      )
    }
  }
  let rc = db_step(stmt)
  let updated = self.db.changes()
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
  if updated != 1 {
    let _ = self.db.exec("ROLLBACK")
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "RESERVATION_NOT_PENDING",
        "provider reservation already resolved or not reserved",
      ),
    )
  }
  let next_ctrl = self.control_epoch + 1L
  match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
  }
  if input.now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", input.now_utc_s, "") {
      Ok(_) => ()
      Err(e) => {
        let _ = self.db.exec("ROLLBACK")
        return Err(e)
      }
    }
  }
  match
    self.append_audit_tx(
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
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.db.exec("ROLLBACK")
      return Err(e)
    }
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
  let _ = self.sync_high_water(input.now_utc_s)
  res.status = ProviderReservationStatus::Reconciled
  res.recovered_by_cert_hex = staged.cert_sha256_hex
  Ok(res)
}

// ============================================================================
// Core Admission, Owner Approval Verification, Publication Guard & Retry
// (`DMT-007/008/009/014/018`, `RB-04`, `RB-11`, `RB-12`, `RB-13`)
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
/// Verify an approval leaf's identity, tenant/namespace confinement (`RB-11`),
/// per-rule `plan:approve` authority (`RB-04`), validity window, revocation &
/// issuer freshness (`RB-10`, `RB-12`).
fn DreamscapeService::verify_approver_cert_live(
  self : DreamscapeService,
  appr : ApprovalBody,
  target : ConcreteTarget,
  now_utc_s : Int64,
) -> Result[EnrolledCert, ServiceDenial] {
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
  if !appr_cert.is_approval_leaf {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVAL_CERT_UNAUTHORIZED",
        "certificate lacks approval leaf EKU",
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
  let appr_chain = match
    self.verify_chain_revocation_and_freshness(
      appr_cert,
      now_utc_s,
      "APPROVAL_CERT_REVOKED",
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  // RB-11: Strictly confine approver leaf to target's tenant & namespace!
  if !target_within_cert_scope(target, appr_cert.scope) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "APPROVER_SCOPE_DENIED",
        "approval leaf tenant or namespace does not cover target",
      ),
    )
  }
  let approve_op : OperationSpec = {
    capability_bit: 18,
    command_verb: "plan:approve",
  }
  match
    self.authorize_chain_for_target_op(
      appr_chain,
      target,
      approve_op,
      "APPROVER_SCOPE_DENIED",
    ) {
    Ok(_) => ()
    Err(e) =>
      if e.error_code == "CAPABILITY_DENIED" {
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "APPROVAL_CERT_UNAUTHORIZED",
            "approval leaf lacks plan:approve for target",
          ),
        )
      } else {
        return Err(e)
      }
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
  Ok(appr_cert)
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
  let appr_cert = match
    self.verify_approver_cert_live(appr, req.target, now_utc_s) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match
    verify_signed_envelope(DOMAIN_APPROVAL_V1, approval_env, appr_cert.public_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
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
  match bind_t(cstmt, 1, appr_id_hex) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(cstmt)
      return Err(e)
    }
  }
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
/// Phase 1: Full admission validation producing a `StagedPublication` with ZERO
/// target state mutation (`DMT-007`, `DMT-018`, `RB-04`, `RB-10`, `RB-11`).
pub fn DreamscapeService::admit_and_stage_request(
  self : DreamscapeService,
  input : RequestExecutionInput,
) -> Result[StagedPublication, ServiceDenial] {
  // Precedence 1: Global authority availability (rollback / clock high-water -> exit 1)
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

  // Precedence 3: Authentication, Peer, Launch, PoP, Challenge, Per-Rule Scope/Cap,
  // Fail-Closed Revocation + Per-Issuer Freshness, Holder, Approval (exit 3 / exit 1 if stale)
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
  if cert.scope.role != @contracts.CertRole::SessionLeaf || cert.is_approval_leaf {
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
  // Strict Ed25519 PoP verification (via `@pki.ed25519_verify_strict`, rejecting small-order A & R!)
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
  // Fail-closed chain revocation + per-issuer revocation freshness (`RB-10`, `RB-11`)
  let cert_chain = match
    self.verify_chain_revocation_and_freshness(
      cert,
      input.now_utc_s,
      "CREDENTIAL_REVOKED",
    ) {
    Ok(c) => c
    Err(e) => return deny(e)
  }
  // Per-rule concrete capability & scope check (`RB-04`)
  match
    self.authorize_chain_for_target_op(
      cert_chain,
      req.target,
      req.operation,
      "SCOPE_DENIED",
    ) {
    Ok(_) => ()
    Err(e) => return deny(e)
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
      match bind_t(st, 1, intent_key) {
        Ok(_) => ()
        Err(e) => {
          db_finalize(st)
          return deny(e)
        }
      }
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

  // Exact owner approval validation (`DMT-009`, `RB-11`)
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
      exceeds_ceiling_i64(
        ws.used_bytes,
        input.requested_bytes,
        cert.scope.limits.max_bytes,
      ) ||
      exceeds_ceiling_i64(
        ws.used_inodes,
        input.requested_inodes,
        cert.scope.limits.max_inodes,
      )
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
/// RE-VALIDATE EVERY live security invariant INSIDE the transaction (`RB-12`, `DMT-014`, `DMT-024`):
/// - requester cert validity, non-revocation & issuer freshness
/// - request expiry against live `now_utc_s`
/// - session non-closed & workspace active holder
/// - durable mutation retry reconciliation (`DMT-008`)
/// - approver cert validity, non-revocation, tenant scope & approval expiry (`RB-11`, `RB-12`)
/// - live reviewed plan, live target revision & atomic single-use approval consumption (`DMT-009`)
/// - live byte & inode quota ceilings (`RB-12`)
/// - live freshness lease (`DMT-016`, `DMT-017`)
/// - verb-routed effect (`RB-13`: read-only verbs NEVER mutate `generation`/`target_revision_hex`/`effect_count`!)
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

  // 1. Re-read live requester cert, validity, revocation & issuer freshness INSIDE guard (`DMT-014`, `RB-12`)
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
  let now_utc_ms = now_utc_s * 1000L
  if now_utc_ms < cert.scope.not_before_ms ||
    now_utc_ms >= cert.scope.not_after_ms {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_EXPIRED_AT_PUBLISH",
        "session certificate expired before publication boundary",
      ),
    )
  }
  if now_utc_s > req.expires_utc_s {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "REQUEST_EXPIRED_AT_PUBLISH",
        "signed request expired before publication boundary",
      ),
    )
  }
  match
    self.verify_chain_revocation_and_freshness(
      cert,
      now_utc_s,
      "REVOKED_AT_PUBLICATION_BOUNDARY",
    ) {
    Ok(_) => ()
    Err(e) => return abort_deny(e)
  }
  // 2. Re-read live session & workspace state INSIDE guard (`DMT-017`, `DMT-024`)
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
  match bind_t(lookup_stmt, 1, intent_key) {
    Ok(_) => ()
    Err(e) => {
      db_finalize(lookup_stmt)
      return abort_deny(e)
    }
  }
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
      match
        (
          bind_t(ev_check, 1, existing_eff_dig),
          bind_t(ev_check, 2, req_id_hex),
        ) {
        (Ok(_), Ok(_)) => ()
        _ => {
          db_finalize(ev_check)
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "DB_BIND_FAILED",
              "failed to bind reconcile query",
            ),
          )
        }
      }
      let found_ev = db_step(ev_check) == 100
      let found_gen = if found_ev { db_col_int64(ev_check, 0) } else { 0L }
      db_finalize(ev_check)
      if found_ev {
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
            match
              (
                bind_i(up, 1, found_gen),
                bind_t(up, 2, rcpt.receipt_id),
                bind_t(up, 3, intent_key),
              ) {
              (Ok(_), Ok(_), Ok(_)) => {
                let _ = db_step(up)
                db_finalize(up)
              }
              _ => {
                db_finalize(up)
                return abort_deny(
                  make_denial(
                    @contracts.DenialCode::RuntimeUnavailable,
                    "DB_BIND_FAILED",
                    "failed to finalize reconciled intent",
                  ),
                )
              }
            }
          }
          Err(e) =>
            return abort_deny(
              make_denial(
                @contracts.DenialCode::RuntimeUnavailable,
                "INTENT_FINALIZE_FAILED",
                e,
              ),
            )
        }
        let next_ctrl = self.control_epoch + 1L
        match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
          Ok(_) => ()
          Err(e) => return abort_deny(e)
        }
        if now_utc_s > self.high_water_utc_s {
          match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
            Ok(_) => ()
            Err(e) => return abort_deny(e)
          }
        }
        let _ = self.db.exec("COMMIT")
        self.control_epoch = next_ctrl
        let _ = self.sync_high_water(now_utc_s)
        return Ok(
          MutationOutcome::ReplayedFromReceipt(rcpt, existing_eff_dig, found_gen),
        )
      } else {
        match
          self.db.prepare(
            "UPDATE mutation_intents SET status = 'uncertain' WHERE intent_key = ?1",
          ) {
          Ok(up) => {
            match bind_t(up, 1, intent_key) {
              Ok(_) => {
                let _ = db_step(up)
                db_finalize(up)
              }
              Err(e) => {
                db_finalize(up)
                return abort_deny(e)
              }
            }
          }
          Err(e) =>
            return abort_deny(
              make_denial(
                @contracts.DenialCode::RuntimeUnavailable,
                "INTENT_UPDATE_FAILED",
                e,
              ),
            )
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
  }

  // 4. Re-validate live byte & inode quota ceilings INSIDE publication guard (`RB-12`)
  if staged.requested_bytes < 0L || staged.requested_inodes < 0L {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "NEGATIVE_QUOTA_REQUEST",
        "negative resource request at publication boundary",
      ),
    )
  }
  if exceeds_ceiling_i64(
      ws.used_bytes,
      staged.requested_bytes,
      cert.scope.limits.max_bytes,
    ) ||
    exceeds_ceiling_i64(
      ws.used_inodes,
      staged.requested_inodes,
      cert.scope.limits.max_inodes,
    ) {
    return abort_deny(
      make_denial(
        @contracts.DenialCode::QuotaExceeded,
        "QUOTA_EXCEEDED_AT_PUBLISH",
        "tenant or session byte/inode ceiling exceeded at publication boundary",
      ),
    )
  }

  // 5. Re-validate live lease inside publication guard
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
        now_utc_ms,
        now_mono_ms,
        staged.turn_cost,
        staged.token_cost,
      ) {
      Ok(_) => ()
      Err(e) => return abort_deny(e)
    }
  }

  // 6. RB-13: Strictly route non-mutating / read-only verbs so they NEVER
  // increment workspace `generation`, `effect_count`, or `target_revision_hex`!
  if operation_is_read_only(req.operation) || !operation_is_mutating(req.operation) {
    if active_lease_hex.length() > 0 &&
      (staged.turn_cost > 0 || staged.token_cost > 0L) {
      match
        self.db.prepare(
          "UPDATE freshness_leases SET used_turns = used_turns + ?1, used_tokens = used_tokens + ?2 WHERE lease_id_hex = ?3",
        ) {
        Ok(ls) => {
          match
            (
              bind_i(ls, 1, staged.turn_cost.to_int64()),
              bind_i(ls, 2, staged.token_cost),
              bind_t(ls, 3, active_lease_hex),
            ) {
            (Ok(_), Ok(_), Ok(_)) => {
              let _ = db_step(ls)
              db_finalize(ls)
            }
            _ => {
              db_finalize(ls)
              return abort_deny(
                make_denial(
                  @contracts.DenialCode::RuntimeUnavailable,
                  "DB_BIND_FAILED",
                  "failed to update read lease counters",
                ),
              )
            }
          }
        }
        Err(e) =>
          return abort_deny(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "LEASE_UPDATE_FAILED",
              e,
            ),
          )
      }
    }
    let read_digest = sha256_hex(
      "dreamscape.read.v1|" +
      req.target.tenant +
      "|" +
      target_ws +
      "|" +
      req_id_hex +
      "|" +
      staged.intent_digest_hex,
    )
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
        read_digest,
        now_utc_s,
      ) {
      Ok(r) => r
      Err(e) => return abort_deny(e)
    }
    let next_ctrl = self.control_epoch + 1L
    match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
      Ok(_) => ()
      Err(e) => return abort_deny(e)
    }
    if now_utc_s > self.high_water_utc_s {
      match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
        Ok(_) => ()
        Err(e) => return abort_deny(e)
      }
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
    return Ok(MutationOutcome::Executed(rcpt, read_digest, ws.generation))
  }

  // 7. Re-validate approver cert (validity, revocation, tenant scope), approval expiry,
  // live plan & target revision, and atomically consume single-use approval (`DMT-009`, `RB-11`, `RB-12`)!
  let mut appr_id_hex = ""
  match staged.approval_body {
    Some(appr) => {
      // RB-12: Re-check approver cert validity, non-revocation, issuer freshness, scope & approval expiry!
      match self.verify_approver_cert_live(appr, req.target, now_utc_s) {
        Ok(_) => ()
        Err(e) => return abort_deny(e)
      }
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
        let abinds : Array[Result[Unit, ServiceDenial]] = [
          bind_t(ins_appr, 1, appr_id_hex),
          bind_t(ins_appr, 2, req.target.tenant),
          bind_t(ins_appr, 3, req_id_hex),
          bind_t(ins_appr, 4, staged.approval_sha256_hex),
          bind_t(ins_appr, 5, ws.live_plan_hex),
          bind_t(ins_appr, 6, ws.target_revision_hex),
          bind_i(ins_appr, 7, now_utc_s),
        ]
        for b in abinds {
          match b {
            Ok(_) => ()
            Err(e) => {
              db_finalize(ins_appr)
              return abort_deny(e)
            }
          }
        }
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
      match
        self.write_intent_tx(
          intent_key,
          req.target.tenant,
          target_ws,
          req_id_hex,
          staged.intent_digest_hex,
          "prepared",
          next_gen,
          0L,
          effect_digest_hex,
          "",
          appr_id_hex,
        ) {
        Ok(_) => ()
        Err(e) => return abort_deny(e)
      }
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
      match
        self.write_intent_tx(
          intent_key,
          req.target.tenant,
          target_ws,
          req_id_hex,
          staged.intent_digest_hex,
          "pending_effect",
          next_gen,
          0L,
          effect_digest_hex,
          "",
          appr_id_hex,
        ) {
        Ok(_) => ()
        Err(e) => return abort_deny(e)
      }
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
      match
        self.write_intent_tx(
          intent_key,
          req.target.tenant,
          target_ws,
          req_id_hex,
          staged.intent_digest_hex,
          "pending_effect",
          next_gen,
          0L,
          effect_digest_hex,
          "",
          appr_id_hex,
        ) {
        Ok(_) => ()
        Err(e) => return abort_deny(e)
      }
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

  // Normal durable commit for mutating verb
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
  match
    self.write_intent_tx(
      intent_key,
      req.target.tenant,
      target_ws,
      req_id_hex,
      staged.intent_digest_hex,
      "committed",
      next_gen,
      next_gen,
      effect_digest_hex,
      rcpt.receipt_id,
      appr_id_hex,
    ) {
    Ok(_) => ()
    Err(e) => return abort_deny(e)
  }
  let next_ctrl = self.control_epoch + 1L
  match db_set_meta(self.db, "control_epoch", next_ctrl, "") {
    Ok(_) => ()
    Err(e) => return abort_deny(e)
  }
  if now_utc_s > self.high_water_utc_s {
    match db_set_meta(self.db, "high_water_utc_s", now_utc_s, "") {
      Ok(_) => ()
      Err(e) => return abort_deny(e)
    }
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
fn DreamscapeService::write_intent_tx(
  self : DreamscapeService,
  intent_key : String,
  tenant_id : String,
  workspace_id : String,
  req_id_hex : String,
  intent_digest_hex : String,
  status : String,
  expected_gen : Int64,
  committed_gen : Int64,
  effect_digest_hex : String,
  receipt_id : String,
  approval_id_hex : String,
) -> Result[Unit, ServiceDenial] {
  let stmt = match
    self.db.prepare(
      "INSERT OR REPLACE INTO mutation_intents(intent_key, tenant_id, workspace_id, request_id_hex, intent_digest_hex, status, expected_generation, committed_generation, effect_digest_hex, receipt_id, approval_id_hex) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11)",
    ) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "INTENT_WRITE_FAILED",
          e,
        ),
      )
  }
  let binds : Array[Result[Unit, ServiceDenial]] = [
    bind_t(stmt, 1, intent_key),
    bind_t(stmt, 2, tenant_id),
    bind_t(stmt, 3, workspace_id),
    bind_t(stmt, 4, req_id_hex),
    bind_t(stmt, 5, intent_digest_hex),
    bind_t(stmt, 6, status),
    bind_i(stmt, 7, expected_gen),
    bind_i(stmt, 8, committed_gen),
    bind_t(stmt, 9, effect_digest_hex),
    bind_t(stmt, 10, receipt_id),
    bind_t(stmt, 11, approval_id_hex),
  ]
  for b in binds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(stmt)
        return Err(e)
      }
    }
  }
  let rc = db_step(stmt)
  db_finalize(stmt)
  if rc != 101 {
    Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "INTENT_FINALIZE_WRITE_FAILED",
        "failed to persist mutation intent",
      ),
    )
  } else {
    Ok(())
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
  let wbinds : Array[Result[Unit, ServiceDenial]] = [
    bind_i(ws_up, 1, next_gen),
    bind_t(ws_up, 2, effect_digest_hex),
    bind_i(ws_up, 3, delta_bytes),
    bind_i(ws_up, 4, delta_inodes),
    bind_t(ws_up, 5, tenant_id),
    bind_t(ws_up, 6, workspace_id),
  ]
  for b in wbinds {
    match b {
      Ok(_) => ()
      Err(e) => {
        db_finalize(ws_up)
        return Err(e)
      }
    }
  }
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
    let ls = match
      self.db.prepare(
        "UPDATE freshness_leases SET used_turns = used_turns + ?1, used_tokens = used_tokens + ?2 WHERE lease_id_hex = ?3",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "LEASE_UPDATE_FAILED",
            e,
          ),
        )
    }
    match
      (
        bind_i(ls, 1, turn_cost.to_int64()),
        bind_i(ls, 2, token_cost),
        bind_t(ls, 3, lease_id_hex),
      ) {
      (Ok(_), Ok(_), Ok(_)) => ()
      _ => {
        db_finalize(ls)
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "DB_BIND_FAILED",
            "failed to update lease usage",
          ),
        )
      }
    }
    let lrc = db_step(ls)
    db_finalize(ls)
    if lrc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "LEASE_UPDATE_FAILED",
          "failed to persist lease usage",
        ),
      )
    }
  }
  if record_effect_evidence {
    let es = match
      self.db.prepare(
        "INSERT OR IGNORE INTO committed_effects(effect_digest_hex, tenant_id, workspace_id, generation, request_id_hex) VALUES (?1,?2,?3,?4,?5)",
      ) {
      Ok(s) => s
      Err(e) =>
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "EVIDENCE_INSERT_FAILED",
            e,
          ),
        )
    }
    let ebinds : Array[Result[Unit, ServiceDenial]] = [
      bind_t(es, 1, effect_digest_hex),
      bind_t(es, 2, tenant_id),
      bind_t(es, 3, workspace_id),
      bind_i(es, 4, next_gen),
      bind_t(es, 5, req_id_hex),
    ]
    for b in ebinds {
      match b {
        Ok(_) => ()
        Err(e) => {
          db_finalize(es)
          return Err(e)
        }
      }
    }
    let erc = db_step(es)
    db_finalize(es)
    if erc != 101 {
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "EVIDENCE_WRITE_FAILED",
          "failed to persist committed effect evidence",
        ),
      )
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
///
/// Launch identity binding (`RB-01` daemon half):
/// - If `launch_id` is non-empty, enforces exact equality against the requesting
///   certificate's enrolled `launch_id` (`LAUNCH_MISMATCH` on mismatch).
/// - If `launch_id` is empty (`""`, multi-client daemon mode), derives `effective_launch_id`
///   STRICTLY from the enrolled certificate bound to `body.cert_der_sha256` ONLY AFTER
///   verifying kernel `SO_PEERCRED` (`uid`/`gid`), `session_id` match, Ed25519 PoP signature,
///   and active `sessions.launch_id` parity!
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
  let effective_launch_id = if launch_id.length() > 0 {
    launch_id
  } else {
    let cert_hex = bytes_to_hex(body.cert_der_sha256)
    let cert = match self.lookup_cert(cert_hex) {
      Some(c) => c
      None =>
        return conn.encode_error_frame(
          Some(req_frame.request_id),
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "CERT_UNKNOWN",
            "requesting certificate not enrolled",
          ),
        )
    }
    if cert.launch_id.length() == 0 {
      return conn.encode_error_frame(
        Some(req_frame.request_id),
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "LAUNCH_ID_MISSING",
          "enrolled certificate lacks bound launch identity",
        ),
      )
    }
    if cert.bound_uid != conn.peer.uid || cert.bound_gid != conn.peer.gid {
      return conn.encode_error_frame(
        Some(req_frame.request_id),
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "PEER_CREDENTIAL_MISMATCH",
          "SO_PEERCRED principal does not match enrolled certificate peer",
        ),
      )
    }
    if bytes_to_hex(body.session_id) != cert.session_id_hex {
      return conn.encode_error_frame(
        Some(req_frame.request_id),
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "SESSION_ID_MISMATCH",
          "request session_id does not match enrolled leaf",
        ),
      )
    }
    match verify_signed_envelope(DOMAIN_REQUEST_V1, env, cert.public_key) {
      Ok(_) => ()
      Err(d) => return conn.encode_error_frame(Some(req_frame.request_id), d)
    }
    match self.load_session(cert.session_id_hex) {
      Some(sess) =>
        if sess.launch_id != cert.launch_id {
          return conn.encode_error_frame(
            Some(req_frame.request_id),
            make_denial(
              @contracts.DenialCode::AuthorizationDenied,
              "LAUNCH_MISMATCH",
              "enrolled session launch identity does not match certificate binding",
            ),
          )
        }
      None =>
        return conn.encode_error_frame(
          Some(req_frame.request_id),
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "SESSION_UNKNOWN",
            "session not registered",
          ),
        )
    }
    cert.launch_id
  }
  let outcome = self.execute_request({
    connection_id: conn.connection_id,
    peer: conn.peer,
    profile_id: conn.negotiated_profile,
    launch_id: effective_launch_id,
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

// ============================================================================
// Isolated Daemon Unix-Socket Serve Entry Points (`RB-01`, `DMT-031`)
// ============================================================================

///|
/// Step 1 of isolated daemon Unix-socket serving (`RB-01`, `DMT-031`):
/// Authenticate OS peer via kernel `SO_PEERCRED`, read bounded `WireHello`,
/// negotiate `v1`/`v2` & max frame, register a single-use profile-bound challenge,
/// and write `WireHelloOk` (or redacted `WireErrorFrame` on failure).
pub fn DreamscapeService::negotiate_unix_connection(
  self : DreamscapeService,
  client_fd : Int,
  io_timeout_ms : Int,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  server_max_frame? : Int = @contracts.MAX_WIRE_FRAME_BYTES,
) -> Result[WireConnection, ServiceDenial] {
  let peer = match unix_peercred(client_fd) {
    Ok(p) => p
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "PEERCRED_UNAVAILABLE",
          e,
        ),
      )
  }
  let rand_conn = match os_random_bytes(16) {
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
  let conn_id = "unix:" + bytes_to_hex(rand_conn)
  let conn = WireConnection::new(conn_id, peer, server_max_frame)

  let hello_payload = match
    socket_recv_frame(client_fd, conn.server_max_frame, io_timeout_ms) {
    Ok(p) => p
    Err(d) => return Err(d)
  }
  let hello_framed = match encode_wire_frame(hello_payload, conn.server_max_frame) {
    Ok(f) => f
    Err(d) => return Err(d)
  }
  let challenge_bytes = match os_random_bytes(32) {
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
  let hello_ok_framed = match
    conn.negotiate_hello_frame(hello_framed, challenge_bytes, self.boot_id) {
    Ok(ok_f) => ok_f
    Err(d) => {
      match conn.encode_error_frame(None, d) {
        Ok(ef) =>
          match decode_wire_frame(ef, conn.server_max_frame) {
            Ok(ep) => {
              let _ = socket_send_frame(client_fd, ep, conn.server_max_frame)
            }
            Err(_) => ()
          }
        Err(_) => ()
      }
      return Err(d)
    }
  }
  match
    self.challenges.register_bound(
      challenge_bytes,
      peer,
      self.instance_id,
      self.boot_id,
      conn_id,
      conn.negotiated_profile,
      now_utc_s,
      now_mono_ms,
      MAX_CHALLENGE_TTL_S,
    ) {
    Ok(_) => ()
    Err(d) => return Err(d)
  }
  let hello_ok_payload = match
    decode_wire_frame(hello_ok_framed, conn.negotiated_max_frame) {
    Ok(p) => p
    Err(d) => {
      let _ = self.challenges.fence_connection(conn_id)
      return Err(d)
    }
  }
  match socket_send_frame(client_fd, hello_ok_payload, conn.negotiated_max_frame) {
    Ok(_) => Ok(conn)
    Err(d) => {
      let _ = self.challenges.fence_connection(conn_id)
      Err(d)
    }
  }
}

///|
/// Step 2 of isolated daemon Unix-socket serving (`RB-01`, `DMT-031`):
/// Receive one bounded negotiated command frame on `client_fd`, dispatch via
/// `dispatch_wire_request_frame`, write the version-matched reply, and fence
/// connection challenges on completion.
pub fn DreamscapeService::dispatch_unix_command(
  self : DreamscapeService,
  client_fd : Int,
  conn : WireConnection,
  io_timeout_ms : Int,
  launch_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
) -> Result[PeerCredentials, ServiceDenial] {
  let cmd_payload = match
    socket_recv_frame(client_fd, conn.negotiated_max_frame, io_timeout_ms) {
    Ok(p) => p
    Err(d) => {
      let _ = self.challenges.fence_connection(conn.connection_id)
      return Err(d)
    }
  }
  let cmd_framed = match encode_wire_frame(cmd_payload, conn.negotiated_max_frame) {
    Ok(f) => f
    Err(d) => {
      let _ = self.challenges.fence_connection(conn.connection_id)
      return Err(d)
    }
  }
  let reply_framed = match
    self.dispatch_wire_request_frame(
      conn,
      cmd_framed,
      launch_id,
      None,
      now_utc_s,
      now_mono_ms,
    ) {
    Ok(rf) => rf
    Err(d) => {
      let _ = self.challenges.fence_connection(conn.connection_id)
      return Err(d)
    }
  }
  let reply_payload = match
    decode_wire_frame(reply_framed, conn.negotiated_max_frame) {
    Ok(p) => p
    Err(d) => {
      let _ = self.challenges.fence_connection(conn.connection_id)
      return Err(d)
    }
  }
  let send_res = socket_send_frame(
    client_fd,
    reply_payload,
    conn.negotiated_max_frame,
  )
  let _ = self.challenges.fence_connection(conn.connection_id)
  match send_res {
    Ok(_) => Ok(conn.peer)
    Err(d) => Err(d)
  }
}

///|
/// Serve one accepted Linux `AF_UNIX` client fd end-to-end (`RB-01`, `DMT-031`).
pub fn DreamscapeService::serve_single_unix_connection(
  self : DreamscapeService,
  client_fd : Int,
  io_timeout_ms : Int,
  launch_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  server_max_frame? : Int = @contracts.MAX_WIRE_FRAME_BYTES,
) -> Result[PeerCredentials, ServiceDenial] {
  let conn = match
    self.negotiate_unix_connection(
      client_fd,
      io_timeout_ms,
      now_utc_s,
      now_mono_ms,
      server_max_frame~,
    ) {
    Ok(c) => c
    Err(d) => return Err(d)
  }
  self.dispatch_unix_command(
    client_fd,
    conn,
    io_timeout_ms,
    launch_id,
    now_utc_s,
    now_mono_ms,
  )
}

///|
/// Accept ONE client connection on a listening Linux `AF_UNIX` socket fd and
/// execute `serve_single_unix_connection`, closing the accepted client fd cleanly (`RB-01`).
pub fn DreamscapeService::accept_and_dispatch_once(
  self : DreamscapeService,
  listener_fd : Int,
  accept_timeout_ms : Int,
  io_timeout_ms : Int,
  launch_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  server_max_frame? : Int = @contracts.MAX_WIRE_FRAME_BYTES,
) -> Result[PeerCredentials, ServiceDenial] {
  let client_fd = match unix_accept(listener_fd, accept_timeout_ms) {
    Ok(fd) => fd
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "UNIX_ACCEPT_FAILED",
          e,
        ),
      )
  }
  let res = self.serve_single_unix_connection(
    client_fd,
    io_timeout_ms,
    launch_id,
    now_utc_s,
    now_mono_ms,
    server_max_frame~,
  )
  unix_close(client_fd)
  res
}
