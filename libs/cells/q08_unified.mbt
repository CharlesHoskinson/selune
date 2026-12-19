///|
/// Silverfire Q08 unified `Cell` projection, total typed plan<->runtime state
/// map, write-lease fencing, and global-CRITICAL repair-slot uniqueness for
/// `hoskinson/agentic_cells` (`Q08-01`..`Q08-04`, `Q08-11`, `Q08-29`).
///
/// Directly invokes `moon prove`-verified kernels in `@proofs`:
///   - `@proofs.q08_cell_state_pair_allowed`
///   - `@proofs.q08_write_lease_fenced`
///   - `@proofs.q08_repair_slot_available`
///   - `@proofs.next_collector_fence`

///|
/// Five-state coordinator plan lifecycle matching `hoskinson/selune_coordinator::CellState` (`Q08-01`).
#derive(Eq, Debug)
pub(all) enum PlanCellState {
  Idle
  Active
  Done
  Hung
  Killed
}

///|
pub fn PlanCellState::as_wire_string(self : PlanCellState) -> String {
  match self {
    Idle => "idle"
    Active => "active"
    Done => "done"
    Hung => "hung"
    Killed => "killed"
  }
}

///|
pub fn PlanCellState::from_wire_string(s : String) -> PlanCellState? {
  match s {
    "idle" => Some(Idle)
    "active" => Some(Active)
    "done" => Some(Done)
    "hung" => Some(Hung)
    "killed" => Some(Killed)
    _ => None
  }
}

///|
pub fn PlanCellState::to_code(self : PlanCellState) -> Int32 {
  match self {
    Idle => 0
    Active => 1
    Done => 2
    Hung => 3
    Killed => 4
  }
}

///|
/// Encodes runtime `CellState` into the integer code used by proved Q08 kernels.
pub fn runtime_state_code(state : CellState) -> Int32 {
  match state {
    Created => 0
    Running => 1
    Submitted => 2
    Abandoned => 3
    Sealed => 4
    Reclaimed => 5
  }
}

///|
/// Total typed map relating every `PlanCellState` to its allowed runtime `CellState`s (`Q08-02`).
pub fn allowed_runtime_states_for_plan(
  plan_state : PlanCellState,
) -> Array[CellState] {
  match plan_state {
    Idle => [Created]
    Active => [Created, Running, Submitted, Sealed, Reclaimed]
    Done => [Submitted, Sealed, Reclaimed]
    Hung => [Created, Running, Abandoned, Sealed, Reclaimed]
    Killed => [Abandoned, Sealed, Reclaimed]
  }
}

///|
/// Returns `true` iff `(plan_state, runtime_state)` is allowed by the total typed
/// cell state map. Directly invokes proved kernel `@proofs.q08_cell_state_pair_allowed` (`Q08-02`, `Q08-29`).
pub fn plan_runtime_pair_allowed(
  plan_state : PlanCellState,
  runtime_state : CellState,
) -> Bool {
  @proofs.q08_cell_state_pair_allowed(
    plan_state.to_code(),
    runtime_state_code(runtime_state),
  )
}

///|
/// Unified `Cell` record holding `cell_id`, `plan_state`, and `runtime_state`
/// as separate typed fields (`Q08-01`).
#derive(Eq, Debug)
pub(all) struct UnifiedCell {
  cell_id : String
  plan_state : PlanCellState
  runtime_state : CellState
  owned_paths : Array[String]
  repair_for : String?
  write_lease_fence : Int64
  approved_audit : Bool
  replay_matched : Bool
}

///|
/// Validates a `UnifiedCell` record (`Q08-01`..`Q08-04`).
pub fn validate_unified_cell(cell : UnifiedCell) -> Result[Unit, CellError] {
  if cell.cell_id.length() == 0 {
    return Err(UsageError("cell_id must be non-empty"))
  }
  if cell.write_lease_fence < 0L {
    return Err(UsageError("write_lease_fence must be non-negative"))
  }
  if !plan_runtime_pair_allowed(cell.plan_state, cell.runtime_state) {
    return Err(
      AdmissionRejected(
        reason="disallowed (plan_state, runtime_state) pair: (" +
          cell.plan_state.as_wire_string() +
          ", " +
          cell.runtime_state.as_wire_string() +
          ")",
      ),
    )
  }
  if cell.plan_state == Done && (!cell.approved_audit || !cell.replay_matched) {
    return Err(
      ValidationRequired(
        "cell cannot enter Done without APPROVED audit and matching ReplayVerifier replay",
      ),
    )
  }
  Ok(())
}

///|
/// Projects a live runtime `CellRecord` from `CellRegistry` into a validated
/// `UnifiedCell` carrying both plan state and runtime state (`Q08-01`, `Q08-02`).
pub fn CellRegistry::project_unified_cell(
  self : CellRegistry,
  cell_id : String,
  plan_state : PlanCellState,
  owned_paths? : Array[String] = [],
  repair_for? : String? = None,
  approved_audit? : Bool = false,
  replay_matched? : Bool = false,
) -> Result[UnifiedCell, CellError] {
  let rec = match self.get(cell_id) {
    Some(r) => r
    None => return Err(CellNotFound(cell_id))
  }
  let unified : UnifiedCell = {
    cell_id: rec.cell,
    plan_state,
    runtime_state: rec.state,
    owned_paths,
    repair_for,
    write_lease_fence: rec.collector_fence,
    approved_audit,
    replay_matched,
  }
  match validate_unified_cell(unified) {
    Err(e) => Err(e)
    Ok(_) => Ok(unified)
  }
}

///|
/// Monotonic write-lease fence guarding a cell's write grant across hangs,
/// reassignments, and collector takeovers (`Q08`, `Q08-29`).
#derive(Eq, Debug)
pub(all) struct WriteLeaseFence {
  cell_id : String
  active_fence : Int64
  write_grant_live : Bool
}

///|
pub fn WriteLeaseFence::new(cell_id : String) -> WriteLeaseFence {
  { cell_id, active_fence: 1L, write_grant_live: true }
}

///|
/// Advances the fence monotonically via proved kernel `@proofs.next_collector_fence`,
/// permanently fencing any prior holder.
pub fn WriteLeaseFence::advance(self : WriteLeaseFence) -> WriteLeaseFence {
  {
    ..self,
    active_fence: @proofs.next_collector_fence(self.active_fence),
    write_grant_live: true,
  }
}

///|
/// Revokes the active write grant while advancing the fence token.
pub fn WriteLeaseFence::revoke(self : WriteLeaseFence) -> WriteLeaseFence {
  {
    ..self,
    active_fence: @proofs.next_collector_fence(self.active_fence),
    write_grant_live: false,
  }
}

///|
/// Authorizes a write carrying `presented_fence` via proved kernel
/// `@proofs.q08_write_lease_fenced` (`Q08-29`).
pub fn WriteLeaseFence::authorize_write(
  self : WriteLeaseFence,
  presented_fence : Int64,
) -> Result[Unit, CellError] {
  if presented_fence < 0L || self.active_fence < 0L {
    return Err(
      CollectorFenceMismatch(
        cell=self.cell_id,
        expected=self.active_fence,
        actual=presented_fence,
      ),
    )
  }
  if !@proofs.q08_write_lease_fenced(
    presented_fence,
    self.active_fence,
    self.write_grant_live,
  ) {
    return Err(
      CollectorFenceMismatch(
        cell=self.cell_id,
        expected=self.active_fence,
        actual=presented_fence,
      ),
    )
  }
  Ok(())
}

///|
/// Enforces single repair-cell uniqueness under a global CRITICAL finding via
/// proved kernel `@proofs.q08_repair_slot_available` (`Q08-11`, `Q08-29`).
pub fn admit_global_repair_slot(
  is_global_critical : Bool,
  active_repair_count : Int32,
  has_valid_ruling : Bool,
) -> Result[Unit, CellError] {
  if active_repair_count < 0 {
    return Err(AdmissionRejected(reason="negative active_repair_count"))
  }
  if !@proofs.q08_repair_slot_available(
    is_global_critical,
    active_repair_count,
    has_valid_ruling,
  ) {
    return Err(
      AdmissionRejected(
        reason="global CRITICAL repair slot unavailable (requires valid ruling Receipt and active_repair_count == 0)",
      ),
    )
  }
  Ok(())
}
