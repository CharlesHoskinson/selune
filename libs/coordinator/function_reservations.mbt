///|
/// Schema identifier for gameplans that carry function reservations.
/// A `/1` reader refuses this schema, so it cannot ignore a reservation.
pub const GAMEPLAN_SCHEMA_V2 : String = "selune-coordinator-gameplan/2"

///|
/// One function: its logical ID and file, resolved at the same revision.
#derive(Eq, Debug)
pub(all) struct FunctionRef {
  logical_id : String
  file : String
}

///|
/// The functions that a task reads and edits. `complete` says that the lists
/// name every function. `body_only` says that the task changes no signature,
/// moves no code and writes no generated file.
#derive(Eq, Debug)
pub(all) struct FunctionDeclaration {
  task_id : String
  revision : String
  complete : Bool
  body_only : Bool
  reads : Array[FunctionRef]
  edits : Array[FunctionRef]
}

///|
/// Access that a worker holds until the host removes the record.
#derive(Eq, Debug)
pub(all) struct FunctionReservation {
  cell_id : String
  task_id : String
  reads : Array[FunctionRef]
  edits : Array[FunctionRef]
}

///|
/// `host_enforced` is the host's statement that it can restrict a worker's
/// writes to the reserved function bodies. `revision` is the revision at which
/// current declarations must be resolved.
#derive(Eq, Debug)
pub(all) struct FunctionReservations {
  host_enforced : Bool
  revision : String
  declarations : Array[FunctionDeclaration]
  grants : Array[FunctionReservation]
}

///|
/// A gameplan with function reservations. `plan` keeps the `/1` record, so
/// existing users of `Gameplan` do not change.
#derive(Eq, Debug)
pub(all) struct GameplanV2 {
  plan : Gameplan
  functions : FunctionReservations
}

///|
/// Why a ready task waits. `function` is the function that the task needs.
/// `held` is `read`, `edit` or `path`.
#derive(Eq, Debug)
pub(all) struct FunctionWait {
  task_id : String
  function : FunctionRef
  requested : String
  held : String
  holder_cell : String
  holder_task : String
}

///|
/// A declaration that the scheduler did not use, and why. The task keeps the
/// path rules.
#derive(Eq, Debug)
pub(all) struct PathFallback {
  task_id : String
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct BackfillV2 {
  next : GameplanV2
  decisions : Array[BackfillDecision]
  waiting : Array[FunctionWait]
  path_fallbacks : Array[PathFallback]
}

///|
/// Wraps a `/1` plan. It has no host support, so path rules apply.
pub fn GameplanV2::from_v1(plan : Gameplan) -> GameplanV2 {
  {
    plan,
    functions: {
      host_enforced: false,
      revision: "",
      declarations: [],
      grants: [],
    },
  }
}

///|
/// Accepts only a full logical ID: `def:<package>/<fn|method>/<name>#<n>`.
fn valid_function_id(id : String) -> Bool {
  if !id.has_prefix("def:") || !valid_text(id) {
    return false
  }
  let mut hash = -1
  let mut last = -1
  let mut previous = -1
  for i in 0..<id.length() {
    let ch = id[i].to_int()
    if ch == 35 {
      if hash >= 0 {
        return false
      }
      hash = i
    } else if hash >= 0 {
      if ch < 48 || ch > 57 {
        return false
      }
    } else if ch == 47 {
      previous = last
      last = i
    }
  }
  if hash < 0 || hash + 1 == id.length() || previous <= 4 || last + 1 == hash {
    return false
  }
  let kind = id.unsafe_substring(start=previous + 1, end=last)
  kind == "fn" || kind == "method"
}

///|
fn valid_text(value : String) -> Bool {
  if value.is_empty() || value.length() > 512 {
    return false
  }
  for i in 0..<value.length() {
    if value[i].to_int() <= 32 {
      return false
    }
  }
  true
}

///|
fn generated_file(path : String) -> Bool {
  let path = path.to_lower()
  path.contains(".generated.") ||
  path.has_suffix(".mbti") ||
  path.has_prefix("_build/") ||
  path.contains("/_build/")
}

///|
/// Returns the file key of a valid reference. Keys fold ASCII case, like the
/// path collision rule.
fn function_file_key(item : FunctionRef) -> Result[String, String] {
  if !valid_function_id(item.logical_id) {
    return Err("not a full function ID: " + item.logical_id)
  }
  match normalize_write_claim(item.file) {
    Err(e) => Err(e)
    Ok(path) =>
      if generated_file(path) {
        Err("generated file: " + path)
      } else {
        Ok(path.to_lower())
      }
  }
}

///|
fn has_function(items : Array[FunctionRef], id : String) -> Bool {
  items.iter().any(fn(item) { item.logical_id == id })
}

///|
fn same_functions(a : Array[FunctionRef], b : Array[FunctionRef]) -> Bool {
  a.length() == b.length() &&
  a.iter().all(fn(item) { has_function(b, item.logical_id) }) &&
  b.iter().all(fn(item) { has_function(a, item.logical_id) })
}

///|
/// Checks the references of one task: valid, listed once, and with every edit
/// and every write path matched to the other.
fn check_functions(
  task : TaskRecord,
  reads : Array[FunctionRef],
  edits : Array[FunctionRef],
) -> Result[Unit, String] {
  if reads.is_empty() && edits.is_empty() {
    return Err("no functions")
  }
  let seen : Map[String, Bool] = Map([])
  let edited : Array[String] = []
  for group in [(reads, false), (edits, true)] {
    let (items, writes) = group
    for item in items {
      let key = match function_file_key(item) {
        Ok(key) => key
        Err(e) => return Err(e)
      }
      if seen.contains(item.logical_id) {
        return Err("function listed twice: " + item.logical_id)
      }
      seen[item.logical_id] = true
      if writes {
        edited.push(key)
      }
    }
  }
  let claims : Array[String] = []
  for raw in task.write_paths {
    match normalize_write_claim(raw) {
      Ok(path) => claims.push(path.to_lower())
      Err(e) => return Err(e)
    }
  }
  for file in edited {
    if !claims.iter().any(fn(claim) { is_path_prefix(claim, file) }) {
      return Err("edit outside write_paths: " + file)
    }
  }
  for claim in claims {
    if !edited.iter().any(fn(file) { is_path_prefix(claim, file) }) {
      return Err("no declared edit for write path: " + claim)
    }
  }
  Ok(())
}

///|
/// Functions that the plan places in more than one file.
fn ambiguous_functions(functions : FunctionReservations) -> Map[String, Bool] {
  let files : Map[String, String] = Map([])
  let ambiguous : Map[String, Bool] = Map([])
  let add = fn(items : Array[FunctionRef]) {
    for item in items {
      if function_file_key(item) is Ok(key) {
        match files.get(item.logical_id) {
          Some(other) if other != key => ambiguous[item.logical_id] = true
          _ => files[item.logical_id] = key
        }
      }
    }
  }
  for grant in functions.grants {
    add(grant.reads)
    add(grant.edits)
  }
  for declaration in functions.declarations {
    if declaration.revision == functions.revision {
      add(declaration.reads)
      add(declaration.edits)
    }
  }
  ambiguous
}

///|
/// Splits the declarations into those that the scheduler can use and those
/// that leave their task on the path rules.
fn usable_declarations(
  gp : GameplanV2,
) -> (Map[String, FunctionDeclaration], Array[PathFallback]) {
  let usable : Map[String, FunctionDeclaration] = Map([])
  let fallbacks : Array[PathFallback] = []
  let functions = gp.functions
  let tasks : Map[String, TaskRecord] = Map([])
  for task in gp.plan.tasks {
    tasks[task.id] = task
  }
  let counts : Map[String, Int32] = Map([])
  for declaration in functions.declarations {
    counts[declaration.task_id] = counts.get(declaration.task_id).unwrap_or(0) +
      1
  }
  let ambiguous = ambiguous_functions(functions)
  for declaration in functions.declarations {
    let reason = match tasks.get(declaration.task_id) {
      None => Some("unknown task")
      Some(task) =>
        if !functions.host_enforced {
          Some("host does not enforce function reservations")
        } else if counts.get(declaration.task_id) != Some(1) {
          Some("more than one declaration")
        } else if !valid_text(functions.revision) ||
          declaration.revision != functions.revision {
          Some("stale or missing revision")
        } else if !declaration.complete {
          Some("incomplete declaration")
        } else if !declaration.body_only {
          Some("changes more than function bodies")
        } else {
          match check_functions(task, declaration.reads, declaration.edits) {
            Err(e) => Some(e)
            Ok(_) => {
              let mut found : String? = None
              for item in [..declaration.reads, ..declaration.edits] {
                if ambiguous.contains(item.logical_id) {
                  found = Some(
                    "function has more than one file: " + item.logical_id,
                  )
                  break
                }
              }
              found
            }
          }
        }
    }
    match reason {
      None => usable[declaration.task_id] = declaration
      Some(reason) => fallbacks.push({ task_id: declaration.task_id, reason, })
    }
  }
  (usable, fallbacks)
}

///|
/// A worker that is hung can still write, so its paths stay held here.
fn holds_paths(cell : CellRecord) -> Bool {
  cell.state != Done && cell.state != Killed
}

///|
fn path_covers(raw : String, file : String) -> Bool {
  match (normalize_write_claim(raw), normalize_write_claim(file)) {
    (Ok(a), Ok(b)) => normalized_paths_overlap(a, b)
    _ => true
  }
}

///|
/// Lists what stops `cell_id` from taking `task`. An empty `cell_id` excludes
/// no holder.
fn function_blockers(
  task : TaskRecord,
  declaration : FunctionDeclaration?,
  cell_id : String,
  cells : Array[CellRecord],
  grants : Array[FunctionReservation],
) -> Array[FunctionWait] {
  let waits : Array[FunctionWait] = []
  match declaration {
    Some(declaration) =>
      for group in [(declaration.edits, true), (declaration.reads, false)] {
        let (items, writes) = group
        let requested = if writes { "edit" } else { "read" }
        for item in items {
          for grant in grants {
            if grant.cell_id == cell_id {
              continue
            }
            let edits = has_function(grant.edits, item.logical_id)
            if edits || (writes && has_function(grant.reads, item.logical_id)) {
              waits.push({
                task_id: task.id,
                function: item,
                requested,
                held: if edits {
                  "edit"
                } else {
                  "read"
                },
                holder_cell: grant.cell_id,
                holder_task: grant.task_id,
              })
            }
          }
          for cell in cells {
            if cell.id != cell_id &&
              holds_paths(cell) &&
              cell.write_paths
              .iter()
              .any(fn(raw) { path_covers(raw, item.file) }) {
              waits.push({
                task_id: task.id,
                function: item,
                requested,
                held: "path",
                holder_cell: cell.id,
                holder_task: cell.assigned_task,
              })
            }
          }
        }
      }
    None =>
      for grant in grants {
        if grant.cell_id == cell_id {
          continue
        }
        for group in [(grant.edits, "edit"), (grant.reads, "read")] {
          let (items, held) = group
          for item in items {
            if task.write_paths
              .iter()
              .any(fn(raw) { path_covers(raw, item.file) }) {
              waits.push({
                task_id: task.id,
                function: item,
                requested: "path",
                held,
                holder_cell: grant.cell_id,
                holder_task: grant.task_id,
              })
            }
          }
        }
      }
  }
  waits
}

///|
/// A worker with a reservation takes no new task until the host releases it.
fn task_fits_worker_v2(
  task : TaskRecord,
  declaration : FunctionDeclaration?,
  cell : CellRecord,
  cells : Array[CellRecord],
  grants : Array[FunctionReservation],
) -> Bool {
  if cell.role != Worker ||
    cell.state != Idle ||
    grants.iter().any(fn(grant) { grant.cell_id == cell.id }) ||
    !function_blockers(task, declaration, cell.id, cells, grants).is_empty() {
    return false
  }
  match declaration {
    None => task_fits_worker(task, cell, cells)
    Some(_) =>
      cell.write_paths.is_empty() ||
      task.write_paths
      .iter()
      .all(fn(raw) {
        match normalize_write_claim(raw) {
          Ok(path) => owns_path(cell.write_paths, path)
          Err(_) => false
        }
      })
  }
}

///|
/// The `/1` view of a plan. A running task with a reservation owns function
/// bodies, not paths, so its path claims are checked separately.
fn path_view(gp : GameplanV2) -> Gameplan {
  let tasks = gp.plan.tasks.map(fn(task) {
    if task.status == Running && grant_for_task(gp.functions, task) is Some(_) {
      { ..task, write_paths: [], }
    } else {
      task
    }
  })
  { ..gp.plan, tasks, }
}

///|
fn grant_for_task(
  functions : FunctionReservations,
  task : TaskRecord,
) -> FunctionReservation? {
  if !functions.host_enforced {
    return None
  }
  functions.grants
  .iter()
  .find_first(fn(grant) {
    grant.task_id == task.id && grant.cell_id == task.assigned_cell
  })
}

///|
/// Checks the reservations that workers hold (`WD-COORD-004`).
pub fn check_function_reservations(gp : GameplanV2) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  let functions = gp.functions
  let grants = functions.grants
  if grants.is_empty() {
    return findings
  }
  if !functions.host_enforced {
    findings.push(
      ownership_finding("Function reservations without host enforcement"),
    )
  }
  let cells : Map[String, CellRecord] = Map([])
  for cell in gp.plan.cells {
    cells[cell.id] = cell
  }
  let tasks : Map[String, TaskRecord] = Map([])
  for task in gp.plan.tasks {
    tasks[task.id] = task
  }
  let ambiguous = ambiguous_functions({ ..functions, declarations: [], })
  let seen_cells : Map[String, Bool] = Map([])
  let seen_tasks : Map[String, Bool] = Map([])
  for grant in grants {
    let subject = "Reservation of " + grant.cell_id + " for " + grant.task_id
    if seen_cells.contains(grant.cell_id) || seen_tasks.contains(grant.task_id) {
      findings.push(ownership_finding(subject + " is not unique"))
    }
    seen_cells[grant.cell_id] = true
    seen_tasks[grant.task_id] = true
    for item in [..grant.reads, ..grant.edits] {
      if ambiguous.contains(item.logical_id) {
        findings.push(
          ownership_finding(
            subject + " places a function in two files: " + item.logical_id,
          ),
        )
      }
    }
    match cells.get(grant.cell_id) {
      Some(cell) if cell.role == Worker =>
        if cell.state == Active && cell.assigned_task != grant.task_id {
          findings.push(
            ownership_finding(subject + " does not match the active task"),
          )
        }
      _ => findings.push(ownership_finding(subject + " names no worker"))
    }
    match tasks.get(grant.task_id) {
      None => findings.push(ownership_finding(subject + " names no task"))
      Some(task) => {
        if check_functions(task, grant.reads, grant.edits) is Err(e) {
          findings.push(ownership_finding(subject + ": " + e))
        }
        for raw in task.write_paths {
          if gp.plan.frozen_paths
            .iter()
            .any(fn(root) { path_covers(root, raw) }) {
            findings.push(
              ownership_finding(subject + " overlaps frozen tree: " + raw),
            )
          }
        }
        if task.status == Running {
          let declared = functions.declarations.filter(fn(declaration) {
            declaration.task_id == task.id
          })
          if declared.length() != 1 ||
            !same_functions(declared[0].reads, grant.reads) ||
            !same_functions(declared[0].edits, grant.edits) {
            findings.push(
              ownership_finding(subject + " differs from the declaration"),
            )
          }
        }
      }
    }
    // Compare with later reservations only, so each conflict appears once.
    let later = grants.filter(fn(other) {
      other.cell_id != grant.cell_id && !seen_cells.contains(other.cell_id)
    })
    for item in grant.edits {
      for other in later {
        if has_function(other.edits, item.logical_id) ||
          has_function(other.reads, item.logical_id) {
          findings.push(conflict_finding(grant.cell_id, other.cell_id, item))
        }
      }
    }
    for item in grant.reads {
      for other in later {
        if has_function(other.edits, item.logical_id) {
          findings.push(conflict_finding(grant.cell_id, other.cell_id, item))
        }
      }
    }
    for cell in gp.plan.cells {
      if cell.id == grant.cell_id || !holds_paths(cell) {
        continue
      }
      for item in [..grant.reads, ..grant.edits] {
        if cell.write_paths.iter().any(fn(raw) { path_covers(raw, item.file) }) {
          findings.push(conflict_finding(grant.cell_id, cell.id, item))
        }
      }
    }
  }
  findings
}

///|
fn conflict_finding(a : String, b : String, item : FunctionRef) -> CoordFinding {
  ownership_finding(
    "Conflicting function access " +
    a +
    " and " +
    b +
    ": " +
    item.logical_id +
    " in " +
    item.file,
  )
}

///|
/// Structural checks for a `/2` plan.
pub fn lint_gameplan_v2(gp : GameplanV2) -> Array[CoordFinding] {
  let findings = lint_gameplan(path_view(gp))
  for finding in check_function_reservations(gp) {
    findings.push(finding)
  }
  findings
}

///|
fn has_dispatchable_work_v2(gp : GameplanV2) -> Bool {
  let (usable, _) = usable_declarations(gp)
  let done = build_done_task_set(gp.plan)
  gp.plan.tasks
  .iter()
  .any(fn(task) {
    is_task_unblocked(task, done) &&
    gp.plan.cells
    .iter()
    .any(fn(cell) {
      task_fits_worker_v2(
        task,
        usable.get(task.id),
        cell,
        gp.plan.cells,
        gp.functions.grants,
      )
    })
  })
}

///|
/// Audits a `/2` plan. Function reservations replace the path rule only for
/// running tasks that hold one.
pub fn evaluate_gameplan_v2(gp : GameplanV2, now_s : Int64) -> AuditReport {
  finish_audit(path_view(gp), now_s, lint_gameplan_v2(gp), () => {
    has_dispatchable_work_v2(gp)
  })
}

///|
/// Proposes assignments for a `/2` plan. The host applies them and enforces
/// each grant. A task without a usable declaration keeps the path rules.
pub fn schedule_backfill_v2(gp : GameplanV2, now_s? : Int64) -> BackfillV2 {
  let now = now_s.unwrap_or(gp.plan.last_heartbeat_s)
  let (usable, path_fallbacks) = usable_declarations(gp)
  let audit = evaluate_gameplan_v2(gp, now)
  if audit.findings
    .iter()
    .any(fn(f) { f.code != "WD-COORD-001" && f.severity != Info }) {
    return { next: gp, decisions: [], waiting: [], path_fallbacks, }
  }
  let candidates = ready_task_order(gp.plan)
  let workers = idle_worker_order(gp.plan)
  let cells = gp.plan.cells.copy()
  let tasks = gp.plan.tasks.copy()
  let grants = gp.functions.grants.copy()
  let decisions : Array[BackfillDecision] = []
  for ti in candidates {
    let task = tasks[ti]
    let declaration = usable.get(task.id)
    for ci in workers {
      let cell = cells[ci]
      if !task_fits_worker_v2(task, declaration, cell, cells, grants) {
        continue
      }
      let write_paths = match declaration {
        Some(declaration) => {
          grants.push({
            cell_id: cell.id,
            task_id: task.id,
            reads: declaration.reads,
            edits: declaration.edits,
          })
          cell.write_paths
        }
        None if cell.write_paths.is_empty() => task.write_paths.copy()
        None => cell.write_paths
      }
      cells[ci] = {
        ..cell,
        state: Active,
        assigned_task: task.id,
        write_paths,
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
  let waiting : Array[FunctionWait] = []
  for ti in candidates {
    if tasks[ti].status == Queued {
      for
        wait in function_blockers(
          tasks[ti],
          usable.get(tasks[ti].id),
          "",
          cells,
          grants,
        ) {
        waiting.push(wait)
      }
    }
  }
  {
    next: {
      plan: { ..gp.plan, cells, tasks, },
      functions: { ..gp.functions, grants, },
    },
    decisions,
    waiting,
    path_fallbacks,
  }
}
