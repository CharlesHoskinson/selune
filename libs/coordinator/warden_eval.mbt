///|
fn coord_finding(
  code : String,
  severity : FindingSeverity,
  message : String,
) -> CoordFinding {
  { code, severity, message, }
}

///|
fn is_sha256(value : String) -> Bool {
  if value.length() != 64 {
    return false
  }
  for i in 0..<value.length() {
    let c = value[i].to_int()
    if !((48 <= c && c <= 57) || (97 <= c && c <= 102)) {
      return false
    }
  }
  value != "0000000000000000000000000000000000000000000000000000000000000000"
}

///|
fn healthy_warden_i64(gp : Gameplan, now_s : Int64) -> Bool {
  gp.warden_armed_tick0 &&
  is_sha256(gp.tick0_receipt_sha256) &&
  now_s >= 0L &&
  gp.cells
  .iter()
  .any(fn(cell) {
    cell.role == Warden &&
    cell.state == Active &&
    cell.last_progress_s >= 0L &&
    @proofs.q08_warden_heartbeat_fresh(cell.last_progress_s, now_s)
  })
}

///|
fn honest_positive(t : TaskRecord) -> Bool {
  t.has_positive_control &&
  t.claimed_verdict.is_positive() &&
  !(t.claimed_tier == L0Empirical && t.claimed_verdict == Proved) &&
  evidence_tier_allows_claim(t.observed_tier, t.claimed_tier) &&
  evidence_verdict_allows_claim(
    t.observed_tier,
    t.observed_verdict,
    t.claimed_verdict,
  )
}

///|
fn formal_tool_key(name : String) -> String {
  if name == "moon prove" {
    "moon-prove"
  } else {
    name
  }
}

///|
fn actual_ram_safe(gp : Gameplan) -> Bool {
  let budget = gp.host_budget
  if budget.free_ram_mb < 0 || budget.per_cell_cap_mb <= 0 {
    return false
  }
  let mut remaining = usable_ram_mb(budget.free_ram_mb)
  for cell in gp.cells {
    if cell.state == Killed || cell.state == Done {
      continue
    }
    let cap = cell.memory_cap_mb
    if cap <= 0 || cap > budget.per_cell_cap_mb || cap > remaining {
      return false
    }
    remaining = remaining - cap
  }
  true
}

///|
/// Checks declarations before the live Warden starts.
pub fn lint_gameplan(gp : Gameplan) -> Array[CoordFinding] {
  let findings = check_disjoint_ownership(gp)
  let (_, dag) = check_task_dag(gp)
  for f in dag {
    findings.push(f)
  }
  if gp.schema != GAMEPLAN_SCHEMA ||
    !valid_identity(gp.run_id) ||
    gp.tasks.is_empty() {
    findings.push(
      coord_finding(
        "WD-COORD-005",
        Critical,
        "Invalid schema, run id or empty task plan",
      ),
    )
  }
  let mut coordinators = 0
  let mut wardens = 0
  let mut workers = 0
  for cell in gp.cells {
    match cell.role {
      Coordinator => coordinators += 1
      Warden => wardens += 1
      Worker => workers += 1
    }
  }
  if coordinators != 1 || wardens != 1 || workers < 1 {
    findings.push(
      coord_finding(
        "WD-COORD-005",
        Critical,
        "Roster needs one coordinator, one Warden and at least one worker",
      ),
    )
  }

  if !actual_ram_safe(gp) {
    findings.push(
      coord_finding(
        "WD-COORD-RAM",
        High,
        "Per-cell caps are invalid or exceed 75% of free RAM",
      ),
    )
  }
  if gp.host_budget.disk_stop_flag || gp.host_budget.disk_avail_gb < 50 {
    findings.push(
      coord_finding(
        "WD-COORD-DISK",
        Critical,
        "Disk STOP or less than 50 GiB available",
      ),
    )
  }

  let inventory : Map[String, Bool] = Map([])
  for tool in gp.installed_formal_tools {
    let name = formal_tool_key(tool)
    if !valid_identity(name) || inventory.contains(name) {
      findings.push(
        coord_finding(
          "WD-COORD-006",
          High,
          "Invalid or duplicate installed tool: " + tool,
        ),
      )
    }
    inventory[name] = true
  }
  let scheduled : Map[String, Bool] = Map([])
  for task in gp.tasks {
    let required : Map[String, Bool] = Map([])
    for tool in task.required_tools {
      let name = formal_tool_key(tool)
      if !inventory.contains(name) || required.contains(name) {
        findings.push(
          coord_finding(
            "WD-COORD-006",
            High,
            "Uninstalled or duplicate required tool for " +
            task.id +
            ": " +
            tool,
          ),
        )
      }
      required[name] = true
      if task.status != Failed {
        scheduled[name] = true
      }
    }
    if !evidence_tier_allows_claim(task.observed_tier, task.claimed_tier) ||
      !evidence_verdict_allows_claim(
        task.observed_tier,
        task.observed_verdict,
        task.claimed_verdict,
      ) ||
      (
        (task.claimed_verdict.is_positive() || task.status == Done) &&
        !honest_positive(task)
      ) {
      findings.push(
        coord_finding(
          "WD-COORD-007",
          Critical,
          "Unsupported evidence or missing positive control for task " + task.id,
        ),
      )
    }
  }
  for tool in gp.installed_formal_tools {
    if !scheduled.contains(formal_tool_key(tool)) {
      findings.push(
        coord_finding(
          "WD-COORD-006",
          High,
          "Installed tool is unscheduled: " + tool,
        ),
      )
    }
  }
  let started = gp.tasks
    .iter()
    .any(fn(t) {
      t.wave >= 1 &&
      (t.status == Running || t.status == Done || t.status == Failed)
    })
  if ((started || gp.warden_armed_tick0) && !is_sha256(gp.tick0_receipt_sha256)) ||
    (started && !gp.warden_armed_tick0) {
    findings.push(
      coord_finding(
        "WD-COORD-003",
        Critical,
        "Wave 1 needs an armed Warden with a Tick-0 digest",
      ),
    )
  }
  findings
}

///|
/// Evaluates a trusted snapshot using `Int64` epoch seconds (supporting post-2038 epochs, `Q08-25`).
/// The host supplies live process and receipt evidence.
pub fn evaluate_coordinator_warden_i64(
  gp : Gameplan,
  now_s : Int64,
) -> AuditReport {
  finish_audit(gp, now_s, lint_gameplan(gp), () => has_dispatchable_work(gp))
}

///|
/// Adds the runtime checks to `findings` and builds the report. The caller
/// supplies the structural findings and the test for dispatchable work, so
/// both gameplan schemas share one evaluator.
fn finish_audit(
  gp : Gameplan,
  now_s : Int64,
  findings : Array[CoordFinding],
  dispatchable : () -> Bool,
) -> AuditReport {
  let mut active_workers = 0
  let mut idle_workers = 0
  let mut lost_workers = 0
  for cell in gp.cells {
    if cell.role == Worker {
      match cell.state {
        Active => active_workers += 1
        Idle => idle_workers += 1
        Hung | Killed => lost_workers += 1
        Done => ()
      }
    }
  }

  let queued = count_unblocked_queued(gp)
  let unfinished = gp.tasks.iter().any(fn(task) { task.status != Done })
  if idle_workers > MAX_IDLE_WORKERS_WITH_BACKLOG && dispatchable() {
    findings.push(
      coord_finding(
        "WD-COORD-001",
        High,
        "More than two idle workers with dispatchable work",
      ),
    )
  }
  if gp.coordinator_direct_edits != 0 ||
    (
      queued > 0 &&
      active_workers == 0 &&
      (idle_workers == 0 || lost_workers > 0)
    ) {
    findings.push(
      coord_finding(
        "WD-COORD-002",
        Critical,
        "Unauthorized coordinator edits or lost worker capacity with ready tasks",
      ),
    )
  }
  if !healthy_warden_i64(gp, now_s) {
    findings.push(
      coord_finding(
        "WD-COORD-003",
        Critical,
        "Active Warden and recent progress with a Tick-0 receipt are required",
      ),
    )
  }

  let hung_cells = detect_hung_cells_i64(gp, now_s)
  for cell in hung_cells {
    findings.push(
      coord_finding(
        "WD-COORD-008",
        High,
        "Worker exceeded the hang cutoff: " + cell,
      ),
    )
  }
  let heartbeat_stale = heartbeat_is_stale_i64(gp, now_s)
  let invalid_clock = now_s < 0L ||
    gp.last_heartbeat_s > now_s ||
    gp.last_heartbeat_s < 0L ||
    gp.cells
    .iter()
    .any(fn(cell) {
      cell.state == Active &&
      (cell.last_progress_s < 0L || cell.last_progress_s > now_s)
    })
  if invalid_clock {
    findings.push(
      coord_finding("WD-COORD-008", High, "Invalid or future runtime timestamp"),
    )
  } else if heartbeat_stale && unfinished {
    findings.push(
      coord_finding(
        "WD-COORD-008",
        Medium,
        "Coordinator heartbeat is older than 300 seconds",
      ),
    )
  }

  let mut critical_count = 0
  let mut high_count = 0
  let mut medium_count = 0
  for f in findings {
    match f.severity {
      Critical => critical_count += 1
      High => high_count += 1
      Medium => medium_count += 1
      Info => ()
    }
  }
  {
    ok: critical_count == 0 && high_count == 0,
    run_id: gp.run_id,
    active_workers,
    idle_workers,
    hung_cells,
    unblocked_queued: queued,
    heartbeat_stale,
    ram_safe: actual_ram_safe(gp),
    critical_count,
    high_count,
    medium_count,
    findings,
  }
}

///|
/// Int32 compatibility wrapper for `evaluate_coordinator_warden_i64` (preserving `libs/warden` compatibility).
pub fn evaluate_coordinator_warden(gp : Gameplan, now_s : Int32) -> AuditReport {
  evaluate_coordinator_warden_i64(gp, now_s.to_int64())
}
