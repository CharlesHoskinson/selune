// Agent Worktree Cells — Core Types, State Enums, Config, and Metrics
// Authoritative spec: Agent_Worktrees_Isolation_GC_Convergence (28 Nov 2026)

///|
/// Six-state cell lifecycle (Sec 7, Fig 2).
/// Every path ends in Reclaimed:
///   Created -> Running -> Submitted | Abandoned -> Sealed -> Reclaimed
/// (A cell stuck in Created whose lease expires can also move to Abandoned.)
#derive(Eq, Debug)
pub(all) enum CellState {
  Created
  Running
  Submitted
  Abandoned
  Sealed
  Reclaimed
}

///|
pub fn CellState::as_wire_string(self : CellState) -> String {
  match self {
    Created => "created"
    Running => "running"
    Submitted => "submitted"
    Abandoned => "abandoned"
    Sealed => "sealed"
    Reclaimed => "reclaimed"
  }
}

///|
pub fn CellState::from_wire_string(s : String) -> CellState? {
  match s {
    "created" => Some(Created)
    "running" => Some(Running)
    "submitted" => Some(Submitted)
    "abandoned" => Some(Abandoned)
    "sealed" => Some(Sealed)
    "reclaimed" => Some(Reclaimed)
    _ => None
  }
}

///|
pub fn CellState::is_terminal(self : CellState) -> Bool {
  match self {
    Reclaimed => true
    _ => false
  }
}

///|
/// Host operating-system switch selecting the hermetic sandbox backend (Sec 5).
/// `Linux` keeps the `systemd-run --user --scope` + `bwrap --unshare-all` + `prlimit` pipeline.
/// `Darwin` selects the macOS Seatbelt backend: `/usr/bin/sandbox-exec -p <profile>`
/// + `/usr/bin/env -i` for the cleared environment (Gap 25 hermetic parity, macOS port).
#derive(Eq, Debug)
pub(all) enum HostOS {
  Linux
  Darwin
}

///|
pub fn HostOS::as_wire_string(self : HostOS) -> String {
  match self {
    Linux => "linux"
    Darwin => "darwin"
  }
}

///|
pub fn HostOS::from_wire_string(s : String) -> HostOS? {
  match s {
    "linux" => Some(Linux)
    "darwin" => Some(Darwin)
    _ => None
  }
}

///|
/// Actors in the cell isolation model (Sec 1, 5, 7, 8, 9).
#derive(Eq, Debug)
pub(all) enum CellRole {
  Agent
  Supervisor
  Queue
  Collector
}

///|
pub fn CellRole::as_wire_string(self : CellRole) -> String {
  match self {
    Agent => "agent"
    Supervisor => "supervisor"
    Queue => "queue"
    Collector => "collector"
  }
}

///|
/// Positive cgroup process-termination observation (P0-12 / F03).
/// NEVER conflates an observation/I/O error with a confirmed empty/dead cgroup.
#derive(Eq, Debug)
pub(all) enum CgroupObservation {
  ConfirmedAbsent
  ConfirmedEmpty
  Populated(Int)
  ObservationError(String)
}

///|
pub fn CgroupObservation::is_confirmed_dead(self : CgroupObservation) -> Bool {
  match self {
    ConfirmedAbsent | ConfirmedEmpty => true
    Populated(_) | ObservationError(_) => false
  }
}

///|
/// Typed lane-end scratch accounting record proving every scratch path created
/// by a cell was either deleted (with measured bytes freed) or explicitly listed
/// as a retained deliverable.
#derive(Eq, Debug)
pub(all) struct ScratchAccounting {
  created_paths : Array[String]
  bytes_created : Int64
  bytes_freed : Int64
  retained_deliverables : Array[String]
}

///|
pub fn ScratchAccounting::empty() -> ScratchAccounting {
  {
    created_paths: [],
    bytes_created: 0L,
    bytes_freed: 0L,
    retained_deliverables: [],
  }
}

///|
fn arr_contains_str(items : Array[String], target : String) -> Bool {
  let mut i = 0
  while i < items.length() {
    if items[i] == target {
      return true
    }
    i = i + 1
  }
  false
}

///|
pub fn ScratchAccounting::validate(
  self : ScratchAccounting,
) -> Result[Unit, CellError] {
  if self.bytes_created < 0L {
    return Err(
      InvalidScratchAccounting(reason="bytes_created must be non-negative"),
    )
  }
  if self.bytes_freed < 0L {
    return Err(
      InvalidScratchAccounting(reason="bytes_freed must be non-negative"),
    )
  }
  if self.bytes_freed > self.bytes_created {
    return Err(
      InvalidScratchAccounting(
        reason="bytes_freed exceeds bytes_created (" +
          self.bytes_freed.to_string() +
          " > " +
          self.bytes_created.to_string() +
          ")",
      ),
    )
  }
  if self.bytes_created > 0L && self.created_paths.length() == 0 {
    return Err(
      InvalidScratchAccounting(
        reason="bytes_created > 0 requires non-empty created_paths",
      ),
    )
  }
  // Validate created_paths are unique literal absolute non-root paths.
  let seen_created : Map[String, Bool] = Map([])
  let mut i = 0
  while i < self.created_paths.length() {
    let p = self.created_paths[i]
    match validate_literal_abs_path_common(p, true) {
      Err(UnsafeRmCommand(reason~)) =>
        return Err(
          InvalidScratchAccounting(reason="invalid created_paths entry: " + reason),
        )
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if seen_created.contains(p) {
      return Err(
        InvalidScratchAccounting(reason="duplicate path in created_paths: " + p),
      )
    }
    seen_created.set(p, true)
    i = i + 1
  }
  // Validate retained_deliverables are unique and form a subset of created_paths.
  let seen_retained : Map[String, Bool] = Map([])
  let mut j = 0
  while j < self.retained_deliverables.length() {
    let d = self.retained_deliverables[j]
    match validate_literal_abs_path_common(d, true) {
      Err(UnsafeRmCommand(reason~)) =>
        return Err(
          InvalidScratchAccounting(
            reason="invalid retained_deliverables entry: " + reason,
          ),
        )
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if seen_retained.contains(d) {
      return Err(
        InvalidScratchAccounting(
          reason="duplicate path in retained_deliverables: " + d,
        ),
      )
    }
    if !seen_created.contains(d) {
      return Err(
        InvalidScratchAccounting(
          reason="retained_deliverables path not present in created_paths: " + d,
        ),
      )
    }
    seen_retained.set(d, true)
    j = j + 1
  }
  let net_retained = self.bytes_created - self.bytes_freed
  if net_retained > 0L && self.retained_deliverables.length() == 0 {
    return Err(
      InvalidScratchAccounting(
        reason="unfreed scratch bytes (" +
          net_retained.to_string() +
          ") require retained_deliverables accounting",
      ),
    )
  }
  if self.retained_deliverables.length() == self.created_paths.length() &&
    self.bytes_freed > 0L {
    return Err(
      InvalidScratchAccounting(
        reason="bytes_freed > 0 when all created_paths are retained deliverables",
      ),
    )
  }
  Ok(())
}

///|
pub fn ScratchAccounting::new(
  created_paths : Array[String],
  bytes_created : Int64,
  bytes_freed : Int64,
  retained_deliverables : Array[String],
) -> Result[ScratchAccounting, CellError] {
  let acct : ScratchAccounting = {
    created_paths,
    bytes_created,
    bytes_freed,
    retained_deliverables,
  }
  match acct.validate() {
    Err(e) => Err(e)
    Ok(_) => Ok(acct)
  }
}

///|
pub fn ScratchAccounting::net_retained_bytes(self : ScratchAccounting) -> Int64 {
  self.bytes_created - self.bytes_freed
}

///|
pub fn ScratchAccounting::deleted_paths(
  self : ScratchAccounting,
) -> Array[String] {
  let out : Array[String] = []
  let mut i = 0
  while i < self.created_paths.length() {
    let p = self.created_paths[i]
    if !arr_contains_str(self.retained_deliverables, p) {
      out.push(p)
    }
    i = i + 1
  }
  out
}

///|
pub fn ScratchAccounting::cleanup_commands(
  self : ScratchAccounting,
) -> Result[Array[String], CellError] {
  match self.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let to_delete = self.deleted_paths()
  let cmds : Array[String] = []
  let mut i = 0
  while i < to_delete.length() {
    let cmd = "rm -rf -- " + posix_single_quote(to_delete[i])
    match validate_rm_command(cmd) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    cmds.push(cmd)
    i = i + 1
  }
  Ok(cmds)
}

///|
/// Typed lane-end completion record binding a finalized cell to its verified
/// `ScratchAccounting` and statically validated literal-path cleanup commands.
#derive(Eq, Debug)
pub(all) struct CellCompletionRecord {
  cell : String
  task : String
  state : CellState
  candidate : String?
  completed_ms : Int64
  scratch : ScratchAccounting
  cleanup_commands : Array[String]
}

///|
/// Registry record for a single cell (Sec 6).
/// State mutations are compare-and-swap on `version`, judged on the registry host clock.
/// `collector_owner` + `collector_fence` atomically fence collectors and renewals before destructive work.
#derive(Eq, Debug)
pub(all) struct CellRecord {
  cell : String
  task : String
  host : String
  path : String
  cgroup : String
  base : String
  state : CellState
  candidate : String?
  candidate_ref : String?
  salvage_ref : String?
  salvage_expires_ms : Int64?
  hold_expires_ms : Int64?
  lease_expires_ms : Int64
  created_ms : Int64
  updated_ms : Int64
  started_ms : Int64?
  cgroup_observed : Bool
  reclaim_started_ms : Int64?
  sealed_ms : Int64?
  reclaimed_ms : Int64?
  disk_bytes : Int64
  scratch_accounting : ScratchAccounting?
  collector_owner : String?
  collector_fence : Int64
  collector_lease_expires_ms : Int64
  version : Int64
}

///|
/// Hub & cell-pool policy configuration (Sec 4, 5, 6, 9).
#derive(Eq, Debug)
pub(all) struct HubConfig {
  hub_path : String
  cells_root : String
  trash_root : String
  golden_worktree : String?
  default_lease_ms : Int64
  renew_interval_ms : Int64
  startup_grace_ms : Int64
  salvage_ttl_ms : Int64
  candidate_orphan_grace_ms : Int64
  gc_prune_expire : String
  high_water_bytes : Int64
  max_cells : Int
  per_cell_max_bytes : Int64
  max_salvage_bytes : Int64
  salvage_exclude_dirs : Array[String]
}

///|
pub fn HubConfig::default(
  hub_path : String,
  cells_root : String,
  trash_root : String,
) -> HubConfig {
  {
    hub_path,
    cells_root,
    trash_root,
    golden_worktree: None,
    default_lease_ms: 600_000L, // 10 minutes (generous lease)
    renew_interval_ms: 60_000L, // 1 minute renewal
    startup_grace_ms: 3_000L, // 3 second startup cgroup grace window (W7.3 / W5.2)
    salvage_ttl_ms: 259_200_000L, // 3 days
    candidate_orphan_grace_ms: 300_000L, // 5 minutes
    gc_prune_expire: "3.days.ago",
    high_water_bytes: 10_737_418_240L, // 10 GiB default cap
    max_cells: 64,
    per_cell_max_bytes: 2_147_483_648L, // 2 GiB per cell
    max_salvage_bytes: 52_428_800L, // 50 MiB salvage cap
    salvage_exclude_dirs: ["_build", "target", ".cell_tmp", ".cell_home", ".cell_objects", ".mooncakes"],
  }
}

///|
pub const DEFAULT_TIMEOUT_MS : Int = 120_000

///|
pub const MIN_TIMEOUT_MS : Int = 1_000

///|
pub const MAX_TIMEOUT_MS : Int = 1_800_000

///|
pub const DEFAULT_TASKS_MAX : Int = 256

///|
pub const MIN_TASKS_MAX : Int = 64

///|
pub const MAX_TASKS_MAX : Int = 2048

///|
/// Configurable validation resource & timeout policy for `land`, `land-batch`, and `run`.
#derive(Eq, Debug)
pub(all) struct ValidationPolicy {
  timeout_ms : Int
  tasks_max : Int
}

///|
pub fn ValidationPolicy::default() -> ValidationPolicy {
  { timeout_ms: DEFAULT_TIMEOUT_MS, tasks_max: DEFAULT_TASKS_MAX }
}

///|
fn parse_strict_positive_int(raw : String) -> Int? {
  if raw.length() == 0 {
    return None
  }
  let mut acc = 0L
  let mut i = 0
  while i < raw.length() {
    let ch = raw[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    acc = acc * 10L + (ch - 48).to_int64()
    if acc > 2_147_483_647L {
      return None
    }
    i = i + 1
  }
  if acc <= 0L {
    return None
  }
  Some(acc.to_int())
}

///|
pub fn validate_timeout_ms(value : Int) -> Result[Int, CellError] {
  if value < MIN_TIMEOUT_MS || value > MAX_TIMEOUT_MS {
    return Err(
      UsageError(
        "--timeout-ms must be an integer in [" +
        MIN_TIMEOUT_MS.to_string() +
        ", " +
        MAX_TIMEOUT_MS.to_string() +
        "], got " +
        value.to_string(),
      ),
    )
  }
  Ok(value)
}

///|
pub fn validate_tasks_max(value : Int) -> Result[Int, CellError] {
  if value < MIN_TASKS_MAX || value > MAX_TASKS_MAX {
    return Err(
      UsageError(
        "--tasks-max must be an integer in [" +
        MIN_TASKS_MAX.to_string() +
        ", " +
        MAX_TASKS_MAX.to_string() +
        "], got " +
        value.to_string(),
      ),
    )
  }
  Ok(value)
}

///|
pub fn parse_timeout_ms(raw : String) -> Result[Int, CellError] {
  match parse_strict_positive_int(raw) {
    Some(v) => validate_timeout_ms(v)
    None =>
      Err(
        UsageError(
          "invalid --timeout-ms '" +
          raw +
          "': expected positive integer in [" +
          MIN_TIMEOUT_MS.to_string() +
          ", " +
          MAX_TIMEOUT_MS.to_string() +
          "]",
        ),
      )
  }
}

///|
pub fn parse_tasks_max(raw : String) -> Result[Int, CellError] {
  match parse_strict_positive_int(raw) {
    Some(v) => validate_tasks_max(v)
    None =>
      Err(
        UsageError(
          "invalid --tasks-max '" +
          raw +
          "': expected positive integer in [" +
          MIN_TASKS_MAX.to_string() +
          ", " +
          MAX_TASKS_MAX.to_string() +
          "]",
        ),
      )
  }
}

///|
pub fn ValidationPolicy::new(
  timeout_ms? : Int = DEFAULT_TIMEOUT_MS,
  tasks_max? : Int = DEFAULT_TASKS_MAX,
) -> Result[ValidationPolicy, CellError] {
  let valid_timeout = match validate_timeout_ms(timeout_ms) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let valid_tasks = match validate_tasks_max(tasks_max) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ timeout_ms: valid_timeout, tasks_max: valid_tasks })
}

///|
pub fn ValidationPolicy::apply_to_sandbox(
  self : ValidationPolicy,
  base? : SandboxPolicy = SandboxPolicy::default(),
) -> SandboxPolicy {
  { ..base, tasks_max: self.tasks_max }
}

///|
/// Per-cell sandbox, rlimit, and cgroup limits (Sec 5, Gap 25 hardened).
#derive(Eq, Debug)
pub(all) struct SandboxPolicy {
  unshare_all : Bool
  unshare_pid : Bool
  unshare_net : Bool
  hostname : String
  memory_max_mb : Int
  memory_swap_max_mb : Int
  tasks_max : Int
  cpu_quota_pct : Int
  enable_rlimits : Bool
  rlimit_nofile : Int
  rlimit_fsize_mb : Int
  rlimit_core_bytes : Int
  readonly_refs : Bool
  hide_sibling_cells : Bool
  hide_held_out_tests : Bool
  moon_home : String?
  extra_ro_binds : Array[String]
}

///|
pub fn SandboxPolicy::default() -> SandboxPolicy {
  {
    unshare_all: true,
    unshare_pid: true,
    unshare_net: true,
    hostname: "cell-sandbox",
    memory_max_mb: 4096,
    memory_swap_max_mb: 512,
    tasks_max: DEFAULT_TASKS_MAX,
    cpu_quota_pct: 200,
    enable_rlimits: true,
    rlimit_nofile: 1024,
    rlimit_fsize_mb: 1024,
    rlimit_core_bytes: 0,
    readonly_refs: true,
    hide_sibling_cells: true,
    hide_held_out_tests: true,
    moon_home: None,
    extra_ro_binds: [],
  }
}

///|
/// Fixed 8-step idempotent reclaim order (Sec 9, p.11).
/// Ordering invariant: Kill -> Salvage -> Unlock -> Quarantine -> Prune -> Delete -> DropRefs -> MarkReclaimed.
#derive(Eq, Debug)
pub(all) enum ReclaimStep {
  KillCgroup
  Salvage
  Unlock
  Quarantine
  PruneMetadata
  DeleteTrash
  DropRefs
  MarkReclaimed
}

///|
pub fn ReclaimStep::order_index(self : ReclaimStep) -> Int {
  match self {
    KillCgroup => 1
    Salvage => 2
    Unlock => 3
    Quarantine => 4
    PruneMetadata => 5
    DeleteTrash => 6
    DropRefs => 7
    MarkReclaimed => 8
  }
}

///|
pub fn ReclaimStep::as_wire_string(self : ReclaimStep) -> String {
  match self {
    KillCgroup => "kill_cgroup"
    Salvage => "salvage"
    Unlock => "unlock"
    Quarantine => "quarantine"
    PruneMetadata => "prune_metadata"
    DeleteTrash => "delete_trash"
    DropRefs => "drop_refs"
    MarkReclaimed => "mark_reclaimed"
  }
}

///|
/// All 7 rows of the bidirectional reconciliation table (Sec 9, p.12).
#derive(Eq, Debug)
pub(all) enum ReconcileKind {
  /// Row 1: Worktree in `git worktree list --porcelain` carrying cell marker, without live lease -> Run reclaim
  OrphanWorktreeMarked
  /// Row 2: Worktree with NO cell marker -> Leave alone and report
  UnmanagedWorktreeUntouched
  /// Row 3: Directory under cells volume without worktree metadata -> Quarantine and delete
  OrphanCellDir
  /// Row 4: Worktree metadata without a directory -> `git worktree prune`
  OrphanWorktreeMeta
  /// Row 5: Control group named for a cell without a live lease -> Kill and remove
  OrphanCgroup
  /// Row 6: `refs/candidates/*` without a queue entry -> Report, then delete after grace period
  OrphanCandidateRef
  /// Row 7: Lease in state `Running` without a control group with processes -> Mark Abandoned
  StaleRunningLease
}

///|
pub fn ReconcileKind::as_wire_string(self : ReconcileKind) -> String {
  match self {
    OrphanWorktreeMarked => "orphan_worktree_marked"
    UnmanagedWorktreeUntouched => "unmanaged_worktree_untouched"
    OrphanCellDir => "orphan_cell_dir"
    OrphanWorktreeMeta => "orphan_worktree_meta"
    OrphanCgroup => "orphan_cgroup"
    OrphanCandidateRef => "orphan_candidate_ref"
    StaleRunningLease => "stale_running_lease"
  }
}

///|
/// Disk-pressure eviction order (Sec 9, p.13).
/// Strict priority: QuarantinedDir < SealedCell < AbandonedCell < DebugHold.
/// Running and Created cells are NEVER evictable.
#derive(Eq, Debug)
pub(all) enum EvictionTier {
  QuarantinedDir
  SealedCell
  AbandonedCell
  DebugHold
}

///|
pub fn EvictionTier::priority(self : EvictionTier) -> Int {
  match self {
    QuarantinedDir => 1
    SealedCell => 2
    AbandonedCell => 3
    DebugHold => 4
  }
}

///|
/// Errors raised/returned by cell registry, collector, and convergence operations.
#derive(Eq, Debug)
pub(all) enum CellError {
  CellNotFound(String)
  CellAlreadyExists(String)
  CasVersionMismatch(cell~ : String, expected~ : Int64, actual~ : Int64)
  UnauthorizedRole(role~ : CellRole, action~ : String)
  InvalidTransition(cell~ : String, from~ : CellState, to~ : CellState)
  InvalidPath(String)
  InvalidRef(String)
  RegistryUnreachable(String)
  AdmissionRejected(reason~ : String)
  LeaseExpired(cell~ : String, expired_at~ : Int64, now_ms~ : Int64)
  StaleHeadCas(expected~ : String, actual~ : String)
  MergeConflict(candidate~ : String, files~ : Array[String])
  ProcessesStillAlive(cell~ : String)
  ProcessObservationError(cell~ : String, detail~ : String)
  CollectorFenceMismatch(cell~ : String, expected~ : Int64, actual~ : Int64)
  ValidationRequired(String)
  ValidationSlotBusy(String)
  TreeMismatch(expected~ : String, actual~ : String)
  UnmanagedWorktreeProtected(path~ : String)
  LiveCellsActive(String)
  UnsafeSystemdArg(reason~ : String)
  UnsafeRmCommand(reason~ : String)
  InvalidScratchAccounting(reason~ : String)
  UsageError(String)
}

///|
/// Audit log entry for every destructive or state-changing step (Sec 9 safety rule 5).
#derive(Eq, Debug)
pub(all) struct AuditEntry {
  timestamp_ms : Int64
  cell : String
  role : CellRole
  action : String
  reason : String
  dry_run : Bool
}

///|
/// Complete Section 11 metrics snapshot.
#derive(Eq, Debug)
pub(all) struct MetricsSnapshot {
  timestamp_ms : Int64
  created_count : Int
  running_count : Int
  submitted_count : Int
  abandoned_count : Int
  sealed_count : Int
  reclaimed_count : Int
  oldest_created_age_ms : Int64
  oldest_running_age_ms : Int64
  oldest_submitted_age_ms : Int64
  oldest_abandoned_age_ms : Int64
  oldest_sealed_age_ms : Int64
  orphans_worktree_marked : Int
  orphans_unmanaged_reported : Int
  orphans_cell_dir : Int
  orphans_worktree_meta : Int
  orphans_cgroup : Int
  orphans_candidate_ref : Int
  orphans_stale_running : Int
  reclaim_count : Int
  reclaim_latency_max_ms : Int64
  reclaim_latency_avg_ms : Int64
  total_disk_bytes : Int64
  high_water_bytes : Int64
  salvage_count : Int
  salvage_bytes : Int64
  hub_size_bytes : Int64
  unreachable_objects : Int
  maintenance_duration_ms : Int64
  worktree_count : Int
  tasks_in_progress : Int
  queue_clean_merges : Int
  queue_textual_conflicts : Int
  queue_validation_failures : Int
}

///|
pub fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < s.length() {
    let ch = s[i].to_int()
    if ch == 34 {
      buf.write_string("\\\"")
    } else if ch == 92 {
      buf.write_string("\\\\")
    } else if ch == 10 {
      buf.write_string("\\n")
    } else if ch == 13 {
      buf.write_string("\\r")
    } else if ch == 9 {
      buf.write_string("\\t")
    } else {
      buf.write_char(ch.unsafe_to_char())
    }
    i = i + 1
  }
  buf.to_string()
}

///|
pub fn json_str(s : String) -> String {
  "\"" + json_escape(s) + "\""
}

///|
pub fn json_opt_str(opt : String?) -> String {
  match opt {
    Some(s) => json_str(s)
    None => "null"
  }
}

///|
pub fn json_opt_i64(opt : Int64?) -> String {
  match opt {
    Some(v) => v.to_string()
    None => "null"
  }
}

///|
pub fn json_str_array(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  let mut i = 0
  while i < items.length() {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(json_str(items[i]))
    i = i + 1
  }
  buf.write_char(']')
  buf.to_string()
}

///|
pub fn ScratchAccounting::to_json(self : ScratchAccounting) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"created_paths\":")
  buf.write_string(json_str_array(self.created_paths))
  buf.write_string(",\"bytes_created\":")
  buf.write_string(self.bytes_created.to_string())
  buf.write_string(",\"bytes_freed\":")
  buf.write_string(self.bytes_freed.to_string())
  buf.write_string(",\"net_retained_bytes\":")
  buf.write_string(self.net_retained_bytes().to_string())
  buf.write_string(",\"retained_deliverables\":")
  buf.write_string(json_str_array(self.retained_deliverables))
  buf.write_string("}")
  buf.to_string()
}

///|
pub fn CellCompletionRecord::to_json(self : CellCompletionRecord) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"cell\":")
  buf.write_string(json_str(self.cell))
  buf.write_string(",\"task\":")
  buf.write_string(json_str(self.task))
  buf.write_string(",\"state\":")
  buf.write_string(json_str(self.state.as_wire_string()))
  buf.write_string(",\"candidate\":")
  buf.write_string(json_opt_str(self.candidate))
  buf.write_string(",\"completed_ms\":")
  buf.write_string(self.completed_ms.to_string())
  buf.write_string(",\"scratch\":")
  buf.write_string(self.scratch.to_json())
  buf.write_string(",\"cleanup_commands\":")
  buf.write_string(json_str_array(self.cleanup_commands))
  buf.write_string("}")
  buf.to_string()
}

///|
pub fn CellRecord::to_json(self : CellRecord) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"cell\":")
  buf.write_string(json_str(self.cell))
  buf.write_string(",\"task\":")
  buf.write_string(json_str(self.task))
  buf.write_string(",\"host\":")
  buf.write_string(json_str(self.host))
  buf.write_string(",\"path\":")
  buf.write_string(json_str(self.path))
  buf.write_string(",\"cgroup\":")
  buf.write_string(json_str(self.cgroup))
  buf.write_string(",\"base\":")
  buf.write_string(json_str(self.base))
  buf.write_string(",\"state\":")
  buf.write_string(json_str(self.state.as_wire_string()))
  buf.write_string(",\"candidate\":")
  buf.write_string(json_opt_str(self.candidate))
  buf.write_string(",\"candidate_ref\":")
  buf.write_string(json_opt_str(self.candidate_ref))
  buf.write_string(",\"salvage_ref\":")
  buf.write_string(json_opt_str(self.salvage_ref))
  buf.write_string(",\"lease_expires_ms\":")
  buf.write_string(self.lease_expires_ms.to_string())
  buf.write_string(",\"created_ms\":")
  buf.write_string(self.created_ms.to_string())
  buf.write_string(",\"version\":")
  buf.write_string(self.version.to_string())
  buf.write_string(",\"disk_bytes\":")
  buf.write_string(self.disk_bytes.to_string())
  buf.write_string(",\"hold_expires_ms\":")
  buf.write_string(json_opt_i64(self.hold_expires_ms))
  buf.write_string(",\"scratch_accounting\":")
  match self.scratch_accounting {
    Some(acct) => buf.write_string(acct.to_json())
    None => buf.write_string("null")
  }
  buf.write_string("}")
  buf.to_string()
}

///|
pub fn MetricsSnapshot::to_json(self : MetricsSnapshot) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"timestamp_ms\":")
  buf.write_string(self.timestamp_ms.to_string())
  buf.write_string(",\"cells_by_state\":{\"created\":")
  buf.write_string(self.created_count.to_string())
  buf.write_string(",\"running\":")
  buf.write_string(self.running_count.to_string())
  buf.write_string(",\"submitted\":")
  buf.write_string(self.submitted_count.to_string())
  buf.write_string(",\"abandoned\":")
  buf.write_string(self.abandoned_count.to_string())
  buf.write_string(",\"sealed\":")
  buf.write_string(self.sealed_count.to_string())
  buf.write_string(",\"reclaimed\":")
  buf.write_string(self.reclaimed_count.to_string())
  buf.write_string("},\"oldest_age_ms\":{\"created\":")
  buf.write_string(self.oldest_created_age_ms.to_string())
  buf.write_string(",\"running\":")
  buf.write_string(self.oldest_running_age_ms.to_string())
  buf.write_string(",\"submitted\":")
  buf.write_string(self.oldest_submitted_age_ms.to_string())
  buf.write_string(",\"abandoned\":")
  buf.write_string(self.oldest_abandoned_age_ms.to_string())
  buf.write_string(",\"sealed\":")
  buf.write_string(self.oldest_sealed_age_ms.to_string())
  buf.write_string("},\"orphans_by_kind\":{\"worktree_marked\":")
  buf.write_string(self.orphans_worktree_marked.to_string())
  buf.write_string(",\"unmanaged_reported\":")
  buf.write_string(self.orphans_unmanaged_reported.to_string())
  buf.write_string(",\"cell_dir\":")
  buf.write_string(self.orphans_cell_dir.to_string())
  buf.write_string(",\"worktree_meta\":")
  buf.write_string(self.orphans_worktree_meta.to_string())
  buf.write_string(",\"cgroup\":")
  buf.write_string(self.orphans_cgroup.to_string())
  buf.write_string(",\"candidate_ref\":")
  buf.write_string(self.orphans_candidate_ref.to_string())
  buf.write_string(",\"stale_running\":")
  buf.write_string(self.orphans_stale_running.to_string())
  buf.write_string("},\"reclaim\":{\"count\":")
  buf.write_string(self.reclaim_count.to_string())
  buf.write_string(",\"max_latency_ms\":")
  buf.write_string(self.reclaim_latency_max_ms.to_string())
  buf.write_string(",\"avg_latency_ms\":")
  buf.write_string(self.reclaim_latency_avg_ms.to_string())
  buf.write_string("},\"disk\":{\"total_bytes\":")
  buf.write_string(self.total_disk_bytes.to_string())
  buf.write_string(",\"high_water_bytes\":")
  buf.write_string(self.high_water_bytes.to_string())
  buf.write_string(",\"hub_size_bytes\":")
  buf.write_string(self.hub_size_bytes.to_string())
  buf.write_string(",\"unreachable_objects\":")
  buf.write_string(self.unreachable_objects.to_string())
  buf.write_string(",\"maintenance_duration_ms\":")
  buf.write_string(self.maintenance_duration_ms.to_string())
  buf.write_string("},\"salvage\":{\"count\":")
  buf.write_string(self.salvage_count.to_string())
  buf.write_string(",\"bytes\":")
  buf.write_string(self.salvage_bytes.to_string())
  buf.write_string("},\"worktree_count\":")
  buf.write_string(self.worktree_count.to_string())
  buf.write_string(",\"tasks_in_progress\":")
  buf.write_string(self.tasks_in_progress.to_string())
  buf.write_string(",\"queue\":{\"clean_merges\":")
  buf.write_string(self.queue_clean_merges.to_string())
  buf.write_string(",\"textual_conflicts\":")
  buf.write_string(self.queue_textual_conflicts.to_string())
  buf.write_string(",\"validation_failures\":")
  buf.write_string(self.queue_validation_failures.to_string())
  buf.write_string("}}")
  buf.to_string()
}
