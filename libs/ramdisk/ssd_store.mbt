///|
/// Durable Local-SSD SQLite Authority, Workspace Isolation, Bounded Memory
/// Reservations, and Atomic RAM Projection Coordinator (`SRC-011`–`SRC-014`).

///|
pub const MIN_SQLITE_VERSION_NUM : Int = 3035000

///|
pub const AUTHORITY_SCHEMA_VERSION : Int = 1

// ============================================================================
// Private `ssd_` Utility Helpers
// ============================================================================

///|
fn ssd_min_i64(a : Int64, b : Int64) -> Int64 {
  if a < b { a } else { b }
}

///|
fn ssd_has_null_byte(s : String) -> Bool {
  for c in s.to_array() {
    if c == '\u0000' {
      return true
    }
  }
  false
}

///|
fn ssd_is_valid_workspace_id(ws : String) -> Bool {
  if ws.length() == 0 || ssd_has_null_byte(ws) {
    return false
  }
  for part in ws.split("/") {
    let seg = part.to_owned()
    if seg == ".." || seg == "." {
      return false
    }
  }
  true
}

///|
fn ssd_append_len_field(sb : StringBuilder, val : String) -> Unit {
  let utf8_len = str_to_utf8(val).length()
  sb.write_string(utf8_len.to_string())
  sb.write_char(':')
  sb.write_string(val)
  sb.write_char('|')
}

///|
fn ssd_compute_content_digest(
  record_id : String,
  tier : ContextTier,
  revision : Int64,
  superseded_by : String?,
  trust_class : TrustClass,
  title : String,
  body : String,
) -> String {
  let sb = StringBuilder()
  sb.write_string("ds-content-v1|")
  ssd_append_len_field(sb, record_id)
  ssd_append_len_field(sb, tier.to_int().to_string())
  ssd_append_len_field(sb, revision.to_string())
  match superseded_by {
    Some(s) => {
      sb.write_string("1:")
      ssd_append_len_field(sb, s)
    }
    None => sb.write_string("0:|")
  }
  ssd_append_len_field(sb, trust_class.label())
  ssd_append_len_field(sb, title)
  ssd_append_len_field(sb, body)
  sha256_hex(sb.to_string())
}

///|
fn ssd_compute_payload_digest(
  workspace_id : String,
  record : AuthorityRecordInput,
  content_digest : String,
) -> String {
  let sb = StringBuilder()
  sb.write_string("ds-op-payload-v1|")
  ssd_append_len_field(sb, workspace_id)
  ssd_append_len_field(sb, record.record_id)
  ssd_append_len_field(sb, record.tier.to_int().to_string())
  ssd_append_len_field(sb, record.revision.to_string())
  match record.superseded_by {
    Some(s) => {
      sb.write_string("1:")
      ssd_append_len_field(sb, s)
    }
    None => sb.write_string("0:|")
  }
  ssd_append_len_field(sb, record.trust_class.label())
  ssd_append_len_field(sb, record.title)
  ssd_append_len_field(sb, record.body)
  ssd_append_len_field(sb, content_digest)
  sha256_hex(sb.to_string())
}

///|
fn ssd_tier_from_int(v : Int64) -> Result[ContextTier, DreamscapeError] {
  if v == 0L {
    Ok(Tier0Authority)
  } else if v == 1L {
    Ok(Tier1Workflow)
  } else if v == 2L {
    Ok(Tier2Compaction)
  } else if v == 3L {
    Ok(Tier3Evidence)
  } else {
    Err(CorruptStorage("invalid context tier value in sqlite: \{v}"))
  }
}

///|
fn ssd_trust_class_from_label(s : String) -> Result[TrustClass, DreamscapeError] {
  if s == "owner_authenticated" {
    Ok(OwnerAuthenticated)
  } else if s == "verified_receipt" {
    Ok(VerifiedReceipt)
  } else if s == "system_checkpoint" {
    Ok(SystemCheckpoint)
  } else if s == "untrusted_evidence" {
    Ok(UntrustedEvidence)
  } else if s == "quarantined" {
    Ok(Quarantined)
  } else {
    Err(CorruptStorage("invalid trust_class value in sqlite: " + s))
  }
}

///|
fn ssd_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char((code + 32).unsafe_to_char())
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn ssd_has_sqlite_magic(path : String) -> Result[Bool, DreamscapeError] {
  let sz = file_size(path)
  if sz < 0L {
    return Err(StorageError("cannot stat sqlite file: " + path))
  }
  if sz < 100L {
    return Ok(false)
  }
  let pb = str_to_utf8(path)
  let buf : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  let n = ffi_ds_read_file(pb, pb.length(), buf, 16)
  if n < 16 {
    return Ok(false)
  }
  let expected = str_to_utf8("SQLite format 3")
  for i = 0; i < 15; i = i + 1 {
    if buf[i] != expected[i] {
      return Ok(false)
    }
  }
  Ok(buf[15] == b'\x00')
}

///|
fn ssd_query_pragma_text(db : SqlDb, pragma_sql : String) -> Result[String, DreamscapeError] {
  match db.prepare(pragma_sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(st.col_text(0))
      } else {
        Err(StorageError("pragma query returned no row (\{rc}): " + db.errmsg()))
      }
    }
  }
}

///|
fn ssd_query_pragma_int64(db : SqlDb, pragma_sql : String) -> Result[Int64, DreamscapeError] {
  match db.prepare(pragma_sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(st.col_int64(0))
      } else {
        Err(StorageError("pragma int query returned no row (\{rc}): " + db.errmsg()))
      }
    }
  }
}

///|
fn ssd_run_integrity_check_on_sql(db : SqlDb) -> Result[Unit, DreamscapeError] {
  match db.prepare("PRAGMA integrity_check;") {
    Err(e) => Err(CorruptStorage("integrity_check prepare failed: " + e.message()))
    Ok(st) => {
      defer st.finalize()
      let messages : Array[String] = []
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        messages.push(st.col_text(0))
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        return Err(
          CorruptStorage("integrity_check step failed (\{rc}): " + db.errmsg()),
        )
      }
      if messages.length() == 1 && ssd_ascii_lower(messages[0]) == "ok" {
        Ok(())
      } else {
        let sb = StringBuilder()
        for i = 0; i < messages.length(); i = i + 1 {
          if i > 0 {
            sb.write_string("; ")
          }
          sb.write_string(messages[i])
        }
        Err(CorruptStorage("sqlite integrity_check failed: " + sb.to_string()))
      }
    }
  }
}

///|
fn ssd_rollback_quietly(db : SqlDb) -> Unit {
  ignore(db.exec("ROLLBACK;"))
}

// ============================================================================
// SRC-011: Workspace Isolation & Trusted Registration
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceRegistration {
  workspace_id : String
  trusted_scope : String
  ssd_db_path : String
  ram_mirror_dir : String
  backup_dir : String
  registered_ms : Int64
  active : Bool
}

///|
pub struct WorkspaceRegistry {
  entries : Map[String, WorkspaceRegistration]
}

///|
pub fn WorkspaceRegistry::new() -> WorkspaceRegistry {
  { entries: Map([]) }
}

///|
pub fn WorkspaceRegistry::count(self : WorkspaceRegistry) -> Int {
  self.entries.length()
}

///|
pub fn WorkspaceRegistry::get(
  self : WorkspaceRegistry,
  workspace_id : String,
) -> WorkspaceRegistration? {
  self.entries.get(workspace_id)
}

///|
pub fn WorkspaceRegistry::register(
  self : WorkspaceRegistry,
  reg : WorkspaceRegistration,
) -> Result[Unit, DreamscapeError] {
  if !ssd_is_valid_workspace_id(reg.workspace_id) {
    return Err(WorkspaceScopeError("invalid workspace_id: " + reg.workspace_id))
  }
  if reg.trusted_scope.length() == 0 || ssd_has_null_byte(reg.trusted_scope) {
    return Err(WorkspaceScopeError("invalid trusted_scope for workspace " + reg.workspace_id))
  }
  if reg.ssd_db_path.length() == 0 || ssd_has_null_byte(reg.ssd_db_path) {
    return Err(WorkspaceScopeError("invalid ssd_db_path for workspace " + reg.workspace_id))
  }
  if self.entries.contains(reg.workspace_id) {
    return Err(
      WorkspaceScopeError("workspace already registered: " + reg.workspace_id),
    )
  }
  // Enforce private per-workspace SSD SQLite DB path isolation.
  if reg.ssd_db_path != ":memory:" {
    for other_id, other_reg in self.entries {
      if other_reg.ssd_db_path == reg.ssd_db_path {
        return Err(
          WorkspaceScopeError(
            "ssd_db_path '" +
              reg.ssd_db_path +
              "' already assigned to workspace '" +
              other_id +
              "'",
          ),
        )
      }
    }
  }
  self.entries.set(reg.workspace_id, reg)
  Ok(())
}

///|
pub fn WorkspaceRegistry::deactivate(
  self : WorkspaceRegistry,
  workspace_id : String,
) -> Result[Unit, DreamscapeError] {
  match self.entries.get(workspace_id) {
    None => Err(WorkspaceScopeError("unregistered workspace: " + workspace_id))
    Some(reg) => {
      self.entries.set(workspace_id, { ..reg, active: false })
      Ok(())
    }
  }
}

///|
pub fn WorkspaceRegistry::resolve(
  self : WorkspaceRegistry,
  workspace_id : String,
  trusted_scope : String,
) -> Result[WorkspaceRegistration, DreamscapeError] {
  if !ssd_is_valid_workspace_id(workspace_id) {
    return Err(WorkspaceScopeError("invalid workspace_id: " + workspace_id))
  }
  match self.entries.get(workspace_id) {
    None =>
      Err(
        WorkspaceScopeError(
          "unregistered workspace '" + workspace_id + "' rejected before database access",
        ),
      )
    Some(reg) => {
      if !reg.active {
        return Err(
          WorkspaceScopeError(
            "inactive workspace registration '" + workspace_id + "'",
          ),
        )
      }
      if !constant_time_eq_str(reg.trusted_scope, trusted_scope) {
        return Err(
          WorkspaceScopeError(
            "trusted scope mismatch for workspace '" + workspace_id + "'",
          ),
        )
      }
      Ok(reg)
    }
  }
}

///|
pub fn WorkspaceRegistry::verify_access(
  self : WorkspaceRegistry,
  workspace_id : String,
  trusted_scope : String,
  expected_db_path? : String = "",
) -> Result[WorkspaceRegistration, DreamscapeError] {
  match self.resolve(workspace_id, trusted_scope) {
    Err(e) => Err(e)
    Ok(reg) => {
      if expected_db_path.length() > 0 && reg.ssd_db_path != expected_db_path {
        return Err(
          WorkspaceScopeError(
            "database path mismatch for workspace '" + workspace_id + "'",
          ),
        )
      }
      Ok(reg)
    }
  }
}

///|
pub fn WorkspaceRegistry::open_authority_db(
  self : WorkspaceRegistry,
  workspace_id : String,
  trusted_scope : String,
  owner_verifier_key? : String = "",
) -> Result[AuthorityDb, DreamscapeError] {
  match self.resolve(workspace_id, trusted_scope) {
    Err(e) => Err(e)
    Ok(reg) =>
      AuthorityDb::open(
        reg.workspace_id,
        reg.trusted_scope,
        reg.ssd_db_path,
        owner_verifier_key~,
      )
  }
}

///|
pub fn WorkspaceRegistry::authorized_read_snapshot(
  self : WorkspaceRegistry,
  db : AuthorityDb,
  workspace_id : String,
  trusted_scope : String,
) -> Result[AuthoritySnapshot, DreamscapeError] {
  match self.verify_access(workspace_id, trusted_scope, expected_db_path=db.db_path) {
    Err(e) => Err(e)
    Ok(reg) => {
      if db.workspace_id != reg.workspace_id ||
        !constant_time_eq_str(db.trusted_scope, reg.trusted_scope) {
        return Err(
          WorkspaceScopeError(
            "authority db handle bound to workspace '" +
              db.workspace_id +
              "', not '" +
              workspace_id +
              "'",
          ),
        )
      }
      db.read_snapshot(workspace_id)
    }
  }
}

///|
/// Explicit caller provenance & cryptographic HMAC owner authentication proof
/// enforced at the `AuthorityDb::commit_authority_mutation` storage boundary (`Sol H3`).
#derive(Eq, Debug)
pub(all) enum AuthorityMutationCaller {
  UnauthenticatedCaller
  SystemWorkflowCaller(String)
  OwnerAuthenticatedCaller(PinOwnerAuth, String)
}

///|
fn ssd_owner_caller_mac_hex(
  verifier_key : String,
  auth : PinOwnerAuth,
  workspace_id : String,
  op_id : String,
  record : AuthorityRecordInput,
) -> String {
  let content_digest = ssd_compute_content_digest(
    record.record_id,
    record.tier,
    record.revision,
    record.superseded_by,
    record.trust_class,
    record.title,
    record.body,
  )
  let payload_digest = ssd_compute_payload_digest(
    workspace_id,
    record,
    content_digest,
  )
  let sb = StringBuilder()
  sb.write_string("dreamscape-owner-mutation-v2|")
  ssd_append_len_field(sb, workspace_id)
  ssd_append_len_field(sb, op_id)
  ssd_append_len_field(sb, record.record_id)
  ssd_append_len_field(sb, record.tier.to_int().to_string())
  ssd_append_len_field(sb, record.revision.to_string())
  ssd_append_len_field(sb, record.trust_class.label())
  ssd_append_len_field(sb, payload_digest)
  ssd_append_len_field(sb, auth.owner_id)
  ssd_append_len_field(sb, auth.auth_method)
  hmac_sha256_hex(verifier_key, sb.to_string())
}

///|
/// Signs an authorized `OwnerAuthenticatedCaller` token bound cryptographically via
/// HMAC-SHA256 to `(verifier_key, workspace_id, op_id, record_id, payload, auth)` (`Sol H3`).
pub fn sign_owner_caller(
  verifier_key : String,
  auth : PinOwnerAuth,
  workspace_id : String,
  op_id : String,
  record : AuthorityRecordInput,
) -> Result[AuthorityMutationCaller, DreamscapeError] {
  if verifier_key.length() < 16 || ssd_has_null_byte(verifier_key) {
    return Err(
      AuthorizationDenied(
        "owner verifier key must be at least 16 bytes without NUL",
      ),
    )
  }
  if !auth.is_valid() ||
    ssd_has_null_byte(auth.owner_id) ||
    ssd_has_null_byte(auth.auth_method) {
    return Err(
      AuthorizationDenied("invalid PinOwnerAuth for cryptographic owner signing"),
    )
  }
  if workspace_id.length() == 0 ||
    op_id.length() == 0 ||
    record.record_id.length() == 0 {
    return Err(
      InvalidInput("workspace_id, op_id, and record_id must be non-empty"),
    )
  }
  let mac_hex = ssd_owner_caller_mac_hex(
    verifier_key,
    auth,
    workspace_id,
    op_id,
    record,
  )
  Ok(OwnerAuthenticatedCaller(auth, mac_hex))
}

///|
/// Verifies an `AuthorityMutationCaller` cryptographically against `verifier_key`
/// bound to `(workspace_id, op_id, record)` in constant time (`Sol H3`).
/// Rejects self-asserted tokens, wrong keys, mismatched workspaces/op_ids/records,
/// and unconfigured keys.
pub fn AuthorityMutationCaller::verify_owner_proof(
  self : AuthorityMutationCaller,
  verifier_key : String,
  workspace_id : String,
  op_id : String,
  record : AuthorityRecordInput,
) -> Bool {
  if verifier_key.length() < 16 || ssd_has_null_byte(verifier_key) {
    return false
  }
  match self {
    OwnerAuthenticatedCaller(auth, mac_hex) => {
      if !auth.is_valid() ||
        ssd_has_null_byte(auth.owner_id) ||
        ssd_has_null_byte(auth.auth_method) ||
        mac_hex.length() != 64 ||
        ssd_has_null_byte(mac_hex) {
        return false
      }
      let expected = ssd_owner_caller_mac_hex(
        verifier_key,
        auth,
        workspace_id,
        op_id,
        record,
      )
      constant_time_eq_str(mac_hex, expected)
    }
    _ => false
  }
}

///|
pub fn WorkspaceRegistry::authorized_commit(
  self : WorkspaceRegistry,
  db : AuthorityDb,
  workspace_id : String,
  trusted_scope : String,
  op_id : String,
  expected_generation : Int64,
  record : AuthorityRecordInput,
  caller? : AuthorityMutationCaller = UnauthenticatedCaller,
) -> Result[CommitReceipt, DreamscapeError] {
  match self.verify_access(workspace_id, trusted_scope, expected_db_path=db.db_path) {
    Err(e) => Err(e)
    Ok(reg) => {
      if db.workspace_id != reg.workspace_id ||
        !constant_time_eq_str(db.trusted_scope, reg.trusted_scope) {
        return Err(
          WorkspaceScopeError(
            "authority db handle bound to workspace '" +
              db.workspace_id +
              "', not '" +
              workspace_id +
              "'",
          ),
        )
      }
      db.commit_authority_mutation(
        workspace_id,
        op_id,
        expected_generation,
        record,
        caller~,
      )
    }
  }
}

// ============================================================================
// SRC-012: Bounded Context Memory & Pressure Contraction
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum MemoryReservationKind {
  DbFile
  WalFile
  ShmFile
  CandidateMirrorBuild
  ActiveReader
  TransientBuffer
  DerivedTier3Cache
  DerivedTier2Cache
}

///|
pub fn MemoryReservationKind::label(self : MemoryReservationKind) -> String {
  match self {
    DbFile => "db_file"
    WalFile => "wal_file"
    ShmFile => "shm_file"
    CandidateMirrorBuild => "candidate_mirror_build"
    ActiveReader => "active_reader"
    TransientBuffer => "transient_buffer"
    DerivedTier3Cache => "derived_tier3_cache"
    DerivedTier2Cache => "derived_tier2_cache"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MemoryReservation {
  reservation_id : String
  workspace_id : String
  kind : MemoryReservationKind
  tier : ContextTier
  bytes : Int64
  pinned_ssd_backed : Bool
  generation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct DerivedMemoryCaps {
  aggregate_cap : Int64
  per_workspace_cap : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ContractionReport {
  previous_aggregate_cap : Int64
  new_aggregate_cap : Int64
  new_per_workspace_cap : Int64
  bytes_freed : Int64
  remaining_reserved : Int64
  dropped_reservation_ids : Array[String]
  dropped_tier3_bytes : Int64
  ssd_authority_intact : Bool
}

///|
/// Derives SRC-012 ceilings:
/// `aggregate_cap = min(512 MiB, mem_total / 128, mount_cap / 32)`
/// `per_workspace_cap = min(64 MiB, aggregate_cap)`
pub fn derive_context_memory_caps(
  mem_total : Int64,
  mount_cap : Int64,
) -> DerivedMemoryCaps {
  if mem_total <= 0L || mount_cap <= 0L {
    return { aggregate_cap: 0L, per_workspace_cap: 0L }
  }
  let mem_share = mem_total / 128L
  let mount_share = mount_cap / 32L
  let agg = ssd_min_i64(
    DEFAULT_CONTEXT_RAM_CAP_BYTES,
    ssd_min_i64(mem_share, mount_share),
  )
  let per_ws = ssd_min_i64(DEFAULT_WORKSPACE_RAM_CAP_BYTES, agg)
  { aggregate_cap: agg, per_workspace_cap: per_ws }
}

///|
pub struct ContextMemoryBudgetManager {
  mem_total : Int64
  mount_cap : Int64
  derived_aggregate_ceiling : Int64
  mut aggregate_cap : Int64
  mut per_workspace_cap : Int64
  mut total_reserved : Int64
  workspace_reserved : Map[String, Int64]
  reservations : Map[String, MemoryReservation]
  reservation_order : Array[String]
}

///|
pub fn ContextMemoryBudgetManager::new(
  mem_total : Int64,
  mount_cap : Int64,
) -> ContextMemoryBudgetManager {
  let caps = derive_context_memory_caps(mem_total, mount_cap)
  {
    mem_total,
    mount_cap,
    derived_aggregate_ceiling: caps.aggregate_cap,
    aggregate_cap: caps.aggregate_cap,
    per_workspace_cap: caps.per_workspace_cap,
    total_reserved: 0L,
    workspace_reserved: Map([]),
    reservations: Map([]),
    reservation_order: [],
  }
}

///|
pub fn ContextMemoryBudgetManager::aggregate_cap(
  self : ContextMemoryBudgetManager,
) -> Int64 {
  self.aggregate_cap
}

///|
pub fn ContextMemoryBudgetManager::per_workspace_cap(
  self : ContextMemoryBudgetManager,
) -> Int64 {
  self.per_workspace_cap
}

///|
pub fn ContextMemoryBudgetManager::total_reserved(
  self : ContextMemoryBudgetManager,
) -> Int64 {
  self.total_reserved
}

///|
pub fn ContextMemoryBudgetManager::workspace_reserved_bytes(
  self : ContextMemoryBudgetManager,
  workspace_id : String,
) -> Int64 {
  match self.workspace_reserved.get(workspace_id) {
    Some(v) => v
    None => 0L
  }
}

///|
pub fn ContextMemoryBudgetManager::reservation_count(
  self : ContextMemoryBudgetManager,
) -> Int {
  self.reservations.length()
}

///|
pub fn ContextMemoryBudgetManager::get_reservation(
  self : ContextMemoryBudgetManager,
  reservation_id : String,
) -> MemoryReservation? {
  self.reservations.get(reservation_id)
}

///|
pub fn ContextMemoryBudgetManager::list_reservations(
  self : ContextMemoryBudgetManager,
  workspace_id? : String = "",
) -> Array[MemoryReservation] {
  let out : Array[MemoryReservation] = []
  for id in self.reservation_order {
    match self.reservations.get(id) {
      Some(res) =>
        if workspace_id.length() == 0 || res.workspace_id == workspace_id {
          out.push(res)
        }
      None => ()
    }
  }
  out
}

///|
pub fn ContextMemoryBudgetManager::reserved_bytes_by_kind(
  self : ContextMemoryBudgetManager,
  kind : MemoryReservationKind,
  workspace_id? : String = "",
) -> Int64 {
  let mut sum = 0L
  for id in self.reservation_order {
    match self.reservations.get(id) {
      Some(res) =>
        if res.kind == kind &&
          (workspace_id.length() == 0 || res.workspace_id == workspace_id) {
          sum = sum + res.bytes
        }
      None => ()
    }
  }
  sum
}

///|
pub fn ContextMemoryBudgetManager::reserve(
  self : ContextMemoryBudgetManager,
  reservation_id : String,
  workspace_id : String,
  kind : MemoryReservationKind,
  bytes : Int64,
  available_bytes : Int64,
  gpu_reserve_bytes : Int64,
  tier? : ContextTier = Tier3Evidence,
  pinned_ssd_backed? : Bool = false,
  generation? : Int64 = 0L,
) -> Result[MemoryReservation, DreamscapeError] {
  if reservation_id.length() == 0 {
    return Err(InvalidInput("reservation_id must not be empty"))
  }
  if self.reservations.contains(reservation_id) {
    return Err(InvalidInput("duplicate reservation_id: " + reservation_id))
  }
  if !ssd_is_valid_workspace_id(workspace_id) {
    return Err(WorkspaceScopeError("invalid workspace_id for reservation: " + workspace_id))
  }
  if bytes < 0L {
    return Err(InvalidInput("reservation bytes must be non-negative"))
  }

  let (agg_admitted, next_total) = @proofs.admit_memory_growth(
    available_bytes,
    gpu_reserve_bytes,
    self.aggregate_cap,
    self.total_reserved,
    bytes,
  )
  if !agg_admitted {
    return Err(
      CapacityExceeded(
        "aggregate context memory cap exceeded: used=\{self.total_reserved}, requested=\{bytes}, cap=\{self.aggregate_cap}, available=\{available_bytes}, reserve=\{gpu_reserve_bytes}",
      ),
    )
  }

  let ws_used = self.workspace_reserved_bytes(workspace_id)
  let (ws_admitted, next_ws) = @proofs.admit_memory_growth(
    available_bytes,
    gpu_reserve_bytes,
    self.per_workspace_cap,
    ws_used,
    bytes,
  )
  if !ws_admitted {
    return Err(
      CapacityExceeded(
        "per-workspace context memory cap exceeded for '" +
          workspace_id +
          "': used=\{ws_used}, requested=\{bytes}, cap=\{self.per_workspace_cap}",
      ),
    )
  }

  let res : MemoryReservation = {
    reservation_id,
    workspace_id,
    kind,
    tier,
    bytes,
    pinned_ssd_backed,
    generation,
  }
  self.reservations.set(reservation_id, res)
  self.reservation_order.push(reservation_id)
  self.total_reserved = next_total
  self.workspace_reserved.set(workspace_id, next_ws)
  Ok(res)
}

///|
pub fn ContextMemoryBudgetManager::release(
  self : ContextMemoryBudgetManager,
  reservation_id : String,
) -> Result[Int64, DreamscapeError] {
  match self.reservations.get(reservation_id) {
    None => Err(InvalidInput("unknown reservation_id: " + reservation_id))
    Some(res) => {
      self.reservations.remove(reservation_id)
      let next_total = if self.total_reserved >= res.bytes {
        self.total_reserved - res.bytes
      } else {
        0L
      }
      self.total_reserved = next_total
      let ws_used = self.workspace_reserved_bytes(res.workspace_id)
      let next_ws = if ws_used >= res.bytes { ws_used - res.bytes } else { 0L }
      if next_ws == 0L {
        self.workspace_reserved.remove(res.workspace_id)
      } else {
        self.workspace_reserved.set(res.workspace_id, next_ws)
      }
      let next_order : Array[String] = []
      for id in self.reservation_order {
        if id != reservation_id {
          next_order.push(id)
        }
      }
      self.reservation_order.clear()
      for id in next_order {
        self.reservation_order.push(id)
      }
      Ok(res.bytes)
    }
  }
}

///|
fn ssd_eviction_priority(res : MemoryReservation) -> Int {
  // Tier 0 authority or explicitly pinned records are NEVER automatically evicted.
  let protected_flag = if res.tier == Tier0Authority || res.pinned_ssd_backed {
    1
  } else {
    0
  }
  if !@proofs.automatic_eviction_eligible(res.tier.to_int(), protected_flag, 1) {
    return 999
  }
  match res.kind {
    DerivedTier3Cache => 1
    DerivedTier2Cache => 2
    CandidateMirrorBuild => 3
    TransientBuffer => 4
    WalFile => 5
    ShmFile => 6
    DbFile => 7
    ActiveReader => 8
  }
}

///|
fn ssd_any_workspace_over_cap(mgr : ContextMemoryBudgetManager) -> Bool {
  for _, used in mgr.workspace_reserved {
    if used > mgr.per_workspace_cap {
      return true
    }
  }
  false
}

///|
/// Lowers volatile capacity under memory pressure, dropping derived Tier 3
/// caches first and preserving authoritative SSD-backed Tier 0 records.
pub fn ContextMemoryBudgetManager::contract_pressure(
  self : ContextMemoryBudgetManager,
  new_aggregate_cap : Int64,
) -> Result[ContractionReport, DreamscapeError] {
  if new_aggregate_cap < 0L {
    return Err(InvalidInput("new_aggregate_cap must be non-negative"))
  }
  let prev_cap = self.aggregate_cap
  let target_agg = ssd_min_i64(new_aggregate_cap, self.derived_aggregate_ceiling)
  let target_ws = ssd_min_i64(DEFAULT_WORKSPACE_RAM_CAP_BYTES, target_agg)
  self.aggregate_cap = target_agg
  self.per_workspace_cap = target_ws

  let dropped_ids : Array[String] = []
  let mut freed_total = 0L
  let mut dropped_tier3_bytes = 0L

  let mut keep_going = true
  while keep_going &&
    (self.total_reserved > self.aggregate_cap || ssd_any_workspace_over_cap(self)) {
    let agg_over = self.total_reserved > self.aggregate_cap
    let mut best_id = ""
    let mut best_prio = 999
    for id in self.reservation_order {
      match self.reservations.get(id) {
        None => ()
        Some(res) => {
          let ws_over = self.workspace_reserved_bytes(res.workspace_id) >
            self.per_workspace_cap
          if agg_over || ws_over {
            let prio = ssd_eviction_priority(res)
            if prio < best_prio {
              best_prio = prio
              best_id = id
            }
          }
        }
      }
    }
    if best_prio >= 999 || best_id.length() == 0 {
      keep_going = false
    } else {
      let is_tier3 = match self.reservations.get(best_id) {
        Some(r) => r.kind == DerivedTier3Cache || r.tier == Tier3Evidence
        None => false
      }
      match self.release(best_id) {
        Ok(b) => {
          freed_total = freed_total + b
          if is_tier3 {
            dropped_tier3_bytes = dropped_tier3_bytes + b
          }
          dropped_ids.push(best_id)
        }
        Err(_) => keep_going = false
      }
    }
  }

  Ok({
    previous_aggregate_cap: prev_cap,
    new_aggregate_cap: self.aggregate_cap,
    new_per_workspace_cap: self.per_workspace_cap,
    bytes_freed: freed_total,
    remaining_reserved: self.total_reserved,
    dropped_reservation_ids: dropped_ids,
    dropped_tier3_bytes,
    ssd_authority_intact: true,
  })
}

// ============================================================================
// SRC-013: Durable Local-SSD SQLite Authority Store
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceMeta {
  workspace_id : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  updated_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct AuthorityRecordInput {
  record_id : String
  tier : ContextTier
  revision : Int64
  superseded_by : String?
  trust_class : TrustClass
  title : String
  body : String
}

///|
#derive(Eq, Debug)
pub(all) struct AuthorityRecord {
  workspace_id : String
  record_id : String
  tier : ContextTier
  revision : Int64
  superseded_by : String?
  trust_class : TrustClass
  title : String
  body : String
  content_digest : String
  created_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct CommitReceipt {
  workspace_id : String
  op_id : String
  payload_digest : String
  result_generation : Int64
  authority_view_rev : Int64
  committed_ms : Int64
  replayed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AuthoritySnapshot {
  workspace_id : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  records : Array[AuthorityRecord]
  origin : StorageOrigin
}

///|
pub struct AuthorityDb {
  workspace_id : String
  trusted_scope : String
  db_path : String
  db : SqlDb
  owner_verifier_key : String
  owner_key_fingerprint : String
  mut fenced : Bool
  mut fence_reason : String
}

///|
fn ssd_owner_key_fingerprint(owner_verifier_key : String) -> String {
  sha256_hex("dreamscape.owner_key_fp.v1|" + owner_verifier_key)
}

///|
fn ssd_is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for c in s.to_array() {
    if !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) {
      return false
    }
  }
  true
}

///|
/// Explicit sentinel stored in `op_receipts.result_authority_view_rev` when
/// migrating legacy receipts whose exact historical `authority_view_rev`
/// cannot be reconstructed unambiguously (distinguished from real rev `0`).
pub const LEGACY_UNKNOWN_AUTHORITY_VIEW_REV : Int64 = -1L

///|
fn ssd_str_contains_sub(haystack : String, needle : String) -> Bool {
  let hc = haystack.to_array()
  let nc = needle.to_array()
  if nc.length() == 0 {
    return true
  }
  if nc.length() > hc.length() {
    return false
  }
  for i = 0; i <= hc.length() - nc.length(); i = i + 1 {
    let mut ok = true
    for j = 0; j < nc.length(); j = j + 1 {
      if hc[i + j] != nc[j] {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
/// One-time idempotent repair for Confirm1-migrated databases whose
/// `op_receipts.result_authority_view_rev` column already exists but contains
/// fabricated `0` values for receipts where `result_generation >= 1` and
/// `workspace_meta.authority_view_rev > 0` (`Sol M3`).
/// Rewrites ambiguous `0` rows to `LEGACY_UNKNOWN_AUTHORITY_VIEW_REV` (`-1L`),
/// upgrading any legacy `CHECK (result_authority_view_rev >= 0)` constraint to
/// `>= -1` atomically if present.
fn ssd_repair_confirm1_zero_view_revs(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let needs_repair : Bool = match
    db.prepare(
      (
        #|SELECT EXISTS (
        #|  SELECT 1 FROM op_receipts r
        #|  JOIN workspace_meta wm ON wm.workspace_id = r.workspace_id
        #|  WHERE r.result_authority_view_rev = 0
        #|    AND r.result_generation >= 1
        #|    AND wm.authority_view_rev > 0
        #|);
      ),
    ) {
    Err(e) => return Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        st.col_int64(0) != 0L
      } else {
        return Err(
          StorageError(
            "failed checking op_receipts for Confirm1 zero view_rev (\{rc}): " +
            db.errmsg(),
          ),
        )
      }
    }
  }
  if !needs_repair {
    return Ok(())
  }

  let table_ddl : String = match
    db.prepare(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'op_receipts';",
    ) {
    Err(e) => return Err(e)
    Ok(st) => {
      defer st.finalize()
      if st.step() == SQLITE_ROW {
        st.col_text(0)
      } else {
        ""
      }
    }
  }
  let has_zero_check = ssd_str_contains_sub(
    table_ddl,
    "result_authority_view_rev >= 0",
  )

  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let res : Result[Unit, DreamscapeError] = if has_zero_check {
    let rebuild_sql =
      #|CREATE TABLE op_receipts_r3_repaired (
      #|  workspace_id TEXT NOT NULL,
      #|  op_id TEXT NOT NULL,
      #|  payload_digest TEXT NOT NULL,
      #|  result_generation INTEGER NOT NULL CHECK (result_generation >= 1),
      #|  result_authority_view_rev INTEGER NOT NULL CHECK (result_authority_view_rev >= -1),
      #|  committed_ms INTEGER NOT NULL,
      #|  PRIMARY KEY (workspace_id, op_id),
      #|  FOREIGN KEY (workspace_id) REFERENCES workspace_meta(workspace_id)
      #|);
      #|INSERT INTO op_receipts_r3_repaired(workspace_id, op_id, payload_digest, result_generation, result_authority_view_rev, committed_ms)
      #|SELECT r.workspace_id, r.op_id, r.payload_digest, r.result_generation,
      #|  CASE
      #|    WHEN r.result_authority_view_rev = 0 AND r.result_generation >= 1
      #|         AND EXISTS (SELECT 1 FROM workspace_meta wm WHERE wm.workspace_id = r.workspace_id AND wm.authority_view_rev > 0)
      #|      THEN CASE
      #|        WHEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = r.workspace_id) =
      #|             (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = r.workspace_id)
      #|          THEN r.result_generation
      #|        WHEN r.result_generation = (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = r.workspace_id)
      #|          THEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = r.workspace_id)
      #|        ELSE -1
      #|      END
      #|    ELSE r.result_authority_view_rev
      #|  END,
      #|  r.committed_ms
      #|FROM op_receipts r;
      #|DROP TABLE op_receipts;
      #|ALTER TABLE op_receipts_r3_repaired RENAME TO op_receipts;
      #|CREATE INDEX IF NOT EXISTS idx_op_receipts_ws_gen
      #|  ON op_receipts(workspace_id, result_generation);
    db.exec(rebuild_sql)
  } else {
    db.exec(
      (
        #|UPDATE op_receipts
        #|SET result_authority_view_rev = CASE
        #|  WHEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id) =
        #|       (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|    THEN result_generation
        #|  WHEN result_generation = (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|    THEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|  ELSE -1
        #|END
        #|WHERE result_authority_view_rev = 0
        #|  AND result_generation >= 1
        #|  AND EXISTS (
        #|    SELECT 1 FROM workspace_meta wm
        #|    WHERE wm.workspace_id = op_receipts.workspace_id
        #|      AND wm.authority_view_rev > 0
        #|  );
      ),
    )
  }
  match res {
    Err(e) => {
      ssd_rollback_quietly(db)
      Err(e)
    }
    Ok(_) =>
      match db.exec("COMMIT;") {
        Err(e) => {
          ssd_rollback_quietly(db)
          Err(e)
        }
        Ok(_) => Ok(())
      }
  }
}

///|
fn ssd_ensure_op_receipts_view_rev_column(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let mut has_col = false
  let scan_res : Result[Unit, DreamscapeError] = match
    db.prepare("PRAGMA table_info(op_receipts);") {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        if st.col_text(1) == "result_authority_view_rev" {
          has_col = true
        }
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(StorageError("PRAGMA table_info(op_receipts) failed (\{rc}): " + db.errmsg()))
      } else {
        Ok(())
      }
    }
  }
  match scan_res {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !has_col {
    match
      db.exec(
        "ALTER TABLE op_receipts ADD COLUMN result_authority_view_rev INTEGER NOT NULL DEFAULT -1;",
      ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    // Accurately initialize legacy receipts where exact historical revision is
    // deterministically known from workspace_meta (view_rev == 0, view_rev == generation,
    // or the latest committed generation), and preserve explicit sentinel `-1`
    // (`LEGACY_UNKNOWN_AUTHORITY_VIEW_REV`) when ambiguous rather than fabricating `0`.
    return db.exec(
      (
        #|UPDATE op_receipts
        #|SET result_authority_view_rev = CASE
        #|  WHEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id) = 0
        #|    THEN 0
        #|  WHEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id) =
        #|       (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|    THEN result_generation
        #|  WHEN result_generation = (SELECT generation FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|    THEN (SELECT authority_view_rev FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id)
        #|  ELSE -1
        #|END
        #|WHERE result_authority_view_rev = -1
        #|  AND EXISTS (SELECT 1 FROM workspace_meta wm WHERE wm.workspace_id = op_receipts.workspace_id);
      ),
    )
  }
  ssd_repair_confirm1_zero_view_revs(db)
}

///|
fn ssd_ensure_workspace_meta_owner_key_fp_column(
  db : SqlDb,
) -> Result[Unit, DreamscapeError] {
  let mut has_col = false
  match db.prepare("PRAGMA table_info(workspace_meta);") {
    Err(e) => return Err(e)
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        if st.col_text(1) == "owner_key_fingerprint" {
          has_col = true
        }
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        return Err(
          StorageError(
            "failed to inspect workspace_meta columns (\{rc}): " + db.errmsg(),
          ),
        )
      }
    }
  }
  if !has_col {
    match
      db.exec(
        "ALTER TABLE workspace_meta ADD COLUMN owner_key_fingerprint TEXT NOT NULL DEFAULT '';",
      ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut need_trigger_update = true
  let inspect_res : Result[Unit, DreamscapeError] = match
    db.prepare(
      "SELECT sql FROM sqlite_master WHERE type = 'trigger' AND name = 'trg_workspace_meta_owner_key_fp_immutable';",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        let trig_sql = st.col_text(0)
        if trig_sql.contains(
            "WHEN NEW.owner_key_fingerprint <> OLD.owner_key_fingerprint",
          ) &&
          !trig_sql.contains("OLD.owner_key_fingerprint <> ''") {
          need_trigger_update = false
        }
        Ok(())
      } else if rc == SQLITE_DONE {
        Ok(())
      } else {
        Err(
          StorageError(
            "failed to inspect owner_key_fingerprint trigger (\{rc}): " +
              db.errmsg(),
          ),
        )
      }
    }
  }
  match inspect_res {
    Err(e) => {
      ignore(db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  if need_trigger_update {
    let replace_sql =
      #|DROP TRIGGER IF EXISTS trg_workspace_meta_owner_key_fp_immutable;
      #|CREATE TRIGGER IF NOT EXISTS trg_workspace_meta_owner_key_fp_immutable
      #|BEFORE UPDATE OF owner_key_fingerprint ON workspace_meta
      #|WHEN NEW.owner_key_fingerprint <> OLD.owner_key_fingerprint
      #|BEGIN
      #|  SELECT RAISE(ABORT, 'owner_key_fingerprint is immutable after creation');
      #|END;
    match db.exec(replace_sql) {
      Err(e) => {
        ignore(db.exec("ROLLBACK;"))
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  match db.exec("COMMIT;") {
    Err(e) => {
      ignore(db.exec("ROLLBACK;"))
      Err(e)
    }
    Ok(_) => Ok(())
  }
}

///|
fn ssd_init_schema(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let ddl =
    #|CREATE TABLE IF NOT EXISTS workspace_meta (
    #|  workspace_id TEXT PRIMARY KEY,
    #|  generation INTEGER NOT NULL CHECK (generation >= 0),
    #|  authority_view_rev INTEGER NOT NULL CHECK (authority_view_rev >= 0),
    #|  schema_version INTEGER NOT NULL CHECK (schema_version >= 1),
    #|  updated_ms INTEGER NOT NULL,
    #|  owner_key_fingerprint TEXT NOT NULL DEFAULT ''
    #|);
    #|CREATE TABLE IF NOT EXISTS op_receipts (
    #|  workspace_id TEXT NOT NULL,
    #|  op_id TEXT NOT NULL,
    #|  payload_digest TEXT NOT NULL,
    #|  result_generation INTEGER NOT NULL CHECK (result_generation >= 1),
    #|  result_authority_view_rev INTEGER NOT NULL CHECK (result_authority_view_rev >= -1),
    #|  committed_ms INTEGER NOT NULL,
    #|  PRIMARY KEY (workspace_id, op_id),
    #|  FOREIGN KEY (workspace_id) REFERENCES workspace_meta(workspace_id)
    #|);
    #|CREATE TABLE IF NOT EXISTS authority_records (
    #|  workspace_id TEXT NOT NULL,
    #|  record_id TEXT NOT NULL,
    #|  tier INTEGER NOT NULL CHECK (tier >= 0 AND tier <= 3),
    #|  revision INTEGER NOT NULL CHECK (revision >= 0),
    #|  superseded_by TEXT,
    #|  trust_class TEXT NOT NULL,
    #|  title TEXT NOT NULL,
    #|  body TEXT NOT NULL,
    #|  content_digest TEXT NOT NULL,
    #|  created_ms INTEGER NOT NULL,
    #|  PRIMARY KEY (workspace_id, record_id, revision),
    #|  FOREIGN KEY (workspace_id) REFERENCES workspace_meta(workspace_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_authority_records_ws_tier
    #|  ON authority_records(workspace_id, tier, record_id, revision);
    #|CREATE INDEX IF NOT EXISTS idx_op_receipts_ws_gen
    #|  ON op_receipts(workspace_id, result_generation);
  match db.exec(ddl) {
    Err(e) => Err(e)
    Ok(_) =>
      match db.exec("DROP TABLE IF EXISTS dreamscape_backup_marker;") {
        Err(e) => Err(e)
        Ok(_) =>
          match ssd_ensure_workspace_meta_owner_key_fp_column(db) {
            Err(e) => Err(e)
            Ok(_) => ssd_ensure_op_receipts_view_rev_column(db)
          }
      }
  }
}

///|
fn ssd_bootstrap_workspace_meta(
  db : SqlDb,
  workspace_id : String,
  owner_verifier_key : String,
) -> Result[String, DreamscapeError] {
  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let existing_ids : Array[String] = []
  let mut existing_schema = AUTHORITY_SCHEMA_VERSION
  let mut existing_fp = ""
  let scan_res : Result[Unit, DreamscapeError] = match
    db.prepare(
      "SELECT workspace_id, schema_version, owner_key_fingerprint FROM workspace_meta;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        existing_ids.push(st.col_text(0))
        existing_schema = st.col_int64(1).to_int()
        existing_fp = st.col_text(2)
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(StorageError("workspace_meta scan failed (\{rc}): " + db.errmsg()))
      } else {
        Ok(())
      }
    }
  }
  match scan_res {
    Err(e) => {
      ssd_rollback_quietly(db)
      return Err(e)
    }
    Ok(_) => ()
  }

  if existing_ids.length() > 1 {
    ssd_rollback_quietly(db)
    return Err(
      CorruptStorage("workspace_meta contains multiple workspace rows"),
    )
  }
  if existing_ids.length() == 1 {
    if existing_ids[0] != workspace_id {
      ssd_rollback_quietly(db)
      return Err(
        WorkspaceScopeError(
          "database belongs to workspace '" +
            existing_ids[0] +
            "', refusing open for '" +
            workspace_id +
            "'",
        ),
      )
    }
    if existing_schema != AUTHORITY_SCHEMA_VERSION {
      ssd_rollback_quietly(db)
      return Err(
        CorruptStorage(
          "unsupported authority schema_version \{existing_schema}, expected \{AUTHORITY_SCHEMA_VERSION}",
        ),
      )
    }
    if existing_fp.length() > 0 {
      if !ssd_is_valid_sha256_hex(existing_fp) {
        ssd_rollback_quietly(db)
        return Err(
          CorruptStorage("corrupt owner_key_fingerprint in workspace_meta"),
        )
      }
      if owner_verifier_key.length() > 0 {
        let supplied_fp = ssd_owner_key_fingerprint(owner_verifier_key)
        if !constant_time_eq_str(existing_fp, supplied_fp) {
          ssd_rollback_quietly(db)
          return Err(
            AuthorizationDenied(
              "owner_verifier_key does not match persisted workspace owner_key_fingerprint",
            ),
          )
        }
      }
      // Preserve existing persisted owner_key_fingerprint untouched (never overwrite on open).
      return match db.exec("COMMIT;") {
        Err(e) => {
          ssd_rollback_quietly(db)
          Err(e)
        }
        Ok(_) => Ok(existing_fp)
      }
    }
    if owner_verifier_key.length() > 0 {
      // NEVER auto-bind a caller-supplied key onto an existing unbound/legacy row
      // during `AuthorityDb::open` (`Sol Confirm5 H3`); only brand-new DB creation
      // (0 rows -> INSERT below) binds `owner_key_fingerprint`.
      ssd_rollback_quietly(db)
      return Err(
        AuthorizationDenied(
          "existing unbound/legacy AuthorityDb refuses unauthenticated key binding on open",
        ),
      )
    }
    return match db.exec("COMMIT;") {
      Err(e) => {
        ssd_rollback_quietly(db)
        Err(e)
      }
      Ok(_) => Ok("")
    }
  }

  let init_fp = if owner_verifier_key.length() > 0 {
    ssd_owner_key_fingerprint(owner_verifier_key)
  } else {
    ""
  }
  let insert_res : Result[Unit, DreamscapeError] = match
    db.prepare(
      "INSERT INTO workspace_meta(workspace_id, generation, authority_view_rev, schema_version, updated_ms, owner_key_fingerprint) VALUES (?1, 0, 0, ?2, ?3, ?4);",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => Err(e)
        Ok(_) =>
          match st.bind_int64(2, AUTHORITY_SCHEMA_VERSION.to_int64()) {
            Err(e) => Err(e)
            Ok(_) =>
              match st.bind_int64(3, clock_realtime_ms()) {
                Err(e) => Err(e)
                Ok(_) =>
                  match st.bind_text(4, init_fp) {
                    Err(e) => Err(e)
                    Ok(_) => {
                      let rc = st.step()
                      if rc == SQLITE_DONE {
                        Ok(())
                      } else {
                        Err(
                          StorageError(
                            "failed to insert initial workspace_meta (\{rc}): " +
                              db.errmsg(),
                          ),
                        )
                      }
                    }
                  }
              }
          }
      }
    }
  }
  match insert_res {
    Err(e) => {
      ssd_rollback_quietly(db)
      Err(e)
    }
    Ok(_) =>
      match db.exec("COMMIT;") {
        Err(e) => {
          ssd_rollback_quietly(db)
          Err(e)
        }
        Ok(_) => Ok(init_fp)
      }
  }
}

///|
/// Opens and initializes a private per-workspace local-SSD SQLite authority DB.
/// Verifies SQLite runtime version + FTS5 availability and enforces
/// `foreign_keys=ON`, `journal_mode=WAL`, and `synchronous=FULL`.
pub fn AuthorityDb::open(
  workspace_id : String,
  trusted_scope : String,
  db_path : String,
  owner_verifier_key? : String = "",
) -> Result[AuthorityDb, DreamscapeError] {
  if owner_verifier_key.length() > 0 &&
    (owner_verifier_key.length() < 16 || ssd_has_null_byte(owner_verifier_key)) {
    return Err(
      InvalidInput(
        "owner_verifier_key must be empty (read-only/non-Tier-0) or at least 16 bytes without NUL",
      ),
    )
  }
  if !ssd_is_valid_workspace_id(workspace_id) {
    return Err(WorkspaceScopeError("invalid workspace_id: " + workspace_id))
  }
  if trusted_scope.length() == 0 || ssd_has_null_byte(trusted_scope) {
    return Err(WorkspaceScopeError("invalid trusted_scope"))
  }
  if db_path.length() == 0 || ssd_has_null_byte(db_path) {
    return Err(InvalidInput("invalid db_path"))
  }
  let sqlite_ver = sql_libversion_num()
  if sqlite_ver < MIN_SQLITE_VERSION_NUM {
    return Err(
      UnsupportedOperation(
        "sqlite runtime version \{sqlite_ver} below minimum \{MIN_SQLITE_VERSION_NUM}",
      ),
    )
  }
  if !sql_has_fts5() {
    return Err(UnsupportedOperation("sqlite FTS5 extension is required"))
  }

  let is_mem = db_path == ":memory:"
  if !is_mem {
    if is_symlink(db_path) {
      return Err(
        WorkspaceScopeError("refusing symlink authority db path: " + db_path),
      )
    }
    // If file already exists and is non-empty, verify SQLite header before touching it.
    if is_file(db_path) && file_size(db_path) > 0L {
      match ssd_has_sqlite_magic(db_path) {
        Err(e) => return Err(e)
        Ok(false) =>
          return Err(
            CorruptStorage(
              "file at " + db_path + " does not have valid SQLite3 header",
            ),
          )
        Ok(true) => ()
      }
    }
    let parent = parent_dir(db_path)
    if parent.length() > 0 && parent != "." {
      match mkdir_p(parent, mode=0o700) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }

  let db = match sql_open(db_path, read_only=false) {
    Err(e) => return Err(e)
    Ok(d) => d
  }

  // Enforce required durability & integrity pragmas.
  match db.exec("PRAGMA foreign_keys = ON;") {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match ssd_query_pragma_int64(db, "PRAGMA foreign_keys;") {
    Ok(1L) => ()
    Ok(other) => {
      db.close()
      return Err(StorageError("PRAGMA foreign_keys expected 1, got \{other}"))
    }
    Err(e) => {
      db.close()
      return Err(e)
    }
  }

  match ssd_query_pragma_text(db, "PRAGMA journal_mode = WAL;") {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(mode) => {
      let lower = ssd_ascii_lower(mode)
      if !is_mem && lower != "wal" {
        db.close()
        return Err(
          StorageError("PRAGMA journal_mode=WAL required on SSD, got: " + mode),
        )
      }
    }
  }

  match db.exec("PRAGMA synchronous = FULL;") {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match ssd_query_pragma_int64(db, "PRAGMA synchronous;") {
    Ok(sync_val) =>
      if sync_val < 2L {
        db.close()
        return Err(
          StorageError(
            "PRAGMA synchronous=FULL (>=2) required on SSD, got \{sync_val}",
          ),
        )
      }
    Err(e) => {
      db.close()
      return Err(e)
    }
  }

  match ssd_init_schema(db) {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }

  let owner_key_fingerprint = match
    ssd_bootstrap_workspace_meta(db, workspace_id, owner_verifier_key) {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(fp) => fp
  }

  Ok({
    workspace_id,
    trusted_scope,
    db_path,
    db,
    owner_verifier_key,
    owner_key_fingerprint,
    fenced: false,
    fence_reason: "",
  })
}

///|
pub fn AuthorityDb::close(self : AuthorityDb) -> Unit {
  self.db.close()
}

///|
pub fn AuthorityDb::workspace_id(self : AuthorityDb) -> String {
  self.workspace_id
}

///|
pub fn AuthorityDb::db_path(self : AuthorityDb) -> String {
  self.db_path
}

///|
pub fn AuthorityDb::is_fenced(self : AuthorityDb) -> Bool {
  self.fenced
}

///|
pub fn AuthorityDb::fence_reason(self : AuthorityDb) -> String {
  self.fence_reason
}

///|
pub fn AuthorityDb::fence(self : AuthorityDb, reason : String) -> Unit {
  self.fenced = true
  self.fence_reason = reason
}

///|
pub fn AuthorityDb::journal_mode(self : AuthorityDb) -> Result[String, DreamscapeError] {
  ssd_query_pragma_text(self.db, "PRAGMA journal_mode;")
}

///|
pub fn AuthorityDb::synchronous_mode(self : AuthorityDb) -> Result[Int64, DreamscapeError] {
  ssd_query_pragma_int64(self.db, "PRAGMA synchronous;")
}

///|
pub fn AuthorityDb::foreign_keys_enabled(self : AuthorityDb) -> Result[Bool, DreamscapeError] {
  match ssd_query_pragma_int64(self.db, "PRAGMA foreign_keys;") {
    Ok(v) => Ok(v == 1L)
    Err(e) => Err(e)
  }
}

///|
pub fn AuthorityDb::check_integrity(self : AuthorityDb) -> Result[Unit, DreamscapeError] {
  match ssd_run_integrity_check_on_sql(self.db) {
    Ok(_) => Ok(())
    Err(e) => {
      self.fence(e.message())
      Err(e)
    }
  }
}

///|
fn ssd_check_db_scope_and_fence(
  auth_db : AuthorityDb,
  workspace_id : String,
) -> Result[Unit, DreamscapeError] {
  if workspace_id != auth_db.workspace_id {
    return Err(
      WorkspaceScopeError(
        "workspace mismatch: requested '" +
          workspace_id +
          "', db bound to '" +
          auth_db.workspace_id +
          "'",
      ),
    )
  }
  if auth_db.fenced {
    return Err(
      CorruptStorage("authority db is fenced: " + auth_db.fence_reason),
    )
  }
  Ok(())
}

///|
fn ssd_read_owner_key_fp_tx(
  db : SqlDb,
  workspace_id : String,
) -> Result[String, DreamscapeError] {
  match
    db.prepare(
      "SELECT owner_key_fingerprint FROM workspace_meta WHERE workspace_id = ?1;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => Err(e)
        Ok(_) => {
          let rc = st.step()
          if rc == SQLITE_ROW {
            Ok(st.col_text(0))
          } else if rc == SQLITE_DONE {
            Err(
              CorruptStorage(
                "missing workspace_meta row for workspace '" + workspace_id + "'",
              ),
            )
          } else {
            Err(
              StorageError(
                "workspace_meta owner_key_fingerprint query failed (\{rc}): " +
                  db.errmsg(),
              ),
            )
          }
        }
      }
    }
  }
}

///|
fn ssd_read_meta_tx(
  db : SqlDb,
  workspace_id : String,
) -> Result[WorkspaceMeta, DreamscapeError] {
  match
    db.prepare(
      "SELECT workspace_id, generation, authority_view_rev, schema_version, updated_ms FROM workspace_meta WHERE workspace_id = ?1;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => Err(e)
        Ok(_) => {
          let rc = st.step()
          if rc == SQLITE_ROW {
            Ok({
              workspace_id: st.col_text(0),
              generation: st.col_int64(1),
              authority_view_rev: st.col_int64(2),
              schema_version: st.col_int64(3).to_int(),
              updated_ms: st.col_int64(4),
            })
          } else if rc == SQLITE_DONE {
            Err(
              CorruptStorage(
                "missing workspace_meta row for workspace '" + workspace_id + "'",
              ),
            )
          } else {
            Err(StorageError("workspace_meta query failed (\{rc}): " + db.errmsg()))
          }
        }
      }
    }
  }
}

///|
fn ssd_lookup_receipt_tx(
  db : SqlDb,
  workspace_id : String,
  op_id : String,
) -> Result[(String, Int64, Int64, Int64)?, DreamscapeError] {
  match
    db.prepare(
      "SELECT payload_digest, result_generation, result_authority_view_rev, committed_ms FROM op_receipts WHERE workspace_id = ?1 AND op_id = ?2;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(2, op_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(
          Some(
            (st.col_text(0), st.col_int64(1), st.col_int64(2), st.col_int64(3)),
          ),
        )
      } else if rc == SQLITE_DONE {
        Ok(None)
      } else {
        Err(StorageError("op_receipts lookup failed (\{rc}): " + db.errmsg()))
      }
    }
  }
}

///|
fn ssd_insert_record_tx(
  db : SqlDb,
  workspace_id : String,
  record : AuthorityRecordInput,
  content_digest : String,
  created_ms : Int64,
) -> Result[Unit, DreamscapeError] {
  match
    db.prepare(
      "INSERT INTO authority_records(workspace_id, record_id, tier, revision, superseded_by, trust_class, title, body, content_digest, created_ms) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10);",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(2, record.record_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(3, record.tier.to_int().to_int64()) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(4, record.revision) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match record.superseded_by {
        Some(sup) =>
          match st.bind_text(5, sup) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        None =>
          match st.bind_null(5) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
      }
      match st.bind_text(6, record.trust_class.label()) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(7, record.title) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(8, record.body) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(9, content_digest) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(10, created_ms) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_DONE {
        Ok(())
      } else if rc == 19 {
        // SQLITE_CONSTRAINT (e.g. duplicate (workspace_id, record_id, revision))
        Err(
          AuthorityConflict(
            "authority record conflict for (" +
              workspace_id +
              ", " +
              record.record_id +
              ", rev \{record.revision}): " +
              db.errmsg(),
          ),
        )
      } else {
        Err(
          StorageError("authority_records insert failed (\{rc}): " + db.errmsg()),
        )
      }
    }
  }
}

///|
fn ssd_insert_receipt_tx(
  db : SqlDb,
  workspace_id : String,
  op_id : String,
  payload_digest : String,
  result_generation : Int64,
  result_authority_view_rev : Int64,
  committed_ms : Int64,
) -> Result[Unit, DreamscapeError] {
  match
    db.prepare(
      "INSERT INTO op_receipts(workspace_id, op_id, payload_digest, result_generation, result_authority_view_rev, committed_ms) VALUES (?1, ?2, ?3, ?4, ?5, ?6);",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(2, op_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(3, payload_digest) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(4, result_generation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(5, result_authority_view_rev) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(6, committed_ms) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_DONE {
        Ok(())
      } else {
        Err(StorageError("op_receipts insert failed (\{rc}): " + db.errmsg()))
      }
    }
  }
}

///|
fn ssd_update_meta_cas_tx(
  db : SqlDb,
  workspace_id : String,
  expected_generation : Int64,
  next_generation : Int64,
  next_view_rev : Int64,
  updated_ms : Int64,
) -> Result[Unit, DreamscapeError] {
  match
    db.prepare(
      "UPDATE workspace_meta SET generation = ?1, authority_view_rev = ?2, updated_ms = ?3 WHERE workspace_id = ?4 AND generation = ?5;",
    ) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_int64(1, next_generation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(2, next_view_rev) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(3, updated_ms) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_text(4, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match st.bind_int64(5, expected_generation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc != SQLITE_DONE {
        return Err(
          StorageError("workspace_meta update failed (\{rc}): " + db.errmsg()),
        )
      }
      if db.changes() != 1 {
        return Err(
          StaleGeneration(
            "workspace_meta CAS updated \{db.changes()} rows for expected generation \{expected_generation}",
          ),
        )
      }
      Ok(())
    }
  }
}

///|
fn ssd_list_records_tx(
  db : SqlDb,
  workspace_id : String,
  tier_filter : ContextTier?,
) -> Result[Array[AuthorityRecord], DreamscapeError] {
  let sql = match tier_filter {
    Some(_) =>
      "SELECT workspace_id, record_id, tier, revision, superseded_by, trust_class, title, body, content_digest, created_ms FROM authority_records WHERE workspace_id = ?1 AND tier = ?2 ORDER BY tier ASC, record_id ASC, revision ASC;"
    None =>
      "SELECT workspace_id, record_id, tier, revision, superseded_by, trust_class, title, body, content_digest, created_ms FROM authority_records WHERE workspace_id = ?1 ORDER BY tier ASC, record_id ASC, revision ASC;"
  }
  match db.prepare(sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match tier_filter {
        Some(t) =>
          match st.bind_int64(2, t.to_int().to_int64()) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        None => ()
      }
      let out : Array[AuthorityRecord] = []
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        let tier = match ssd_tier_from_int(st.col_int64(2)) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let trust = match ssd_trust_class_from_label(st.col_text(5)) {
          Ok(tc) => tc
          Err(e) => return Err(e)
        }
        let sup : String? = if st.col_is_null(4) {
          None
        } else {
          Some(st.col_text(4))
        }
        out.push({
          workspace_id: st.col_text(0),
          record_id: st.col_text(1),
          tier,
          revision: st.col_int64(3),
          superseded_by: sup,
          trust_class: trust,
          title: st.col_text(6),
          body: st.col_text(7),
          content_digest: st.col_text(8),
          created_ms: st.col_int64(9),
        })
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        return Err(
          StorageError("authority_records query failed (\{rc}): " + db.errmsg()),
        )
      }
      Ok(out)
    }
  }
}

///|
/// Atomically commits an authority mutation inside `BEGIN IMMEDIATE ... COMMIT`:
/// 1. Validates workspace scope, fence state, and explicit owner authentication
///    proof for `Tier0Authority` / `OwnerAuthenticated` mutations BEFORE opening
///    a write transaction.
/// 2. Checks `op_receipts` first:
///    - same `(op_id, payload_digest)` returns the exact original `CommitReceipt`
///      `(result_generation, authority_view_rev)` idempotently.
///    - same `op_id` with different `payload_digest` returns `Err(ReceiptConflict(...))`.
/// 3. Validates compare-and-swap via `@proofs.next_generation_if_current`.
/// 4. Persists record, receipt (including `result_authority_view_rev`), and updated
///    `workspace_meta` in ONE transaction.
pub fn AuthorityDb::commit_authority_mutation(
  self : AuthorityDb,
  workspace_id : String,
  op_id : String,
  expected_generation : Int64,
  record : AuthorityRecordInput,
  caller? : AuthorityMutationCaller = UnauthenticatedCaller,
) -> Result[CommitReceipt, DreamscapeError] {
  match ssd_check_db_scope_and_fence(self, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if op_id.length() == 0 || ssd_has_null_byte(op_id) {
    return Err(InvalidInput("op_id must be non-empty"))
  }
  if record.record_id.length() == 0 || ssd_has_null_byte(record.record_id) {
    return Err(InvalidInput("record_id must be non-empty"))
  }
  if record.revision < 0L {
    return Err(InvalidInput("record revision must be non-negative"))
  }
  if record.tier == Tier0Authority && record.trust_class != OwnerAuthenticated {
    return Err(
      AuthorizationDenied(
        "Tier 0 authority mutations require OwnerAuthenticated trust_class at storage boundary",
      ),
    )
  }
  if record.tier == Tier0Authority || record.trust_class == OwnerAuthenticated {
    if self.owner_verifier_key.length() < 16 {
      return Err(
        AuthorizationDenied(
          "Tier 0 / OwnerAuthenticated mutation rejected: AuthorityDb has no configured owner verifier key",
        ),
      )
    }
    let handle_fp = ssd_owner_key_fingerprint(self.owner_verifier_key)
    if !ssd_is_valid_sha256_hex(self.owner_key_fingerprint) ||
      !constant_time_eq_str(self.owner_key_fingerprint, handle_fp) {
      return Err(
        AuthorizationDenied(
          "Tier 0 / OwnerAuthenticated mutation rejected: AuthorityDb owner_verifier_key not bound to persisted owner_key_fingerprint",
        ),
      )
    }
    if !caller.verify_owner_proof(
      self.owner_verifier_key,
      workspace_id,
      op_id,
      record,
    ) {
      return Err(
        AuthorizationDenied(
          "Tier 0 / OwnerAuthenticated mutation rejected at storage boundary: cryptographic HMAC owner proof verification failed",
        ),
      )
    }
  }

  let content_digest = ssd_compute_content_digest(
    record.record_id,
    record.tier,
    record.revision,
    record.superseded_by,
    record.trust_class,
    record.title,
    record.body,
  )
  let payload_digest = ssd_compute_payload_digest(
    workspace_id,
    record,
    content_digest,
  )

  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Step 1: Read workspace metadata under writer lock.
  let meta = match ssd_read_meta_tx(self.db, workspace_id) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(m) => m
  }

  // Step 1b (`Sol H3`): Re-verify persisted `workspace_meta.owner_key_fingerprint`
  // inside the write transaction for every Tier 0 / OwnerAuthenticated mutation.
  if record.tier == Tier0Authority || record.trust_class == OwnerAuthenticated {
    let persisted_fp = match ssd_read_owner_key_fp_tx(self.db, workspace_id) {
      Err(e) => {
        ssd_rollback_quietly(self.db)
        return Err(e)
      }
      Ok(fp) => fp
    }
    let expected_fp = ssd_owner_key_fingerprint(self.owner_verifier_key)
    if !ssd_is_valid_sha256_hex(persisted_fp) ||
      !constant_time_eq_str(persisted_fp, expected_fp) {
      ssd_rollback_quietly(self.db)
      return Err(
        AuthorizationDenied(
          "Tier 0 / OwnerAuthenticated mutation rejected: persisted owner_key_fingerprint mismatch",
        ),
      )
    }
  }

  // Step 2: Check op_receipts BEFORE generation CAS so uncertain-reply retries
  // return the original verified outcome idempotently, and reused IDs with
  // different payloads return ReceiptConflict while preserving committed state.
  match ssd_lookup_receipt_tx(self.db, workspace_id, op_id) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(Some((existing_digest, existing_gen, existing_view_rev, existing_ms))) => {
      ssd_rollback_quietly(self.db)
      if constant_time_eq_str(existing_digest, payload_digest) {
        return Ok({
          workspace_id,
          op_id,
          payload_digest: existing_digest,
          result_generation: existing_gen,
          authority_view_rev: existing_view_rev,
          committed_ms: existing_ms,
          replayed: true,
        })
      } else {
        return Err(
          ReceiptConflict(
            "op_id '" +
              op_id +
              "' already committed at generation \{existing_gen} with a different payload",
          ),
        )
      }
    }
    Ok(None) => ()
  }

  // Step 3: Kernel-verified compare-and-swap generation transition.
  let (accepted, next_gen) = @proofs.next_generation_if_current(
    expected_generation,
    meta.generation,
  )
  if !accepted {
    ssd_rollback_quietly(self.db)
    return Err(
      StaleGeneration(
        "stale generation for workspace '" +
          workspace_id +
          "': expected \{expected_generation}, current \{meta.generation}",
      ),
    )
  }

  // Step 4: Persist record, receipt, and updated workspace_meta atomically.
  // Ensure every new valid commit records `authority_view_rev >= 1` (`Sol M3`)
  // so `0` is never emitted for committed receipts and remains unambiguous for
  // legacy Confirm1 repair.
  let now_ms = clock_realtime_ms()
  let next_view_rev = match record.tier {
    Tier3Evidence =>
      if meta.authority_view_rev < 1L {
        1L
      } else {
        meta.authority_view_rev
      }
    _ => meta.authority_view_rev + 1L
  }

  match ssd_insert_record_tx(self.db, workspace_id, record, content_digest, now_ms) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(_) => ()
  }

  match
    ssd_insert_receipt_tx(
      self.db,
      workspace_id,
      op_id,
      payload_digest,
      next_gen,
      next_view_rev,
      now_ms,
    ) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(_) => ()
  }

  match
    ssd_update_meta_cas_tx(
      self.db,
      workspace_id,
      meta.generation,
      next_gen,
      next_view_rev,
      now_ms,
    ) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(_) => ()
  }

  match self.db.exec("COMMIT;") {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(_) => ()
  }

  Ok({
    workspace_id,
    op_id,
    payload_digest,
    result_generation: next_gen,
    authority_view_rev: next_view_rev,
    committed_ms: now_ms,
    replayed: false,
  })
}

///|
pub fn AuthorityDb::read_meta(
  self : AuthorityDb,
  workspace_id : String,
) -> Result[WorkspaceMeta, DreamscapeError] {
  match ssd_check_db_scope_and_fence(self, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ssd_read_meta_tx(self.db, workspace_id)
}

///|
pub fn AuthorityDb::current_generation(
  self : AuthorityDb,
  workspace_id : String,
) -> Result[Int64, DreamscapeError] {
  match self.read_meta(workspace_id) {
    Ok(m) => Ok(m.generation)
    Err(e) => Err(e)
  }
}

///|
pub fn AuthorityDb::get_receipt(
  self : AuthorityDb,
  workspace_id : String,
  op_id : String,
) -> Result[CommitReceipt?, DreamscapeError] {
  match ssd_check_db_scope_and_fence(self, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ssd_read_meta_tx(self.db, workspace_id) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(_) => ()
  }
  let rec = match ssd_lookup_receipt_tx(self.db, workspace_id, op_id) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(r) => r
  }
  ignore(self.db.exec("COMMIT;"))
  match rec {
    None => Ok(None)
    Some((digest, gen, view_rev, ms)) =>
      Ok(
        Some({
          workspace_id,
          op_id,
          payload_digest: digest,
          result_generation: gen,
          authority_view_rev: view_rev,
          committed_ms: ms,
          replayed: true,
        }),
      )
  }
}

///|
pub fn AuthorityDb::list_records(
  self : AuthorityDb,
  workspace_id : String,
  tier_filter? : ContextTier? = None,
) -> Result[Array[AuthorityRecord], DreamscapeError] {
  match ssd_check_db_scope_and_fence(self, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  ssd_list_records_tx(self.db, workspace_id, tier_filter)
}

///|
/// Reads metadata and all records inside one consistent SQLite read transaction,
/// ensuring a recall never combines unrelated generations.
pub fn AuthorityDb::read_snapshot(
  self : AuthorityDb,
  workspace_id : String,
) -> Result[AuthoritySnapshot, DreamscapeError] {
  match ssd_check_db_scope_and_fence(self, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.db.exec("BEGIN;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let meta = match ssd_read_meta_tx(self.db, workspace_id) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(m) => m
  }
  let records = match ssd_list_records_tx(self.db, workspace_id, None) {
    Err(e) => {
      ssd_rollback_quietly(self.db)
      return Err(e)
    }
    Ok(rs) => rs
  }
  ignore(self.db.exec("COMMIT;"))
  Ok({
    workspace_id: meta.workspace_id,
    generation: meta.generation,
    authority_view_rev: meta.authority_view_rev,
    schema_version: meta.schema_version,
    records,
    origin: SsdDirect,
  })
}

// ============================================================================
// SRC-014: Atomic Context Visibility & RAM Projection Coordinator
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct RamProjectionCandidate {
  workspace_id : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  projection_seq : Int64
  ram_db_path : String
  records : Array[AuthorityRecord]
}

///|
#derive(Eq, Debug)
pub(all) struct PublishedProjection {
  workspace_id : String
  generation : Int64
  authority_view_rev : Int64
  schema_version : Int
  projection_seq : Int64
  ram_db_path : String
  records : Array[AuthorityRecord]
  published_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct RecallReadResult {
  snapshot : AuthoritySnapshot
  origin : StorageOrigin
  used_ram_mirror : Bool
  suspend_volatile_growth : Bool
  fallback_reason : FallbackReason?
}

///|
pub struct ProjectionCoordinator {
  workspace_id : String
  expected_schema_version : Int
  mut ssd_generation : Int64
  mut ssd_authority_view_rev : Int64
  mut published : PublishedProjection?
  mut next_projection_seq : Int64
  active_readers : Map[String, Int64]
}

///|
pub fn ProjectionCoordinator::new(
  workspace_id : String,
  initial_ssd_generation? : Int64 = 0L,
  initial_view_rev? : Int64 = 0L,
  expected_schema_version? : Int = AUTHORITY_SCHEMA_VERSION,
) -> ProjectionCoordinator {
  {
    workspace_id,
    expected_schema_version,
    ssd_generation: initial_ssd_generation,
    ssd_authority_view_rev: initial_view_rev,
    published: None,
    next_projection_seq: 0L,
    active_readers: Map([]),
  }
}

///|
pub fn ProjectionCoordinator::ssd_generation(
  self : ProjectionCoordinator,
) -> Int64 {
  self.ssd_generation
}

///|
pub fn ProjectionCoordinator::ssd_authority_view_rev(
  self : ProjectionCoordinator,
) -> Int64 {
  self.ssd_authority_view_rev
}

///|
pub fn ProjectionCoordinator::published_generation(
  self : ProjectionCoordinator,
) -> Int64? {
  match self.published {
    Some(p) => Some(p.generation)
    None => None
  }
}

///|
pub fn ProjectionCoordinator::published_projection(
  self : ProjectionCoordinator,
) -> PublishedProjection? {
  self.published
}

///|
pub fn ProjectionCoordinator::invalidate_ram_mirror(
  self : ProjectionCoordinator,
) -> Unit {
  self.published = None
}

///|
pub fn ProjectionCoordinator::record_ssd_commit(
  self : ProjectionCoordinator,
  workspace_id : String,
  new_generation : Int64,
  new_view_rev : Int64,
) -> Result[Unit, DreamscapeError] {
  if workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "coordinator bound to '" + self.workspace_id + "', not '" + workspace_id + "'",
      ),
    )
  }
  if new_generation < self.ssd_generation || new_view_rev < self.ssd_authority_view_rev {
    return Err(
      StaleGeneration(
        "monotone SSD generation regression: current=\{self.ssd_generation}, proposed=\{new_generation}",
      ),
    )
  }
  self.ssd_generation = new_generation
  self.ssd_authority_view_rev = new_view_rev
  Ok(())
}

///|
pub fn ProjectionCoordinator::sync_from_authority(
  self : ProjectionCoordinator,
  db : AuthorityDb,
) -> Result[WorkspaceMeta, DreamscapeError] {
  match db.read_meta(self.workspace_id) {
    Err(e) => Err(e)
    Ok(meta) =>
      match
        self.record_ssd_commit(
          meta.workspace_id,
          meta.generation,
          meta.authority_view_rev,
        ) {
        Err(e) => Err(e)
        Ok(_) => Ok(meta)
      }
  }
}

///|
/// Builds an immutable RAM projection candidate from one consistent SSD snapshot.
pub fn ProjectionCoordinator::begin_candidate_build(
  self : ProjectionCoordinator,
  db : AuthorityDb,
  ram_db_path : String,
) -> Result[RamProjectionCandidate, DreamscapeError] {
  match db.read_snapshot(self.workspace_id) {
    Err(e) => Err(e)
    Ok(snap) => {
      if snap.generation > self.ssd_generation {
        self.ssd_generation = snap.generation
        self.ssd_authority_view_rev = snap.authority_view_rev
      }
      self.next_projection_seq = self.next_projection_seq + 1L
      Ok({
        workspace_id: snap.workspace_id,
        generation: snap.generation,
        authority_view_rev: snap.authority_view_rev,
        schema_version: snap.schema_version,
        projection_seq: self.next_projection_seq,
        ram_db_path,
        records: snap.records,
      })
    }
  }
}

///|
/// Publishes a candidate against the coordinator's current authoritative state,
/// rejecting any stale or regressive candidate without overwriting newer mirrors.
pub fn ProjectionCoordinator::publish_ram_generation(
  self : ProjectionCoordinator,
  candidate : RamProjectionCandidate,
) -> Result[PublishedProjection, DreamscapeError] {
  if candidate.workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "candidate workspace '" +
          candidate.workspace_id +
          "' does not match coordinator workspace '" +
          self.workspace_id +
          "'",
      ),
    )
  }
  if candidate.schema_version != self.expected_schema_version {
    return Err(
      StaleGeneration(
        "candidate schema_version \{candidate.schema_version} does not match expected \{self.expected_schema_version}",
      ),
    )
  }
  if candidate.generation != self.ssd_generation ||
    candidate.authority_view_rev != self.ssd_authority_view_rev {
    return Err(
      StaleGeneration(
        "rejecting stale RAM mirror candidate gen=\{candidate.generation} (rev=\{candidate.authority_view_rev}) against authoritative SSD gen=\{self.ssd_generation} (rev=\{self.ssd_authority_view_rev})",
      ),
    )
  }
  match self.published {
    Some(cur) =>
      if candidate.generation < cur.generation ||
        (candidate.generation == cur.generation &&
        candidate.projection_seq <= cur.projection_seq) {
        return Err(
          StaleGeneration(
            "rejecting out-of-order RAM mirror candidate gen=\{candidate.generation} seq=\{candidate.projection_seq} behind published gen=\{cur.generation} seq=\{cur.projection_seq}",
          ),
        )
      }
    None => ()
  }
  let pub_proj : PublishedProjection = {
    workspace_id: candidate.workspace_id,
    generation: candidate.generation,
    authority_view_rev: candidate.authority_view_rev,
    schema_version: candidate.schema_version,
    projection_seq: candidate.projection_seq,
    ram_db_path: candidate.ram_db_path,
    records: candidate.records,
    published_ms: clock_realtime_ms(),
  }
  self.published = Some(pub_proj)
  Ok(pub_proj)
}

///|
/// Re-verifies live SSD authoritative generation before publishing a RAM mirror
/// candidate, ensuring an older parallel build finishing last is never published.
pub fn ProjectionCoordinator::publish_candidate(
  self : ProjectionCoordinator,
  db : AuthorityDb,
  candidate : RamProjectionCandidate,
) -> Result[PublishedProjection, DreamscapeError] {
  match self.sync_from_authority(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.publish_ram_generation(candidate)
}

///|
pub fn ProjectionCoordinator::pin_reader(
  self : ProjectionCoordinator,
  reader_id : String,
  generation : Int64,
) -> Unit {
  self.active_readers.set(reader_id, generation)
}

///|
pub fn ProjectionCoordinator::unpin_reader(
  self : ProjectionCoordinator,
  reader_id : String,
) -> Unit {
  self.active_readers.remove(reader_id)
}

///|
pub fn ProjectionCoordinator::active_reader_count(
  self : ProjectionCoordinator,
) -> Int {
  self.active_readers.length()
}

///|
pub fn ProjectionCoordinator::stale_reader_ids(
  self : ProjectionCoordinator,
) -> Array[String] {
  let stale : Array[String] = []
  for id, gen in self.active_readers {
    if gen != self.ssd_generation {
      stale.push(id)
    }
  }
  stale.sort()
  stale
}

///|
/// Serves a recall from one authoritative generation:
/// uses RAM mirror ONLY when tmpfs admission passes (`select_read_origin`) AND
/// the published RAM mirror matches the live SSD generation, authority view rev,
/// workspace, and schema version; otherwise serves an atomic SSD snapshot.
pub fn ProjectionCoordinator::serve_recall(
  self : ProjectionCoordinator,
  db : AuthorityDb,
  workspace_id : String,
  mount_stat_opt : MountStat?,
  expected_dev_id : Int64,
) -> Result[RecallReadResult, DreamscapeError] {
  if workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "recall workspace '" +
          workspace_id +
          "' does not match coordinator workspace '" +
          self.workspace_id +
          "'",
      ),
    )
  }
  let meta = match self.sync_from_authority(db) {
    Err(e) => return Err(e)
    Ok(m) => m
  }

  let decision = select_read_origin(
    mount_stat_opt,
    expected_dev_id,
    self.published_generation(),
    meta.generation,
  )

  if decision.origin == RamTmpfsProjection {
    match self.published {
      Some(pub_proj) =>
        if pub_proj.workspace_id == workspace_id &&
          pub_proj.schema_version == meta.schema_version &&
          pub_proj.generation == meta.generation &&
          pub_proj.authority_view_rev == meta.authority_view_rev {
          return Ok({
            snapshot: {
              workspace_id: pub_proj.workspace_id,
              generation: pub_proj.generation,
              authority_view_rev: pub_proj.authority_view_rev,
              schema_version: pub_proj.schema_version,
              records: pub_proj.records,
              origin: RamTmpfsProjection,
            },
            origin: RamTmpfsProjection,
            used_ram_mirror: true,
            suspend_volatile_growth: false,
            fallback_reason: None,
          })
        }
      None => ()
    }
  }

  // Fallback to one exact atomic SSD snapshot (never mixing RAM & SSD generations).
  match db.read_snapshot(workspace_id) {
    Err(e) => Err(e)
    Ok(snap) => {
      if snap.generation > self.ssd_generation {
        self.ssd_generation = snap.generation
        self.ssd_authority_view_rev = snap.authority_view_rev
      }
      let reason = match decision.fallback_reason {
        Some(r) => Some(r)
        None => Some(RamGenerationMismatch)
      }
      Ok({
        snapshot: { ..snap, origin: SsdAuthoritativeFallback },
        origin: SsdAuthoritativeFallback,
        used_ram_mirror: false,
        suspend_volatile_growth: decision.suspend_volatile_growth,
        fallback_reason: reason,
      })
    }
  }
}
