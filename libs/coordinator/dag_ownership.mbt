///|
/// Normalizes a POSIX path and rejects empty paths, NUL bytes, or `..` traversal.
/// Preserves whether the path is absolute (leading `/`) vs repository-relative.
pub fn normalize_posix_path(raw : String) -> Result[String, String] {
  if raw.length() == 0 {
    return Err("empty write path")
  }
  for i in 0..<raw.length() {
    let ch = raw[i].to_int()
    if !((ch >= 48 && ch <= 57) ||
      (ch >= 65 && ch <= 90) ||
      (ch >= 97 && ch <= 122) ||
      ch == 45 ||
      ch == 46 ||
      ch == 47 ||
      ch == 95) {
      return Err("nonportable character in write path: " + raw)
    }
  }
  let is_abs = raw[0].to_int() == 47
  let parts : Array[String] = []
  let cur = StringBuilder()
  for i in 0..<=raw.length() {
    let at_end = i == raw.length()
    let is_sep = if at_end { true } else { raw[i].to_int() == 47 }
    if is_sep {
      let seg = cur.to_string()
      cur.reset()
      if seg.length() == 0 || seg == "." {
        continue
      }
      if seg == ".." {
        return Err("parent traversal '..' forbidden in write path: " + raw)
      }
      if seg.has_suffix(".") {
        return Err("trailing dot in write path component: " + raw)
      }
      parts.push(seg)
    } else {
      cur.write_char(raw[i].to_int().unsafe_to_char())
    }
  }
  if parts.is_empty() {
    return Err("degenerate write path resolves to empty: " + raw)
  }
  let out = StringBuilder()
  if is_abs {
    out.write_char('/')
  }
  for i in 0..<parts.length() {
    if i > 0 {
      out.write_char('/')
    }
    out.write_string(parts[i])
  }
  Ok(out.to_string())
}

///|
fn is_path_prefix(prefix : String, path : String) -> Bool {
  if prefix == path {
    return true
  }
  if prefix == "/" {
    return path.length() > 0 && path[0].to_int() == 47
  }
  if path.length() <= prefix.length() {
    return false
  }
  if !path.has_prefix(prefix) {
    return false
  }
  path[prefix.length()].to_int() == 47
}

///|
/// True iff two normalized POSIX paths collide (identical or one is a directory prefix of the other).
/// Correctly distinguishes `a/b` vs `a/b/c` (overlap = true) from `a/bar` vs `a/baz` (overlap = false).
pub fn normalized_paths_overlap(a : String, b : String) -> Bool {
  let a = a.to_lower()
  let b = b.to_lower()
  is_path_prefix(a, b) || is_path_prefix(b, a)
}

///|
fn normalize_write_claim(path : String) -> Result[String, String] {
  if path.has_prefix("/") {
    Err("write claim must be relative to the common workspace root: " + path)
  } else {
    normalize_posix_path(path)
  }
}

///|
fn owns_path(grants : Array[String], target : String) -> Bool {
  grants
  .iter()
  .any(fn(raw) {
    match normalize_write_claim(raw) {
      Ok(grant) => is_path_prefix(grant, target)
      Err(_) => false
    }
  })
}

///|
fn ownership_finding(message : String) -> CoordFinding {
  { code: "WD-COORD-004", severity: Critical, message, }
}

///|
/// Checks declarations, frozen trees and live worker assignments in one namespace.
pub fn check_disjoint_ownership(gp : Gameplan) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  let frozen : Array[String] = []
  for path in gp.frozen_paths {
    match normalize_write_claim(path) {
      Ok(path) => frozen.push(path)
      Err(err) => findings.push(ownership_finding(err))
    }
  }
  let check_path = fn(raw : String, subject : String, mutable_claim : Bool) {
    match normalize_write_claim(raw) {
      Err(err) => {
        findings.push(ownership_finding(subject + ": " + err))
        None
      }
      Ok(path) => {
        if mutable_claim &&
          frozen.iter().any(fn(root) { normalized_paths_overlap(root, path) }) {
          findings.push(
            ownership_finding(subject + " overlaps frozen tree: " + path),
          )
        }
        Some(path)
      }
    }
  }
  let cells : Map[String, CellRecord] = Map([])
  let owners : Array[(String, String)] = []
  let running_by_cell : Map[String, String] = Map([])
  for cell in gp.cells {
    if !valid_identity(cell.id) || cells.contains(cell.id) {
      findings.push(
        ownership_finding("Invalid or duplicate cell id: " + cell.id),
      )
    }
    cells[cell.id] = cell
    if cell.role == Warden && !cell.write_paths.is_empty() {
      findings.push(
        ownership_finding("Warden has product write claims: " + cell.id),
      )
    }
    for raw in cell.write_paths {
      match
        check_path(
          raw,
          "Cell " + cell.id,
          cell.state != Done && cell.state != Killed,
        ) {
        Some(path) if cell.state == Active || cell.state == Idle =>
          owners.push((cell.id, path))
        _ => ()
      }
    }
  }
  for i in 0..<owners.length() {
    for j in (i + 1)..<owners.length() {
      let (a, pa) = owners[i]
      let (b, pb) = owners[j]
      if a != b && normalized_paths_overlap(pa, pb) {
        findings.push(
          ownership_finding(
            "Overlapping owners " +
            a +
            " (" +
            pa +
            ") and " +
            b +
            " (" +
            pb +
            ")",
          ),
        )
      }
    }
  }
  for task in gp.tasks {
    let worker = match cells.get(task.assigned_cell) {
      Some(cell) if cell.role == Worker &&
        cell.state == Active &&
        cell.assigned_task == task.id => Some(cell)
      _ => None
    }
    if task.status == Running {
      if worker is None || running_by_cell.contains(task.assigned_cell) {
        findings.push(
          ownership_finding(
            "Running task lacks a unique matching active worker: " + task.id,
          ),
        )
      }
      running_by_cell[task.assigned_cell] = task.id
    } else if task.status == Queued && task.assigned_cell != "" {
      findings.push(
        ownership_finding("Queued task already names a cell: " + task.id),
      )
    }
    for raw in task.write_paths {
      match
        (
          check_path(
            raw,
            "Task " + task.id,
            task.status != Done && task.status != Failed,
          ),
          worker,
        ) {
        (Some(path), Some(cell)) if task.status == Running &&
          !owns_path(cell.write_paths, path) =>
          findings.push(
            ownership_finding(
              "Task " + task.id + " exceeds owner " + cell.id + " at " + path,
            ),
          )
        _ => ()
      }
    }
  }
  for cell in gp.cells {
    if cell.role == Worker &&
      cell.state == Active &&
      !running_by_cell.contains(cell.id) {
      findings.push(
        ownership_finding("Active worker has no running task: " + cell.id),
      )
    }
    if cell.role == Worker && cell.state == Idle && cell.assigned_task != "" {
      findings.push(
        ownership_finding("Idle worker retains an assignment: " + cell.id),
      )
    }
  }
  findings
}

///|
fn valid_identity(id : String) -> Bool {
  id.length() > 0 && id.length() <= 128 && id == id.trim().to_owned()
}

///|
/// Validates the task dependency graph using Kahn's algorithm (`WD-COORD-005`).
/// Detects duplicate task IDs, dangling dependencies, self-loops, and cycles.
/// Returns `(topological_order, findings)`.
pub fn check_task_dag(gp : Gameplan) -> (Array[String], Array[CoordFinding]) {
  let findings : Array[CoordFinding] = []
  let n = gp.tasks.length()
  let id_to_idx : Map[String, Int32] = Map([])
  for i in 0..<n {
    let tid = gp.tasks[i].id
    if !valid_identity(tid) {
      findings.push({
        code: "WD-COORD-005",
        severity: Critical,
        message: "Task at index " + i.to_string() + " has an invalid id",
      })
      continue
    }
    if id_to_idx.contains(tid) {
      findings.push({
        code: "WD-COORD-005",
        severity: Critical,
        message: "Duplicate task id in gameplan DAG: " + tid,
      })
    } else {
      id_to_idx[tid] = i
    }
  }
  let indeg = FixedArray::make(n, 0)
  let adj : Array[Array[Int32]] = Array::makei(n, fn(_) { [] })
  for i in 0..<n {
    let task = gp.tasks[i]
    let seen_deps : Map[String, Bool] = Map([])
    if task.wave < 0 {
      findings.push({
        code: "WD-COORD-005",
        severity: Critical,
        message: "Negative wave for task " + task.id,
      })
    }
    for dep in task.depends_on {
      if seen_deps.contains(dep) {
        findings.push({
          code: "WD-COORD-005",
          severity: Critical,
          message: "Duplicate dependency " + dep + " for task " + task.id,
        })
        continue
      }
      seen_deps[dep] = true
      if dep == task.id {
        findings.push({
          code: "WD-COORD-005",
          severity: Critical,
          message: "Self-dependency cycle on task " + task.id,
        })
        indeg[i] = indeg[i] + 1
      } else {
        match id_to_idx.get(dep) {
          None =>
            findings.push({
              code: "WD-COORD-005",
              severity: Critical,
              message: "Dangling dependency on task " +
              task.id +
              ": unknown task " +
              dep,
            })
          Some(dep_idx) => {
            if gp.tasks[dep_idx].wave > task.wave {
              findings.push({
                code: "WD-COORD-005",
                severity: Critical,
                message: "Wave inversion: " + task.id + " depends on " + dep,
              })
            }
            if (task.status == Running || task.status == Done) &&
              gp.tasks[dep_idx].status != Done {
              findings.push({
                code: "WD-COORD-005",
                severity: Critical,
                message: "Started task " +
                task.id +
                " has incomplete dependency " +
                dep,
              })
            }
            adj[dep_idx].push(i)
            indeg[i] = indeg[i] + 1
          }
        }
      }
    }
  }
  let ready : Array[Int32] = []
  for i in 0..<n {
    if indeg[i] == 0 {
      ready.push(i)
    }
  }
  // Deterministic Kahn traversal: always pick lexicographically smallest ready task id
  let topo : Array[String] = []
  while !ready.is_empty() {
    let mut best_pos = 0
    for k in 1..<ready.length() {
      if gp.tasks[ready[k]].id < gp.tasks[ready[best_pos]].id {
        best_pos = k
      }
    }
    let u = ready[best_pos]
    let last = ready.length() - 1
    ready[best_pos] = ready[last]
    let _ = ready.pop()
    topo.push(gp.tasks[u].id)
    for v in adj[u] {
      indeg[v] = indeg[v] - 1
      if indeg[v] == 0 {
        ready.push(v)
      }
    }
  }
  if topo.length() < n {
    let cyc = StringBuilder()
    let mut first = true
    for i in 0..<n {
      if indeg[i] > 0 {
        if !first {
          cyc.write_string(", ")
        }
        first = false
        cyc.write_string(gp.tasks[i].id)
      }
    }
    findings.push({
      code: "WD-COORD-005",
      severity: Critical,
      message: "Dependency cycle detected involving tasks: " + cyc.to_string(),
    })
  }
  (topo, findings)
}
