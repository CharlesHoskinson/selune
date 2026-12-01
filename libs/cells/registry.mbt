// Agent Worktree Cells — CAS Lease Registry & 6-State Lifecycle State Machine
// Enforces:
// - Generated, never-reused cell IDs (never derived from task or branch name)
// - Absolute, non-symlink paths outside hub.git
// - Registry-host clock for all lease expiry judgments
// - CAS version checks on every mutation
// - Role separation: only Supervisor -> Running/Submitted; only Collector -> Sealed/Reclaimed
// - Fail-closed collector behavior when registry is unhealthy/unreachable

///|
fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn take_prefix(s : String, n : Int) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < n && i < s.length() {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn has_prefix(s : String, prefix : String) -> Bool {
  if prefix.length() > s.length() {
    return false
  }
  let mut i = 0
  while i < prefix.length() {
    if s[i] != prefix[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn contains_substring(s : String, sub : String) -> Bool {
  if sub.length() == 0 {
    return true
  }
  if sub.length() > s.length() {
    return false
  }
  let limit = s.length() - sub.length()
  let mut i = 0
  while i <= limit {
    let mut j = 0
    let mut matched = true
    while j < sub.length() {
      if s[i + j] != sub[j] {
        matched = false
        break
      }
      j = j + 1
    }
    if matched {
      return true
    }
    i = i + 1
  }
  false
}

///|
/// Generate a unique cell identifier (`c-<12-hex>`) from opaque entropy + monotonic counter.
/// Never derived from task or branch name (Rule 2, Sec 4 p.5).
pub fn generate_cell_id(entropy_seed : String, sequence : Int64) -> String {
  let digest = sha256_utf8_hex("cell-id|" + entropy_seed + "|" + sequence.to_string())
  "c-" + take_prefix(digest, 12)
}

///|
/// Validate that a cell path is absolute, contains no traversal segments (`..`),
/// is not a symlink (checked via `is_symlink_or_parent_symlink`), resides inside `cells_root`,
/// and does not reside inside `hub_path`.
pub fn validate_cell_path(
  path : String,
  cells_root : String,
  hub_path : String,
  is_symlink_or_parent_symlink : Bool,
) -> Result[Unit, CellError] {
  if is_symlink_or_parent_symlink {
    return Err(InvalidPath("symlink rejected in cell path or parent: " + path))
  }
  if path.length() == 0 || path[0].to_int() != 47 {
    return Err(InvalidPath("cell path must be absolute: " + path))
  }
  if contains_substring(path, "/../") || contains_substring(path, "/./") {
    return Err(InvalidPath("cell path must be canonical without traversal: " + path))
  }
  if path.length() >= 3 &&
    path[path.length() - 3].to_int() == 47 &&
    path[path.length() - 2].to_int() == 46 &&
    path[path.length() - 1].to_int() == 46 {
    return Err(InvalidPath("cell path ends with /..: " + path))
  }
  let hub_prefix = if hub_path.length() > 0 && hub_path[hub_path.length() - 1].to_int() == 47 {
    hub_path
  } else {
    hub_path + "/"
  }
  if path == hub_path || has_prefix(path, hub_prefix) {
    return Err(InvalidPath("cell path must live outside hub.git: " + path))
  }
  let root_prefix = if cells_root.length() > 0 && cells_root[cells_root.length() - 1].to_int() == 47 {
    cells_root
  } else {
    cells_root + "/"
  }
  if !has_prefix(path, root_prefix) || path.length() <= root_prefix.length() {
    return Err(InvalidPath("cell path must live directly under cells_root: " + path))
  }
  Ok(())
}

///|
/// Pure, deterministic CAS-versioned registry of cells (Sec 6 & 7).
pub struct CellRegistry {
  config : HubConfig
  mut now_ms : Int64
  mut healthy : Bool
  mut next_seq : Int64
  entropy_seed : String
  records : Map[String, CellRecord]
  ever_issued_ids : Map[String, Bool]
  audit_log : Array[AuditEntry]
  reclaim_latencies_ms : Array[Int64]
}

///|
pub fn CellRegistry::new(
  config : HubConfig,
  initial_now_ms : Int64,
  entropy_seed : String,
) -> CellRegistry {
  {
    config,
    now_ms: initial_now_ms,
    healthy: true,
    next_seq: 1L,
    entropy_seed,
    records: Map([]),
    ever_issued_ids: Map([]),
    audit_log: [],
    reclaim_latencies_ms: [],
  }
}

///|
pub fn CellRegistry::clock_ms(self : CellRegistry) -> Int64 {
  self.now_ms
}

///|
pub fn CellRegistry::advance_clock(self : CellRegistry, delta_ms : Int64) -> Int64 {
  if delta_ms > 0L {
    self.now_ms = self.now_ms + delta_ms
  }
  self.now_ms
}

///|
pub fn CellRegistry::set_healthy(self : CellRegistry, healthy : Bool) -> Unit {
  self.healthy = healthy
}

///|
pub fn CellRegistry::is_healthy(self : CellRegistry) -> Bool {
  self.healthy
}

///|
pub fn CellRegistry::get(self : CellRegistry, cell_id : String) -> CellRecord? {
  self.records.get(cell_id)
}

///|
pub fn CellRegistry::all_records(self : CellRegistry) -> Array[CellRecord] {
  let out : Array[CellRecord] = []
  self.records.each(fn(_k, v) { out.push(v) })
  out
}

///|
/// A cell has a live lease iff it is in `Created` or `Running` and `now_ms < lease_expires_ms`.
pub fn CellRegistry::is_lease_live(self : CellRegistry, rec : CellRecord) -> Bool {
  match rec.state {
    Created | Running => self.now_ms < rec.lease_expires_ms
    Submitted | Abandoned | Sealed | Reclaimed => false
  }
}

///|
/// A cell is protected by an active debug retention hold.
pub fn CellRegistry::has_active_hold(self : CellRegistry, rec : CellRecord) -> Bool {
  match rec.hold_expires_ms {
    Some(exp) => self.now_ms < exp
    None => false
  }
}

///|
/// Count non-reclaimed cells currently occupying disk / worktree slots.
pub fn CellRegistry::active_worktree_count(self : CellRegistry) -> Int {
  let mut n = 0
  self.records.each(fn(_k, rec) {
    match rec.state {
      Created | Running | Submitted | Abandoned | Sealed => n = n + 1
      Reclaimed => ()
    }
  })
  n
}

///|
/// Sum disk bytes across non-reclaimed cells.
pub fn CellRegistry::total_disk_bytes(self : CellRegistry) -> Int64 {
  let mut total = 0L
  self.records.each(fn(_k, rec) {
    match rec.state {
      Reclaimed => ()
      _ => total = total + rec.disk_bytes
    }
  })
  total
}

///|
/// Admission control check (Sec 9, p.13): refuse creation above high-water mark or max_cells.
pub fn CellRegistry::check_admission(
  self : CellRegistry,
  extra_disk_bytes : Int64,
) -> Result[Unit, CellError] {
  if !self.healthy {
    return Err(RegistryUnreachable("registry unhealthy during admission check"))
  }
  let active = self.active_worktree_count()
  if active >= self.config.max_cells {
    return Err(
      AdmissionRejected(
        reason="cell count " +
          active.to_string() +
          " reached max_cells " +
          self.config.max_cells.to_string(),
      ),
    )
  }
  let projected = self.total_disk_bytes() + extra_disk_bytes
  if projected >= self.config.high_water_bytes {
    return Err(
      AdmissionRejected(
        reason="disk use " +
          projected.to_string() +
          " reached high_water_bytes " +
          self.config.high_water_bytes.to_string(),
      ),
    )
  }
  Ok(())
}

///|
/// Allocate a new cell in state `Created` (Supervisor role only).
/// Enforces admission control, unique never-reused IDs, and canonical non-symlink paths.
pub fn CellRegistry::create_cell(
  self : CellRegistry,
  role : CellRole,
  task : String,
  host : String,
  base : String,
  estimated_disk_bytes : Int64,
  is_symlink_or_parent_symlink : Bool,
) -> Result[CellRecord, CellError] {
  if role != Supervisor {
    return Err(UnauthorizedRole(role~, action="create_cell"))
  }
  match self.check_admission(estimated_disk_bytes) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut cell_id = generate_cell_id(self.entropy_seed, self.next_seq)
  self.next_seq = self.next_seq + 1L
  while self.ever_issued_ids.get(cell_id) is Some(_) {
    cell_id = generate_cell_id(self.entropy_seed, self.next_seq)
    self.next_seq = self.next_seq + 1L
  }
  let path = self.config.cells_root + "/" + cell_id
  match validate_cell_path(path, self.config.cells_root, self.config.hub_path, is_symlink_or_parent_symlink) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rec : CellRecord = {
    cell: cell_id,
    task,
    host,
    path,
    cgroup: "cells/" + cell_id,
    base,
    state: Created,
    candidate: None,
    candidate_ref: None,
    salvage_ref: None,
    salvage_expires_ms: None,
    hold_expires_ms: None,
    lease_expires_ms: self.now_ms + self.config.default_lease_ms,
    created_ms: self.now_ms,
    updated_ms: self.now_ms,
    started_ms: None,
    cgroup_observed: false,
    reclaim_started_ms: None,
    sealed_ms: None,
    reclaimed_ms: None,
    disk_bytes: estimated_disk_bytes,
    scratch_accounting: None,
    collector_owner: None,
    collector_fence: 0L,
    collector_lease_expires_ms: 0L,
    version: 1L,
  }
  self.records.set(cell_id, rec)
  self.ever_issued_ids.set(cell_id, true)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: "create_cell",
    reason: "task=" + task + " base=" + base,
    dry_run: false,
  })
  Ok(rec)
}

///|
fn CellRegistry::load_cas(
  self : CellRegistry,
  cell_id : String,
  expected_version : Int64,
) -> Result[CellRecord, CellError] {
  if !self.healthy {
    return Err(RegistryUnreachable("registry unreachable during CAS load"))
  }
  match self.records.get(cell_id) {
    None => Err(CellNotFound(cell_id))
    Some(rec) =>
      if rec.version != expected_version {
        Err(CasVersionMismatch(cell=cell_id, expected=expected_version, actual=rec.version))
      } else {
        Ok(rec)
      }
  }
}

///|
/// Supervisor transitions `Created -> Running` once the sandboxed agent process starts.
/// Idempotent if already `Running` at `expected_version`.
/// W7.3 / W5.2: `cgroup_observed` records whether the cell's cgroup has been positively observed.
pub fn CellRegistry::start_running(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  cgroup_observed? : Bool = true,
) -> Result[CellRecord, CellError] {
  if role != Supervisor {
    return Err(UnauthorizedRole(role~, action="start_running"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Running {
    return Ok(rec)
  }
  if rec.state != Created {
    return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Running))
  }
  if self.now_ms >= rec.lease_expires_ms {
    return Err(LeaseExpired(cell=cell_id, expired_at=rec.lease_expires_ms, now_ms=self.now_ms))
  }
  let updated : CellRecord = {
    ..rec,
    state: Running,
    lease_expires_ms: self.now_ms + self.config.default_lease_ms,
    started_ms: Some(self.now_ms),
    cgroup_observed,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  Ok(updated)
}

///|
/// Record positive observation of cgroup creation for a starting/running cell (W7.3 / W5.2).
pub fn CellRegistry::mark_cgroup_observed(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
) -> Result[CellRecord, CellError] {
  if role != Supervisor {
    return Err(UnauthorizedRole(role~, action="mark_cgroup_observed"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.cgroup_observed {
    return Ok(rec)
  }
  match rec.state {
    Created | Running => ()
    _ => return Err(InvalidTransition(cell=cell_id, from=rec.state, to=rec.state))
  }
  let updated : CellRecord = {
    ..rec,
    cgroup_observed: true,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  Ok(updated)
}

///|
/// Supervisor renews an active lease on the registry clock.
/// Refuses renewal if the lease has already expired (prevents resurrecting abandoned cells!).
pub fn CellRegistry::renew_lease(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  disk_bytes : Int64,
) -> Result[CellRecord, CellError] {
  if role != Supervisor {
    return Err(UnauthorizedRole(role~, action="renew_lease"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  match rec.state {
    Created | Running => ()
    _ => return Err(InvalidTransition(cell=cell_id, from=rec.state, to=rec.state))
  }
  if rec.collector_owner is Some(_) {
    return Err(CollectorFenceMismatch(cell=cell_id, expected=0L, actual=rec.collector_fence))
  }
  if self.now_ms >= rec.lease_expires_ms {
    return Err(LeaseExpired(cell=cell_id, expired_at=rec.lease_expires_ms, now_ms=self.now_ms))
  }
  let updated : CellRecord = {
    ..rec,
    lease_expires_ms: self.now_ms + self.config.default_lease_ms,
    disk_bytes,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  Ok(updated)
}

///|
/// Only Supervisor transitions `Running -> Submitted` or atomically CAS-updates an already
/// `Submitted` cell (with a live, unfenced lease) after publishing `refs/candidates/<cell>`.
/// Idempotent if already `Submitted` with the same `candidate_commit` and a valid lease.
pub fn CellRegistry::submit_cell(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  candidate_commit : String,
  scratch? : ScratchAccounting? = None,
) -> Result[CellRecord, CellError] {
  if role != Supervisor {
    return Err(UnauthorizedRole(role~, action="submit_cell"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state != Running && rec.state != Submitted {
    return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Submitted))
  }
  if rec.collector_owner is Some(_) {
    return Err(CollectorFenceMismatch(cell=cell_id, expected=0L, actual=rec.collector_fence))
  }
  if self.now_ms >= rec.lease_expires_ms {
    return Err(LeaseExpired(cell=cell_id, expired_at=rec.lease_expires_ms, now_ms=self.now_ms))
  }
  match scratch {
    Some(acct) =>
      match acct.cleanup_commands() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  let next_scratch = match scratch {
    Some(acct) => Some(acct)
    None => rec.scratch_accounting
  }
  if rec.state == Submitted &&
    rec.candidate == Some(candidate_commit) &&
    next_scratch == rec.scratch_accounting {
    return Ok(rec)
  }
  let cand_ref = "refs/candidates/" + cell_id
  let is_resubmit = rec.state == Submitted
  let updated : CellRecord = {
    ..rec,
    state: Submitted,
    candidate: Some(candidate_commit),
    candidate_ref: Some(cand_ref),
    scratch_accounting: next_scratch,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: if is_resubmit { "resubmit_cell" } else { "submit_cell" },
    reason: "candidate=" + candidate_commit + " ref=" + cand_ref,
    dry_run: false,
  })
  Ok(updated)
}

///|
/// Transition `Created | Running -> Abandoned`.
/// - Supervisor may abandon early on observed agent crash/exit failure or per-cell size overflow.
/// - Collector may abandon when lease expired on registry clock OR control group has no processes (Row 7).
pub fn CellRegistry::mark_abandoned(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  reason : String,
) -> Result[CellRecord, CellError] {
  if role != Supervisor && role != Collector {
    return Err(UnauthorizedRole(role~, action="mark_abandoned"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Abandoned {
    return Ok(rec)
  }
  match rec.state {
    Created | Running => ()
    _ => return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Abandoned))
  }
  let updated : CellRecord = {
    ..rec,
    state: Abandoned,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: "mark_abandoned",
    reason,
    dry_run: false,
  })
  Ok(updated)
}

///|
/// Optional retention hold for debugging a failed/abandoned cell (Sec 9, p.13).
pub fn CellRegistry::set_debug_hold(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  hold_duration_ms : Int64,
) -> Result[CellRecord, CellError] {
  if role != Supervisor && role != Collector {
    return Err(UnauthorizedRole(role~, action="set_debug_hold"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Reclaimed {
    return Err(InvalidTransition(cell=cell_id, from=Reclaimed, to=Reclaimed))
  }
  let updated : CellRecord = {
    ..rec,
    hold_expires_ms: Some(self.now_ms + hold_duration_ms),
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  Ok(updated)
}

///|
/// Collector atomically claims exclusive monotonic ownership BEFORE signaling any process
/// or mutating any filesystem/ref state (P1-02 / C10).
/// - A second collector CANNOT displace an active non-expired collector owner even with the
///   current `expected_version`.
/// - Takeover by a different collector requires BOTH an expired collector lease
///   (`now_ms >= collector_lease_expires_ms`) AND explicit `takeover=true`.
pub fn CellRegistry::claim_for_reclaim(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  collector_id : String,
  reason : String,
  collector_lease_ms? : Int64 = 60_000L,
  takeover? : Bool = false,
) -> Result[CellRecord, CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="claim_for_reclaim"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Reclaimed {
    return Ok(rec)
  }
  let is_live_state = rec.state == Created || rec.state == Running
  let has_other_owner = match rec.collector_owner {
    Some(cur_owner) => cur_owner != collector_id
    None => false
  }
  let next_state : CellState = match rec.state {
    Created | Running =>
      if self.now_ms < rec.lease_expires_ms {
        return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Abandoned))
      } else {
        Abandoned
      }
    Submitted | Abandoned | Sealed => rec.state
    Reclaimed => Reclaimed
  }
  if !@proofs.can_reclaim_cell(
      is_live_state,
      rec.lease_expires_ms,
      self.now_ms,
      has_other_owner,
      rec.collector_lease_expires_ms,
      takeover,
    ) {
    return Err(
      CollectorFenceMismatch(
        cell=cell_id,
        expected=rec.collector_fence + 1L,
        actual=rec.collector_fence,
      ),
    )
  }
  let ttl = if collector_lease_ms > 0L { collector_lease_ms } else { 1L }
  let next_fence = @proofs.next_collector_fence(rec.collector_fence)
  let reclaim_start = match rec.reclaim_started_ms {
    Some(t) => Some(t)
    None => Some(self.now_ms)
  }
  let updated : CellRecord = {
    ..rec,
    state: next_state,
    collector_owner: Some(collector_id),
    collector_fence: next_fence,
    collector_lease_expires_ms: self.now_ms + ttl,
    reclaim_started_ms: reclaim_start,
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: "claim_for_reclaim",
    reason: "collector=" + collector_id + " fence=" + updated.collector_fence.to_string() + " " + reason,
    dry_run: false,
  })
  Ok(updated)
}

///|
/// Only Collector transitions `Submitted | Abandoned -> Sealed` (Sec 7 p.9, P0-12 / P1-02).
/// Requires:
/// - Active collector fence (`expected_fence == rec.collector_fence` and `collector_fence > 0`)
/// - Positive process-termination observation (`ConfirmedAbsent | ConfirmedEmpty`; rejects `Populated` and `ObservationError`!).
/// Idempotent if already `Sealed`.
pub fn CellRegistry::seal_cell(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  expected_fence : Int64,
  obs : CgroupObservation,
  salvage_ref : String?,
  reason : String,
) -> Result[CellRecord, CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="seal_cell"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Sealed {
    return Ok(rec)
  }
  if expected_fence <= 0L || rec.collector_fence != expected_fence {
    return Err(CollectorFenceMismatch(cell=cell_id, expected=expected_fence, actual=rec.collector_fence))
  }
  match obs {
    ConfirmedAbsent | ConfirmedEmpty => ()
    Populated(_) => return Err(ProcessesStillAlive(cell=cell_id))
    ObservationError(detail) => return Err(ProcessObservationError(cell=cell_id, detail~))
  }
  match rec.state {
    Submitted | Abandoned => ()
    Created | Running =>
      if self.now_ms < rec.lease_expires_ms {
        return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Sealed))
      }
    Sealed | Reclaimed =>
      return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Sealed))
  }
  let final_salvage_ref : String? = match salvage_ref {
    Some(r) => Some(r)
    None => rec.salvage_ref
  }
  let salvage_exp : Int64? = match final_salvage_ref {
    Some(_) =>
      match rec.salvage_expires_ms {
        Some(exp) => Some(exp)
        None => Some(self.now_ms + self.config.salvage_ttl_ms)
      }
    None => rec.salvage_expires_ms
  }
  let updated : CellRecord = {
    ..rec,
    state: Sealed,
    salvage_ref: final_salvage_ref,
    salvage_expires_ms: salvage_exp,
    sealed_ms: Some(self.now_ms),
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: "seal_cell",
    reason,
    dry_run: false,
  })
  Ok(updated)
}

///|
/// Only Collector transitions `Sealed -> Reclaimed` (Sec 7 p.9, Sec 9 step 8).
/// Requires matching collector fence. Point of no return for files. Idempotent if already `Reclaimed`.
pub fn CellRegistry::mark_reclaimed(
  self : CellRegistry,
  role : CellRole,
  cell_id : String,
  expected_version : Int64,
  expected_fence : Int64,
  reason : String,
  scratch? : ScratchAccounting? = None,
) -> Result[CellRecord, CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="mark_reclaimed"))
  }
  let rec = match self.load_cas(cell_id, expected_version) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  if rec.state == Reclaimed {
    return Ok(rec)
  }
  if expected_fence <= 0L || rec.collector_fence != expected_fence {
    return Err(CollectorFenceMismatch(cell=cell_id, expected=expected_fence, actual=rec.collector_fence))
  }
  if rec.state != Sealed {
    return Err(InvalidTransition(cell=cell_id, from=rec.state, to=Reclaimed))
  }
  match scratch {
    Some(acct) =>
      match acct.cleanup_commands() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  let next_scratch = match scratch {
    Some(acct) => Some(acct)
    None => rec.scratch_accounting
  }
  let latency = @proofs.reclaim_duration_ms(
    self.now_ms,
    rec.reclaim_started_ms.unwrap_or(0L),
    rec.sealed_ms.unwrap_or(0L),
  )
  self.reclaim_latencies_ms.push(latency)
  let updated : CellRecord = {
    ..rec,
    state: Reclaimed,
    disk_bytes: 0L,
    scratch_accounting: next_scratch,
    reclaimed_ms: Some(self.now_ms),
    updated_ms: self.now_ms,
    version: rec.version + 1L,
  }
  self.records.set(cell_id, updated)
  self.audit_log.push({
    timestamp_ms: self.now_ms,
    cell: cell_id,
    role,
    action: "mark_reclaimed",
    reason,
    dry_run: false,
  })
  Ok(updated)
}

///|
/// Sweep expired leases on the registry clock, marking them `Abandoned` (Collector role).
pub fn CellRegistry::expire_leases(
  self : CellRegistry,
  role : CellRole,
) -> Result[Array[String], CellError] {
  if role != Collector {
    return Err(UnauthorizedRole(role~, action="expire_leases"))
  }
  if !self.healthy {
    return Err(RegistryUnreachable("collector refuses lease expiry while registry unhealthy"))
  }
  let expired : Array[String] = []
  let ids : Array[String] = []
  self.records.each(fn(k, _v) { ids.push(k) })
  let mut i = 0
  while i < ids.length() {
    let cid = ids[i]
    match self.records.get(cid) {
      Some(rec) =>
        match rec.state {
          Created | Running =>
            if self.now_ms >= rec.lease_expires_ms {
              match self.mark_abandoned(Collector, cid, rec.version, "lease_expired_on_registry_clock") {
                Ok(_) => expired.push(cid)
                Err(_) => ()
              }
            }
          _ => ()
        }
      None => ()
    }
    i = i + 1
  }
  Ok(expired)
}
