///|
/// Schema identifier for canonical `gameplan.json` files.
pub const GAMEPLAN_SCHEMA : String = "selune-coordinator-gameplan/1"

///|
/// Maximum idle worker cells permitted while unblocked backfill tasks exist (Invariant 3).
pub const MAX_IDLE_WORKERS_WITH_BACKLOG : Int32 = 2

///|
/// Hang detection cutoff in seconds (30 minutes, Invariant 7).
pub const HANG_CUTOFF_SEC : Int32 = 1800

///|
/// Hang detection cutoff in Int64 seconds (30 minutes, Q08-25).
pub const HANG_CUTOFF_SEC_I64 : Int64 = 1800L

///|
/// Maximum heartbeat age in seconds (5 minutes, Invariant 7).
pub const HEARTBEAT_MAX_AGE_SEC : Int32 = 300

///|
/// Maximum heartbeat age in Int64 seconds (5 minutes, Q08-25).
pub const HEARTBEAT_MAX_AGE_SEC_I64 : Int64 = 300L

///|
/// Non-upgradable L0..L3 verification evidence tiers (Invariant 5).
#derive(Eq, Debug)
pub(all) enum EvidenceTier {
  L0Empirical
  L1BoundedFormal
  L2DeductiveBinary
  L3KernelProof
}

///|
pub fn EvidenceTier::rank(self : EvidenceTier) -> Int32 {
  match self {
    L0Empirical => 0
    L1BoundedFormal => 1
    L2DeductiveBinary => 2
    L3KernelProof => 3
  }
}

///|
pub fn EvidenceTier::to_tag(self : EvidenceTier) -> String {
  match self {
    L0Empirical => "L0"
    L1BoundedFormal => "L1"
    L2DeductiveBinary => "L2"
    L3KernelProof => "L3"
  }
}

///|
pub fn EvidenceTier::from_tag(s : String) -> EvidenceTier? {
  match s {
    "L0" | "L0Empirical" => Some(L0Empirical)
    "L1" | "L1BoundedFormal" => Some(L1BoundedFormal)
    "L2" | "L2DeductiveBinary" => Some(L2DeductiveBinary)
    "L3" | "L3KernelProof" => Some(L3KernelProof)
    _ => None
  }
}

///|
/// Returns `true` iff claiming `claimed` from `observed` obeys the non-upgradable L0..L3 lattice.
pub fn evidence_tier_allows_claim(
  observed : EvidenceTier,
  claimed : EvidenceTier,
) -> Bool {
  claimed.rank() <= observed.rank()
}

///|
/// Exact 10-value honest evidence vocabulary (Invariant 8).
#derive(Eq, Debug)
pub(all) enum EvidenceVerdict {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
pub fn EvidenceVerdict::to_tag(self : EvidenceVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn EvidenceVerdict::from_tag(s : String) -> EvidenceVerdict? {
  match s {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
/// Positive verdicts that may close a gate (never `failed`, `disproved`, `counterexample`, etc.).
pub fn EvidenceVerdict::is_positive(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
/// Numeric strength of a verdict for monotone non-upgradability checks:
/// negative/indeterminate = 0, passed = 1, proved = 2.
pub fn EvidenceVerdict::strength(self : EvidenceVerdict) -> Int32 {
  match self {
    Proved => 2
    Passed => 1
    _ => 0
  }
}

///|
/// Checks whether `claimed` verdict is honest given `observed` verdict and `observed_tier`.
/// Crucially, `L0Empirical` may NEVER claim `Proved` (only `L1..L3` deductive/formal tiers may).
pub fn evidence_verdict_allows_claim(
  observed_tier : EvidenceTier,
  observed : EvidenceVerdict,
  claimed : EvidenceVerdict,
) -> Bool {
  if (observed == Proved || claimed == Proved) && observed_tier == L0Empirical {
    return false
  }
  if claimed == observed {
    return true
  }
  observed == Proved && claimed == Passed
}

///|
#derive(Eq, Debug)
pub(all) enum CellRole {
  Coordinator
  Warden
  Worker
}

///|
pub fn CellRole::to_tag(self : CellRole) -> String {
  match self {
    Coordinator => "coordinator"
    Warden => "warden"
    Worker => "worker"
  }
}

///|
pub fn CellRole::from_tag(s : String) -> CellRole? {
  match s {
    "coordinator" => Some(Coordinator)
    "warden" => Some(Warden)
    "worker" => Some(Worker)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CellState {
  Active
  Idle
  Done
  Hung
  Killed
}

///|
pub fn CellState::to_tag(self : CellState) -> String {
  match self {
    Active => "active"
    Idle => "idle"
    Done => "done"
    Hung => "hung"
    Killed => "killed"
  }
}

///|
pub fn CellState::from_tag(s : String) -> CellState? {
  match s {
    "active" => Some(Active)
    "idle" => Some(Idle)
    "done" => Some(Done)
    "hung" => Some(Hung)
    "killed" => Some(Killed)
    _ => None
  }
}

///|
/// Ordered backfill queue priority (`Q1Defect` always preempts lower priorities).
#derive(Eq, Debug)
pub(all) enum TaskPriority {
  Q1Defect
  Q2Critical
  Q3FormalQa
  Q4Feature
}

///|
pub fn TaskPriority::rank(self : TaskPriority) -> Int32 {
  match self {
    Q1Defect => 1
    Q2Critical => 2
    Q3FormalQa => 3
    Q4Feature => 4
  }
}

///|
pub fn TaskPriority::to_tag(self : TaskPriority) -> String {
  match self {
    Q1Defect => "Q1"
    Q2Critical => "Q2"
    Q3FormalQa => "Q3"
    Q4Feature => "Q4"
  }
}

///|
pub fn TaskPriority::from_tag(s : String) -> TaskPriority? {
  match s {
    "Q1" | "Q1Defect" => Some(Q1Defect)
    "Q2" | "Q2Critical" => Some(Q2Critical)
    "Q3" | "Q3FormalQa" => Some(Q3FormalQa)
    "Q4" | "Q4Feature" => Some(Q4Feature)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TaskStatus {
  Queued
  Running
  Blocked
  Done
  Failed
}

///|
pub fn TaskStatus::to_tag(self : TaskStatus) -> String {
  match self {
    Queued => "queued"
    Running => "running"
    Blocked => "blocked"
    Done => "done"
    Failed => "failed"
  }
}

///|
pub fn TaskStatus::from_tag(s : String) -> TaskStatus? {
  match s {
    "queued" => Some(Queued)
    "running" => Some(Running)
    "blocked" => Some(Blocked)
    "done" => Some(Done)
    "failed" => Some(Failed)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum FindingSeverity {
  Critical
  High
  Medium
  Info
}

///|
pub fn FindingSeverity::to_tag(self : FindingSeverity) -> String {
  match self {
    Critical => "CRITICAL"
    High => "HIGH"
    Medium => "MEDIUM"
    Info => "INFO"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CoordFinding {
  code : String
  severity : FindingSeverity
  message : String
}

///|
#derive(Eq, Debug)
pub(all) struct CellRecord {
  id : String
  role : CellRole
  state : CellState
  write_paths : Array[String]
  assigned_task : String
  last_progress_s : Int64
  memory_cap_mb : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct TaskRecord {
  id : String
  title : String
  wave : Int32
  priority : TaskPriority
  status : TaskStatus
  depends_on : Array[String]
  write_paths : Array[String]
  assigned_cell : String
  observed_tier : EvidenceTier
  claimed_tier : EvidenceTier
  observed_verdict : EvidenceVerdict
  claimed_verdict : EvidenceVerdict
  has_positive_control : Bool
  required_tools : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct HostBudget {
  free_ram_mb : Int32
  per_cell_cap_mb : Int32
  disk_avail_gb : Int32
  disk_stop_flag : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct Gameplan {
  schema : String
  run_id : String
  warden_armed_tick0 : Bool
  tick0_receipt_sha256 : String
  frozen_paths : Array[String]
  last_heartbeat_s : Int64
  coordinator_direct_edits : Int32
  installed_formal_tools : Array[String]
  host_budget : HostBudget
  cells : Array[CellRecord]
  tasks : Array[TaskRecord]
}

///|
#derive(Eq, Debug)
pub(all) struct BackfillDecision {
  task_id : String
  cell_id : String
  priority : TaskPriority
  wave : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct AuditReport {
  ok : Bool
  run_id : String
  active_workers : Int32
  idle_workers : Int32
  hung_cells : Array[String]
  unblocked_queued : Int32
  heartbeat_stale : Bool
  ram_safe : Bool
  critical_count : Int32
  high_count : Int32
  medium_count : Int32
  findings : Array[CoordFinding]
}
