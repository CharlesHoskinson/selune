///|
/// Silverfire Q08 ordered dispatch engine (Tests 1-5), stop/hold clearing on
/// same tree, invalid arming re-arming, out-of-scope merge holds, and
/// authoritative coordinator internal clock (`Q08-08`..`Q08-23`, `Q08-27`, `Q08-29`).

///|
/// Expiring ruling Receipt authorizing either a single designated repair cell
/// under Test 3 (global CRITICAL) or release of an out-of-scope merge hold (`Q08-11`, `Q08-23`).
#derive(Eq, Debug)
pub(all) struct RulingReceipt {
  receipt_id : String
  finding_id : String
  designated_cell_id : String
  owned_paths : Array[String]
  tree_oid : String
  expires_at_s : Int64
}

///|
/// Verified Warden tick Receipt constructed exclusively by decoding SHA-256-checked
/// raw JSON bytes via `parse_verified_tick_bytes` (`Q08-14`, `Q08-15`, `Q08-19`).
#derive(Eq, Debug)
pub struct TickReceipt {
  tick_id : String
  started_at_s : Int64
  finished_at_s : Int64
  tree_oid : String
  toolchain_digest : String
  raw_bytes : String
  expected_sha256 : String
  host_stop_present : Bool
  findings : Array[UnifiedWardenFinding]
}

///|
/// Authoritative coordinator clock provider (`Q08-27`).
/// Live production engines bind `HostClock` backed by the host POSIX epoch clock;
/// simulated clocks are strictly isolated to package-private test fixtures and
/// explicit offline snapshot audits.
pub(open) trait ClockSource {
  now_epoch_s(Self) -> Result[Int64, String]
}

///|
/// Coordinator-owned live wall-clock provider backed by `host_unix_epoch_s()`.
pub struct HostClock {
  priv _tag : Unit
}

///|
pub fn HostClock::new() -> HostClock {
  { _tag: () }
}

///|
pub impl ClockSource for HostClock with now_epoch_s(_self) {
  host_unix_epoch_s()
}

///|
/// Tick-0 Warden arming Receipt constructed exclusively by decoding SHA-256-checked
/// nested `selune-coordinator-tick0/2` JSON + referenced `selune.warden.tick.v1`
/// report bytes via `lint_tick0_receipt_json` (`Q08-10`, `Q08-16`, `Q08-24`).
#derive(Eq, Debug)
pub struct Tick0Receipt {
  schema : String
  run_id : String
  warden_id : String
  observed_at_s : Int64
  tree_oid : String
  tick_report_path : String
  tick_report_sha256 : String
  scope : String
  raw_bytes : String
  recorded_sha256 : String
  gate_pass : Bool
  critical_count : Int32
  high_count : Int32
  dirty_count : Int32
}

///|
/// Exact deciding outcome of the ordered 5-test dispatch predicate (`Q08-08`..`Q08-13`).
#derive(Eq, Debug)
pub(all) enum DispatchReason {
  DeniedHostStop
  DeniedInvalidArming
  DeniedGlobalCritical(finding_id~ : String)
  DeniedScopedHold(finding_id~ : String)
  AllowedGlobalRepair(finding_id~ : String, ruling_id~ : String)
  AllowedScopedRepair(finding_id~ : String)
  AllowedNormal
}

///|
#derive(Eq, Debug)
pub(all) struct DispatchDecision {
  allowed : Bool
  deciding_test : Int32
  reason : DispatchReason
  cell_id : String
}

///|
/// Decision for merge gating under out-of-scope CRITICAL/HIGH findings (`Q08-22`, `Q08-23`).
#derive(Eq, Debug)
pub(all) struct MergeHoldDecision {
  allowed : Bool
  holding_finding_ids : Array[String]
  reason : String
}

///|
/// Stateful Q08 coordinator engine owning its own authoritative monotonic Int64
/// clock (`Q08-27`), unified `Cell` map (`Q08-01`..`Q08-04`), check registry
/// (`Q08-05`..`Q08-07`), ordered dispatch evaluator (`Q08-08`..`Q08-13`),
/// same-tree clearing (`Q08-14`..`Q08-16`), and out-of-scope merge holds (`Q08-22`, `Q08-23`).
pub struct CoordinatorEngine {
  priv clock_source : &ClockSource
  priv mut last_observed_clock_s : Int64
  registry : CheckRegistry
  tree_oid : String
  toolchain_digest : String
  priv mut host_stop : Bool
  priv mut host_stop_opened_at_s : Int64
  priv mut arming_valid : Bool
  priv mut arming_invalidated_at_s : Int64
  priv mut warden_live : Bool
  priv mut warden_last_heartbeat_s : Int64
  priv used_tick0_sha256s : Map[String, Bool]
  cells : Map[String, UnifiedCell]
  priv open_findings : Array[UnifiedWardenFinding]
  priv finding_opened_at_s : Map[String, Int64]
  priv rulings : Array[RulingReceipt]
  priv mut active_global_repair_cell : String?
}

///|
/// Package-private constructor taking an injected `ClockSource` for whitebox
/// tests ONLY. Public callers MUST use `CoordinatorEngine::new`, which binds
/// `HostClock::new()` directly (`Q08-27`).
fn CoordinatorEngine::new_with_clock_for_test(
  registry : CheckRegistry,
  tree_oid : String,
  toolchain_digest : String,
  clock_source : &ClockSource,
) -> Result[CoordinatorEngine, String] {
  if !is_git_oid(tree_oid) {
    return Err("tree_oid must be a valid 40..64-hex git OID")
  }
  if !is_sha256(toolchain_digest) {
    return Err("toolchain_digest must be a valid 64-hex SHA-256")
  }
  let initial_s = match clock_source.now_epoch_s() {
    Ok(t) if t >= 0L => t
    Ok(_) => return Err("clock_source returned negative Int64 epoch seconds")
    Err(e) => return Err("authoritative clock unavailable: " + e)
  }
  Ok({
    clock_source,
    last_observed_clock_s: initial_s,
    registry,
    tree_oid,
    toolchain_digest,
    host_stop: false,
    host_stop_opened_at_s: 0L,
    arming_valid: false,
    arming_invalidated_at_s: 0L,
    warden_live: false,
    warden_last_heartbeat_s: 0L,
    used_tick0_sha256s: Map([]),
    cells: Map([]),
    open_findings: [],
    finding_opened_at_s: Map([]),
    rulings: [],
    active_global_repair_cell: None,
  })
}

///|
/// Constructs a live `CoordinatorEngine` bound exclusively to the coordinator's
/// own authoritative `HostClock` (`Q08-27`). Accepts no caller-supplied clock
/// value and exposes no public clock-mutation or rewind method.
pub fn CoordinatorEngine::new(
  registry : CheckRegistry,
  tree_oid : String,
  toolchain_digest : String,
) -> Result[CoordinatorEngine, String] {
  CoordinatorEngine::new_with_clock_for_test(
    registry,
    tree_oid,
    toolchain_digest,
    HostClock::new(),
  )
}

///|
/// Internal monotonic read of the coordinator's authoritative clock (`Q08-27`).
/// Clamps against backward host clock steps so expired rulings can never be
/// resurrected by a clock rewind, and fails closed if the clock is unavailable.
fn CoordinatorEngine::read_clock_s(
  self : CoordinatorEngine,
) -> Result[Int64, String] {
  match self.clock_source.now_epoch_s() {
    Err(e) => Err(e)
    Ok(t) =>
      if t < 0L {
        Err("authoritative clock returned negative epoch seconds")
      } else if t < self.last_observed_clock_s {
        Ok(self.last_observed_clock_s)
      } else {
        self.last_observed_clock_s = t
        Ok(t)
      }
  }
}

///|
/// Reads the coordinator's own authoritative monotonic Int64 epoch clock (`Q08-27`).
pub fn CoordinatorEngine::clock_s(
  self : CoordinatorEngine,
) -> Result[Int64, String] {
  self.read_clock_s()
}

///|
/// Fail-closed one-way host STOP activation (`Q08-09`, `Q08-14`).
/// Host STOP can ONLY be cleared via `process_tick_for_clearing_bytes` with a
/// fresh verified tick.
pub fn CoordinatorEngine::activate_host_stop(self : CoordinatorEngine) -> Unit {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => self.last_observed_clock_s
  }
  if !self.host_stop {
    self.host_stop_opened_at_s = now
  }
  self.host_stop = true
}

///|
/// Fail-closed one-way arming invalidation (`Q08-10`, `Q08-16`).
/// Invalid arming can ONLY be cleared via `rearm_with_tick0_bytes` with a new
/// native-lint-accepted Tick-0 Receipt and a live fresh Warden.
pub fn CoordinatorEngine::invalidate_arming(self : CoordinatorEngine) -> Unit {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => self.last_observed_clock_s
  }
  self.arming_valid = false
  self.arming_invalidated_at_s = now
}

///|
/// Fail-closed one-way Warden down transition (`Q08-10`, `Q08-16`).
/// Immediately marks Warden down and invalidates arming.
pub fn CoordinatorEngine::mark_warden_down(self : CoordinatorEngine) -> Unit {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => self.last_observed_clock_s
  }
  self.warden_live = false
  self.arming_valid = false
  self.arming_invalidated_at_s = now
}

///|
/// Records a live Warden heartbeat at the coordinator's authoritative clock (`Q08-10`, `Q08-16`).
/// Never restores `arming_valid`; if Warden was previously down or its prior
/// heartbeat had already expired (`> 300s`), arming stays latched invalid until
/// a new Tick-0 Receipt is verified via `rearm_with_tick0_bytes`.
pub fn CoordinatorEngine::record_warden_heartbeat(
  self : CoordinatorEngine,
) -> Unit {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => {
      self.arming_valid = false
      return
    }
  }
  let had_continuous_fresh_heartbeat = self.warden_live &&
    self.warden_last_heartbeat_s >= 0L &&
    now >= 0L &&
    @proofs.q08_warden_heartbeat_fresh(self.warden_last_heartbeat_s, now)
  if !had_continuous_fresh_heartbeat && self.arming_valid {
    self.arming_valid = false
    self.arming_invalidated_at_s = now
  }
  self.warden_live = true
  self.warden_last_heartbeat_s = now
}

///|
pub fn CoordinatorEngine::is_host_stop(self : CoordinatorEngine) -> Bool {
  self.host_stop
}

///|
pub fn CoordinatorEngine::is_warden_live(self : CoordinatorEngine) -> Bool {
  self.warden_live
}

///|
pub fn CoordinatorEngine::warden_last_heartbeat_s(
  self : CoordinatorEngine,
) -> Int64 {
  self.warden_last_heartbeat_s
}

///|
/// True iff arming is valid, Warden is live, AND the Warden heartbeat is fresh
/// (`now_s - warden_last_heartbeat_s <= 300L` and `<= now_s`, proved by
/// `@proofs.q08_warden_heartbeat_fresh`). Latches invalidation on expiry so a
/// subsequent heartbeat alone cannot re-arm without a new Tick-0 Receipt (`Q08-16`).
pub fn CoordinatorEngine::is_arming_valid(self : CoordinatorEngine) -> Bool {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => {
      self.arming_valid = false
      return false
    }
  }
  let fresh = self.warden_live &&
    self.warden_last_heartbeat_s >= 0L &&
    now >= 0L &&
    @proofs.q08_warden_heartbeat_fresh(self.warden_last_heartbeat_s, now)
  if !fresh && self.arming_valid {
    self.arming_valid = false
    self.arming_invalidated_at_s = now
  }
  self.arming_valid && fresh
}

///|
pub fn CoordinatorEngine::register_cell(
  self : CoordinatorEngine,
  cell : UnifiedCell,
) -> Result[Unit, String] {
  match validate_unified_cell(cell) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.cells.contains(cell.cell_id) {
    return Err("duplicate cell_id: " + cell.cell_id)
  }
  self.cells[cell.cell_id] = cell
  Ok(())
}

///|
pub fn CoordinatorEngine::get_cell(
  self : CoordinatorEngine,
  cell_id : String,
) -> UnifiedCell? {
  self.cells.get(cell_id)
}

///|
pub fn CoordinatorEngine::update_cell_runtime_state(
  self : CoordinatorEngine,
  cell_id : String,
  next_runtime : RuntimeCellState,
) -> Result[UnifiedCell, String] {
  let cell = match self.cells.get(cell_id) {
    Some(c) => c
    None => return Err("unknown cell_id: " + cell_id)
  }
  let updated : UnifiedCell = { ..cell, runtime_state: next_runtime }
  match validate_unified_cell(updated) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.cells[cell_id] = updated
  Ok(updated)
}

///|
pub fn CoordinatorEngine::add_finding(
  self : CoordinatorEngine,
  finding : UnifiedWardenFinding,
) -> Unit {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => self.last_observed_clock_s
  }
  self.open_findings.push(finding)
  self.finding_opened_at_s[finding.finding_id] = now
}

///|
pub fn CoordinatorEngine::add_ruling(
  self : CoordinatorEngine,
  ruling : RulingReceipt,
) -> Unit {
  self.rulings.push(ruling)
}

///|
pub fn CoordinatorEngine::open_finding_ids(
  self : CoordinatorEngine,
) -> Array[String] {
  self.open_findings.map(fn(f) { f.finding_id })
}

///|
/// Evaluates whether `ruling` is unexpired using ONLY the coordinator's own
/// authoritative internal clock (`self.clock_s`). Any `caller_hint_s` value
/// supplied by a caller is strictly ignored (`Q08-27`, `Q08-29`).
pub fn CoordinatorEngine::is_ruling_unexpired(
  self : CoordinatorEngine,
  ruling : RulingReceipt,
  caller_hint_s? : Int64,
) -> Bool {
  let _ = caller_hint_s
  if ruling.expires_at_s < 0L {
    return false
  }
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(_) => return false
  }
  @proofs.q08_ruling_unexpired(ruling.expires_at_s, now)
}

///|
/// True iff `finding.paths` intersects `cell_paths` (or `finding.paths` is empty,
/// which per Q08 affects every cell).
pub fn finding_affects_paths(
  finding_paths : Array[String],
  cell_paths : Array[String],
) -> Bool {
  if finding_paths.is_empty() {
    return true
  }
  for fp in finding_paths {
    let nfp = match normalize_write_claim(fp) {
      Ok(p) => p
      Err(_) => return true
    }
    for cp in cell_paths {
      let ncp = match normalize_write_claim(cp) {
        Ok(p) => p
        Err(_) => return true
      }
      if normalized_paths_overlap(nfp, ncp) {
        return true
      }
    }
  }
  false
}

///|
/// True iff `ruling_paths` covers every path in `target_paths`.
fn ruling_covers_all_paths(
  ruling_paths : Array[String],
  target_paths : Array[String],
) -> Bool {
  if target_paths.is_empty() {
    return !ruling_paths.is_empty()
  }
  for raw_target in target_paths {
    let target = match normalize_write_claim(raw_target) {
      Ok(p) => p
      Err(_) => return false
    }
    if !owns_path(ruling_paths, target) {
      return false
    }
  }
  true
}

///|
fn paths_intersect_nonempty(a : Array[String], b : Array[String]) -> Bool {
  for raw_a in a {
    let na = match normalize_write_claim(raw_a) {
      Ok(p) => p
      Err(_) => return true
    }
    for raw_b in b {
      let nb = match normalize_write_claim(raw_b) {
        Ok(p) => p
        Err(_) => return true
      }
      if normalized_paths_overlap(na, nb) {
        return true
      }
    }
  }
  false
}

///|
fn CoordinatorEngine::find_valid_global_ruling(
  self : CoordinatorEngine,
  cell : UnifiedCell,
  global_critical_findings : Array[UnifiedWardenFinding],
) -> RulingReceipt? {
  if global_critical_findings.is_empty() {
    return None
  }
  let target_fid = match cell.repair_for {
    Some(fid) => fid
    None => return None
  }
  // Every open global CRITICAL finding must match the designated repair finding id
  for f in global_critical_findings {
    if f.finding_id != target_fid {
      return None
    }
  }
  for r in self.rulings {
    if r.finding_id == target_fid &&
      r.designated_cell_id == cell.cell_id &&
      r.tree_oid == self.tree_oid &&
      self.is_ruling_unexpired(r) &&
      ruling_covers_all_paths(r.owned_paths, cell.owned_paths) {
      return Some(r)
    }
  }
  None
}

///|
/// Counts currently active global repair cells (`Active` plan state).
fn CoordinatorEngine::active_global_repair_count(
  self : CoordinatorEngine,
) -> Int32 {
  match self.active_global_repair_cell {
    None => 0
    Some(cid) =>
      match self.cells.get(cid) {
        Some(c) if c.plan_state == Active => 1
        _ => 0
      }
  }
}

///|
/// Strict ordered 5-test dispatch predicate (`Q08-08`..`Q08-13`, `Q08-17`, `Q08-18`,
/// `Q08-21`, `Q08-27`, `Q08-29`).
/// Evaluates Tests 1..5 in exact precedence order by invoking proved kernel
/// `@proofs.q08_dispatch_decision`. Ignores any caller-supplied `caller_hint_s`
/// and uses `self.clock_s` exclusively.
pub fn CoordinatorEngine::evaluate_dispatch(
  self : CoordinatorEngine,
  cell_id : String,
  caller_hint_s? : Int64,
) -> Result[DispatchDecision, String] {
  let _ = caller_hint_s
  match self.read_clock_s() {
    Err(e) => return Err("authoritative clock unavailable: " + e)
    Ok(_) => ()
  }
  let cell = match self.cells.get(cell_id) {
    Some(c) => c
    None => return Err("unknown cell_id: " + cell_id)
  }
  let global_criticals : Array[UnifiedWardenFinding] = []
  let blocking_scoped : Array[UnifiedWardenFinding] = []
  for f in self.open_findings {
    let is_global = f.scope_class.is_global()
    if is_global && f.severity == Critical {
      global_criticals.push(f)
    } else if !is_global &&
      (f.severity == Critical || f.severity == High) &&
      f.in_run_scope.effective_in_scope() &&
      finding_affects_paths(f.paths, cell.owned_paths) {
      blocking_scoped.push(f)
    }
  }
  let has_global_crit = !global_criticals.is_empty()
  let matching_ruling = self.find_valid_global_ruling(cell, global_criticals)
  let global_ruling_valid = !(matching_ruling is None)
  let active_repairs = self.active_global_repair_count()

  let has_scoped = !blocking_scoped.is_empty()
  let mut scoped_repair_all = has_scoped
  let mut first_blocking_scoped_id = ""
  for f in blocking_scoped {
    if cell.repair_for != Some(f.finding_id) {
      scoped_repair_all = false
      if first_blocking_scoped_id.is_empty() {
        first_blocking_scoped_id = f.finding_id
      }
    }
  }

  let code = @proofs.q08_dispatch_decision(
    self.host_stop,
    self.is_arming_valid(),
    has_global_crit,
    global_ruling_valid,
    active_repairs,
    has_scoped,
    scoped_repair_all,
  )
  let decision : DispatchDecision = match code {
    1 => {
      allowed: false,
      deciding_test: 1,
      reason: DeniedHostStop,
      cell_id,
    }
    2 => {
      allowed: false,
      deciding_test: 2,
      reason: DeniedInvalidArming,
      cell_id,
    }
    3 => {
      let fid = if global_criticals.is_empty() {
        ""
      } else {
        global_criticals[0].finding_id
      }
      {
        allowed: false,
        deciding_test: 3,
        reason: DeniedGlobalCritical(finding_id=fid),
        cell_id,
      }
    }
    4 => {
      allowed: false,
      deciding_test: 4,
      reason: DeniedScopedHold(finding_id=first_blocking_scoped_id),
      cell_id,
    }
    5 => {
      let rid = match matching_ruling {
        Some(r) => r.receipt_id
        None => ""
      }
      let fid = if global_criticals.is_empty() {
        ""
      } else {
        global_criticals[0].finding_id
      }
      {
        allowed: true,
        deciding_test: 3,
        reason: AllowedGlobalRepair(finding_id=fid, ruling_id=rid),
        cell_id,
      }
    }
    6 => {
      let fid = if blocking_scoped.is_empty() {
        ""
      } else {
        blocking_scoped[0].finding_id
      }
      {
        allowed: true,
        deciding_test: 4,
        reason: AllowedScopedRepair(finding_id=fid),
        cell_id,
      }
    }
    _ => {
      allowed: true,
      deciding_test: 5,
      reason: AllowedNormal,
      cell_id,
    }
  }
  Ok(decision)
}

///|
/// Evaluates dispatch for `cell_id` and, if allowed, transitions the cell's plan
/// state to `Active` (recording the sole active global repair cell under Test 3).
pub fn CoordinatorEngine::dispatch_cell(
  self : CoordinatorEngine,
  cell_id : String,
  caller_hint_s? : Int64,
) -> Result[DispatchDecision, String] {
  let dec = match self.evaluate_dispatch(cell_id, caller_hint_s?) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  if dec.allowed {
    let now = match self.read_clock_s() {
      Ok(t) => t
      Err(e) => return Err("authoritative clock unavailable: " + e)
    }
    match self.cells.get(cell_id) {
      Some(cell) => {
        let next_cell : UnifiedCell = {
          ..cell,
          plan_state: Active,
          last_progress_s: now,
        }
        match validate_unified_cell(next_cell) {
          Err(e) => return Err(e)
          Ok(_) => self.cells[cell_id] = next_cell
        }
        if dec.deciding_test == 3 {
          self.active_global_repair_cell = Some(cell_id)
        }
      }
      None => ()
    }
  }
  Ok(dec)
}

///|
/// Processes verified raw Warden tick JSON bytes to clear host STOP and/or open
/// findings (`Q08-14`, `Q08-15`, `Q08-19`, `Q08-29`).
/// Decodes ALL tick fields (timestamps, tree, toolchain, host_stop_present,
/// findings) exclusively from SHA-256-verified `raw_tick_json`.
/// Explicitly allows same-tree clearing (`tick.tree_oid == self.tree_oid`).
/// Returns the list of cleared finding ids (and `"HOST_STOP"` if host STOP cleared).
pub fn CoordinatorEngine::process_tick_for_clearing_bytes(
  self : CoordinatorEngine,
  raw_tick_json : String,
  expected_sha256 : String,
  fix_applied_at_s : Int64,
) -> Result[Array[String], String] {
  if fix_applied_at_s < 0L {
    return Err("negative Int64 epoch timestamp in fix_applied_at_s")
  }
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(e) => return Err("authoritative clock unavailable: " + e)
  }
  let tick = match parse_verified_tick_bytes(raw_tick_json, expected_sha256) {
    Ok(t) => t
    Err(e) => return Err("tick verification failed (Q08-14): " + e)
  }
  let bytes_ok = true
  let tree_ok = tick.tree_oid == self.tree_oid
  let tc_ok = tick.toolchain_digest == self.toolchain_digest

  let cleared : Array[String] = []

  // Host STOP clearing (same tree permitted)
  if self.host_stop {
    let host_stop_still_reported = tick.host_stop_present ||
      tick.findings
      .iter()
      .any(fn(f) { f.check_id == "WD-HOST-STOP" || f.check_id == "WD-COORD-DISK" })
    let effective_host_fix_s = if fix_applied_at_s >= self.host_stop_opened_at_s {
      fix_applied_at_s
    } else {
      self.host_stop_opened_at_s
    }
    if @proofs.q08_can_clear_hold(
      tick.started_at_s,
      effective_host_fix_s,
      tick.finished_at_s,
      now,
      bytes_ok,
      tree_ok,
      tc_ok,
      host_stop_still_reported,
    ) {
      self.host_stop = false
      cleared.push("HOST_STOP")
    }
  }

  // Open findings clearing (same tree permitted)
  let remaining : Array[UnifiedWardenFinding] = []
  for open_f in self.open_findings {
    let still_reported = tick.findings
      .iter()
      .any(fn(tf) {
        tf.finding_id == open_f.finding_id ||
        (tf.check_id == open_f.check_id && tf.paths == open_f.paths)
      })
    let opened_at = self.finding_opened_at_s
      .get(open_f.finding_id)
      .unwrap_or(0L)
    let effective_fix_s = if fix_applied_at_s >= opened_at {
      fix_applied_at_s
    } else {
      opened_at
    }
    if @proofs.q08_can_clear_hold(
      tick.started_at_s,
      effective_fix_s,
      tick.finished_at_s,
      now,
      bytes_ok,
      tree_ok,
      tc_ok,
      still_reported,
    ) {
      cleared.push(open_f.finding_id)
    } else {
      remaining.push(open_f)
    }
  }
  self.open_findings.clear()
  for f in remaining {
    self.open_findings.push(f)
  }
  // Release active global repair slot if no open global CRITICAL findings remain
  let any_global_crit = self.open_findings
    .iter()
    .any(fn(f) { f.scope_class.is_global() && f.severity == Critical })
  if !any_global_crit {
    self.active_global_repair_cell = None
  }
  Ok(cleared)
}

///|
/// Re-arms invalid arming using raw bytes of a NEW nested `selune-coordinator-tick0/2`
/// Receipt AND its referenced raw `selune.warden.tick.v1` report bytes accepted by
/// native lint together with a live Warden whose heartbeat is fresh (`<= 300s`)
/// (`Q08-16`, `Q08-24`, `Q08-29`). Same git tree is permitted.
pub fn CoordinatorEngine::rearm_with_tick0_bytes(
  self : CoordinatorEngine,
  raw_receipt_json : String,
  expected_receipt_sha256 : String,
  raw_tick_report_json : String,
) -> Result[Unit, String] {
  let now = match self.read_clock_s() {
    Ok(t) => t
    Err(e) => return Err("cannot clear invalid arming (Q08-16): " + e)
  }
  let warden_live_and_fresh = self.warden_live &&
    self.warden_last_heartbeat_s >= 0L &&
    now >= 0L &&
    @proofs.q08_warden_heartbeat_fresh(self.warden_last_heartbeat_s, now)
  let lint_res = lint_tick0_receipt_json(
    raw_receipt_json,
    expected_receipt_sha256,
    raw_tick_report_json,
    self.tree_oid,
    now,
  )
  let (lint_ok, is_new_receipt, err_detail) = match lint_res {
    Err(findings) => {
      let msg = if findings.is_empty() {
        "Tick-0 Receipt rejected by native lint"
      } else {
        findings[0].message
      }
      (false, false, msg)
    }
    Ok(receipt) =>
      if self.used_tick0_sha256s.contains(receipt.recorded_sha256) {
        (
          true,
          false,
          "Tick-0 Receipt SHA-256 was already used; a new Tick-0 Receipt is required",
        )
      } else if receipt.observed_at_s < self.arming_invalidated_at_s {
        (
          true,
          false,
          "Tick-0 Receipt predates arming invalidation; a new Tick-0 Receipt is required",
        )
      } else {
        (true, true, "")
      }
  }
  if !@proofs.q08_can_clear_invalid_arming(
    lint_ok && is_new_receipt,
    warden_live_and_fresh,
  ) {
    if !warden_live_and_fresh {
      return Err(
        "cannot clear invalid arming (Q08-16): live Warden with fresh heartbeat (<= 300s) absent",
      )
    }
    return Err("cannot clear invalid arming (Q08-16): " + err_detail)
  }
  self.arming_valid = true
  self.used_tick0_sha256s[expected_receipt_sha256] = true
  Ok(())
}

///|
/// Evaluates merge admission for `merge_paths` against open out-of-scope
/// `CRITICAL` or `HIGH` findings (`Q08-22`, `Q08-23`, `Q08-27`, `Q08-29`).
/// Ignores any caller-supplied `caller_hint_s` and uses `self.clock_s` exclusively.
pub fn CoordinatorEngine::evaluate_merge(
  self : CoordinatorEngine,
  merge_paths : Array[String],
  caller_hint_s? : Int64,
) -> MergeHoldDecision {
  let _ = caller_hint_s
  let holding : Array[String] = []
  for f in self.open_findings {
    if f.in_run_scope == OutOfScope &&
      (f.severity == Critical || f.severity == High) &&
      !f.paths.is_empty() &&
      paths_intersect_nonempty(f.paths, merge_paths) {
      let mut released = false
      for r in self.rulings {
        let matches_finding = r.finding_id == f.finding_id
        let matches_tree = r.tree_oid == self.tree_oid
        let unexpired = self.is_ruling_unexpired(r)
        let covers_paths = ruling_covers_all_paths(r.owned_paths, merge_paths)
        if @proofs.q08_can_release_merge_hold(
          false,
          matches_finding,
          matches_tree,
          unexpired,
          covers_paths,
        ) {
          released = true
          break
        }
      }
      if !released {
        holding.push(f.finding_id)
      }
    }
  }
  if holding.is_empty() {
    { allowed: true, holding_finding_ids: [], reason: "merge allowed" }
  } else {
    {
      allowed: false,
      holding_finding_ids: holding,
      reason: "merge held by out-of-scope CRITICAL/HIGH finding without fix or unexpired tree-bound ruling Receipt",
    }
  }
}

///|
/// Closes a cell in the engine enforcing `Q08-03` (APPROVED audit) and
/// `Q08-04` (matching ReplayVerifier replay).
pub fn CoordinatorEngine::close_cell(
  self : CoordinatorEngine,
  cell_id : String,
  audit : AuditApproval,
  verifier : &ReplayVerifier,
) -> Result[UnifiedCell, String] {
  let cell = match self.cells.get(cell_id) {
    Some(c) => c
    None => return Err("unknown cell_id: " + cell_id)
  }
  match
    close_unified_cell_with_verifier(
      cell,
      audit,
      verifier,
      self.tree_oid,
      self.toolchain_digest,
    ) {
    Err(e) => Err(e)
    Ok(closed) => {
      self.cells[cell_id] = closed
      if self.active_global_repair_cell == Some(cell_id) {
        self.active_global_repair_cell = None
      }
      Ok(closed)
    }
  }
}
