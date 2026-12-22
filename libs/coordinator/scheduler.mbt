///|
/// Overflow-safe host RAM sizing check (`cells * cap_mb * 4 <= free_ram_mb * 3`, 75% ceiling).
pub fn ram_budget_safe(
  active_cells : Int32,
  per_cell_cap_mb : Int32,
  free_ram_mb : Int32,
) -> Bool {
  if active_cells < 0 || per_cell_cap_mb < 0 || free_ram_mb < 0 {
    return false
  }
  @proofs.ram_budget_safe(active_cells, per_cell_cap_mb, free_ram_mb)
}

///|
fn usable_ram_mb(free_ram_mb : Int32) -> Int32 {
  free_ram_mb / 4 * 3 + free_ram_mb % 4 * 3 / 4
}

///|
/// True iff a worker cell has shown no progress for at least 30 minutes (`elapsed_s >= 1800L`, Int64 epoch seconds).
pub fn is_cell_hung_i64(last_progress_s : Int64, now_s : Int64) -> Bool {
  last_progress_s >= 0L &&
  now_s >= last_progress_s &&
  @proofs.q08_hang_cutoff_exact_i64(last_progress_s, now_s)
}

///|
/// Int32 compatibility wrapper for `is_cell_hung_i64`.
pub fn is_cell_hung(last_progress_s : Int32, now_s : Int32) -> Bool {
  last_progress_s >= 0 &&
  now_s >= last_progress_s &&
  @proofs.hang_cutoff_exact(last_progress_s, now_s)
}

///|
/// Detects all non-terminal active cells whose silence meets or exceeds `HANG_CUTOFF_SEC_I64`.
pub fn detect_hung_cells_i64(gp : Gameplan, now_s : Int64) -> Array[String] {
  let hung : Array[String] = []
  for cell in gp.cells {
    if cell.role != Worker {
      continue
    }
    if cell.state == Active && is_cell_hung_i64(cell.last_progress_s, now_s) {
      hung.push(cell.id)
    } else if cell.state == Hung {
      hung.push(cell.id)
    }
  }
  hung
}

///|
/// Int32 compatibility wrapper for `detect_hung_cells_i64`.
pub fn detect_hung_cells(gp : Gameplan, now_s : Int32) -> Array[String] {
  detect_hung_cells_i64(gp, now_s.to_int64())
}

///|
/// True iff the coordinator's 5-minute heartbeat is overdue (`now_s - last_heartbeat_s > 300L`, Int64 epoch seconds).
pub fn heartbeat_is_stale_i64(gp : Gameplan, now_s : Int64) -> Bool {
  gp.last_heartbeat_s < 0L ||
  gp.last_heartbeat_s > now_s ||
  @proofs.q08_heartbeat_overdue_exact_i64(gp.last_heartbeat_s, now_s)
}

///|
/// Int32 compatibility wrapper for `heartbeat_is_stale_i64`.
pub fn heartbeat_is_stale(gp : Gameplan, now_s : Int32) -> Bool {
  heartbeat_is_stale_i64(gp, now_s.to_int64())
}

///|
fn build_done_task_set(gp : Gameplan) -> Map[String, Bool] {
  let done : Map[String, Bool] = Map([])
  for task in gp.tasks {
    if task.status == Done && honest_positive(task) {
      done[task.id] = true
    }
  }
  done
}

///|
/// True iff `task` is `Queued` and every dependency in `depends_on` is `Done`.
pub fn is_task_unblocked(
  task : TaskRecord,
  done_ids : Map[String, Bool],
) -> Bool {
  if task.status != Queued {
    return false
  }
  for dep in task.depends_on {
    if done_ids.get(dep) != Some(true) {
      return false
    }
  }
  true
}

///|
/// Counts all currently unblocked queued backfill tasks.
pub fn count_unblocked_queued(gp : Gameplan) -> Int32 {
  let done_ids = build_done_task_set(gp)
  let mut count = 0
  for task in gp.tasks {
    if is_task_unblocked(task, done_ids) {
      count = count + 1
    }
  }
  count
}

///|
fn task_fits_worker(
  task : TaskRecord,
  cell : CellRecord,
  cells : Array[CellRecord],
) -> Bool {
  if cell.role != Worker || cell.state != Idle {
    return false
  }
  for p in task.write_paths {
    let path = match normalize_write_claim(p) {
      Ok(path) => path
      Err(_) => return false
    }
    if !cell.write_paths.is_empty() && !owns_path(cell.write_paths, path) {
      return false
    }
    for other in cells {
      if other.id == cell.id || (other.state != Active && other.state != Idle) {
        continue
      }
      for raw in other.write_paths {
        match normalize_write_claim(raw) {
          Ok(grant) if !normalized_paths_overlap(path, grant) => ()
          _ => return false
        }
      }
    }
  }
  true
}

///|
fn has_dispatchable_work(gp : Gameplan) -> Bool {
  let done = build_done_task_set(gp)
  gp.tasks
  .iter()
  .any(fn(task) {
    is_task_unblocked(task, done) &&
    gp.cells.iter().any(fn(cell) { task_fits_worker(task, cell, gp.cells) })
  })
}

///|
/// Indices of ready tasks in dispatch order: priority, then wave, then id.
fn ready_task_order(gp : Gameplan) -> Array[Int32] {
  let done = build_done_task_set(gp)
  let candidates : Array[Int32] = []
  for i in 0..<gp.tasks.length() {
    if is_task_unblocked(gp.tasks[i], done) {
      candidates.push(i)
    }
  }
  candidates.sort_by(fn(a, b) {
    let ta = gp.tasks[a]
    let tb = gp.tasks[b]
    if ta.priority.rank() != tb.priority.rank() {
      ta.priority.rank().compare(tb.priority.rank())
    } else if ta.wave != tb.wave {
      ta.wave.compare(tb.wave)
    } else {
      ta.id.compare(tb.id)
    }
  })
  candidates
}

///|
/// Indices of idle workers in id order.
fn idle_worker_order(gp : Gameplan) -> Array[Int32] {
  let workers : Array[Int32] = []
  for i in 0..<gp.cells.length() {
    if gp.cells[i].role == Worker && gp.cells[i].state == Idle {
      workers.push(i)
    }
  }
  workers.sort_by(fn(a, b) { gp.cells[a].id.compare(gp.cells[b].id) })
  workers
}

///|
/// Proposes deterministic assignments using `Int64` epoch seconds (`Q08-25`).
/// The caller applies them through the live cell manager.
pub fn schedule_backfill_i64(
  gp : Gameplan,
  now_s? : Int64,
) -> (Gameplan, Array[BackfillDecision]) {
  let now = now_s.unwrap_or(gp.last_heartbeat_s)
  let audit = evaluate_coordinator_warden_i64(gp, now)
  if audit.findings
    .iter()
    .any(fn(f) { f.code != "WD-COORD-001" && f.severity != Info }) {
    return (gp, [])
  }
  let candidates = ready_task_order(gp)
  let workers = idle_worker_order(gp)
  let cells = gp.cells.copy()
  let tasks = gp.tasks.copy()
  let decisions : Array[BackfillDecision] = []
  for ti in candidates {
    let task = tasks[ti]
    for ci in workers {
      let cell = cells[ci]
      if task_fits_worker(task, cell, cells) {
        let paths = if cell.write_paths.is_empty() {
          task.write_paths.copy()
        } else {
          cell.write_paths
        }
        cells[ci] = {
          ..cell,
          state: Active,
          assigned_task: task.id,
          write_paths: paths,
          last_progress_s: now,
        }
        tasks[ti] = { ..task, status: Running, assigned_cell: cell.id, }
        decisions.push({
          task_id: task.id,
          cell_id: cell.id,
          priority: task.priority,
          wave: task.wave,
        })
        break
      }
    }
  }
  ({ ..gp, cells, tasks, }, decisions)
}

///|
/// Int32 compatibility wrapper for `schedule_backfill_i64`.
pub fn schedule_backfill(
  gp : Gameplan,
  now_s? : Int32,
) -> (Gameplan, Array[BackfillDecision]) {
  match now_s {
    Some(v) => schedule_backfill_i64(gp, now_s=v.to_int64())
    None => schedule_backfill_i64(gp)
  }
}
