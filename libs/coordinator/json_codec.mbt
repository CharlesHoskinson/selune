///|
fn write_json_escaped(buf : StringBuilder, s : String) -> Unit {
  buf.write_string(Json::string(s).stringify())
}

///|
fn write_str_array_json(buf : StringBuilder, arr : Array[String]) -> Unit {
  buf.write_char('[')
  for i in 0..<arr.length() {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_escaped(buf, arr[i])
  }
  buf.write_char(']')
}

///|
pub fn CoordFinding::to_json(self : CoordFinding) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"code\":")
  write_json_escaped(buf, self.code)
  buf.write_string(",\"severity\":")
  write_json_escaped(buf, self.severity.to_tag())
  buf.write_string(",\"message\":")
  write_json_escaped(buf, self.message)
  buf.write_char('}')
  buf.to_string()
}

///|
pub fn AuditReport::to_json(self : AuditReport) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"ok\":")
  buf.write_string(if self.ok { "true" } else { "false" })
  buf.write_string(",\"run_id\":")
  write_json_escaped(buf, self.run_id)
  buf.write_string(",\"active_workers\":")
  buf.write_string(self.active_workers.to_string())
  buf.write_string(",\"idle_workers\":")
  buf.write_string(self.idle_workers.to_string())
  buf.write_string(",\"hung_cells\":")
  write_str_array_json(buf, self.hung_cells)
  buf.write_string(",\"unblocked_queued\":")
  buf.write_string(self.unblocked_queued.to_string())
  buf.write_string(",\"heartbeat_stale\":")
  buf.write_string(if self.heartbeat_stale { "true" } else { "false" })
  buf.write_string(",\"ram_safe\":")
  buf.write_string(if self.ram_safe { "true" } else { "false" })
  buf.write_string(",\"critical_count\":")
  buf.write_string(self.critical_count.to_string())
  buf.write_string(",\"high_count\":")
  buf.write_string(self.high_count.to_string())
  buf.write_string(",\"medium_count\":")
  buf.write_string(self.medium_count.to_string())
  buf.write_string(",\"findings\":[")
  for i in 0..<self.findings.length() {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(self.findings[i].to_json())
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
pub fn BackfillDecision::to_json(self : BackfillDecision) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"task_id\":")
  write_json_escaped(buf, self.task_id)
  buf.write_string(",\"cell_id\":")
  write_json_escaped(buf, self.cell_id)
  buf.write_string(",\"priority\":")
  write_json_escaped(buf, self.priority.to_tag())
  buf.write_string(",\"wave\":")
  buf.write_string(self.wave.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
/// Deterministic canonical JSON serializer for `Gameplan` (`selune-coordinator-gameplan/1`).
pub fn Gameplan::to_json(self : Gameplan) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":")
  write_json_escaped(buf, self.schema)
  buf.write_string(",\"run_id\":")
  write_json_escaped(buf, self.run_id)
  buf.write_string(",\"warden_armed_tick0\":")
  buf.write_string(if self.warden_armed_tick0 { "true" } else { "false" })
  buf.write_string(",\"tick0_receipt_sha256\":")
  write_json_escaped(buf, self.tick0_receipt_sha256)
  buf.write_string(",\"frozen_paths\":")
  write_str_array_json(buf, self.frozen_paths)
  buf.write_string(",\"last_heartbeat_s\":")
  buf.write_string(self.last_heartbeat_s.to_string())
  buf.write_string(",\"coordinator_direct_edits\":")
  buf.write_string(self.coordinator_direct_edits.to_string())
  buf.write_string(",\"installed_formal_tools\":")
  write_str_array_json(buf, self.installed_formal_tools)
  buf.write_string(",\"host_budget\":{\"free_ram_mb\":")
  buf.write_string(self.host_budget.free_ram_mb.to_string())
  buf.write_string(",\"per_cell_cap_mb\":")
  buf.write_string(self.host_budget.per_cell_cap_mb.to_string())
  buf.write_string(",\"disk_avail_gb\":")
  buf.write_string(self.host_budget.disk_avail_gb.to_string())
  buf.write_string(",\"disk_stop_flag\":")
  buf.write_string(
    if self.host_budget.disk_stop_flag {
      "true"
    } else {
      "false"
    },
  )
  buf.write_string("},\"cells\":[")
  for i in 0..<self.cells.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let c = self.cells[i]
    buf.write_string("{\"id\":")
    write_json_escaped(buf, c.id)
    buf.write_string(",\"role\":")
    write_json_escaped(buf, c.role.to_tag())
    buf.write_string(",\"state\":")
    write_json_escaped(buf, c.state.to_tag())
    buf.write_string(",\"write_paths\":")
    write_str_array_json(buf, c.write_paths)
    buf.write_string(",\"assigned_task\":")
    write_json_escaped(buf, c.assigned_task)
    buf.write_string(",\"last_progress_s\":")
    buf.write_string(c.last_progress_s.to_string())
    buf.write_string(",\"memory_cap_mb\":")
    buf.write_string(c.memory_cap_mb.to_string())
    buf.write_char('}')
  }
  buf.write_string("],\"tasks\":[")
  for i in 0..<self.tasks.length() {
    if i > 0 {
      buf.write_char(',')
    }
    let t = self.tasks[i]
    buf.write_string("{\"id\":")
    write_json_escaped(buf, t.id)
    buf.write_string(",\"title\":")
    write_json_escaped(buf, t.title)
    buf.write_string(",\"wave\":")
    buf.write_string(t.wave.to_string())
    buf.write_string(",\"priority\":")
    write_json_escaped(buf, t.priority.to_tag())
    buf.write_string(",\"status\":")
    write_json_escaped(buf, t.status.to_tag())
    buf.write_string(",\"depends_on\":")
    write_str_array_json(buf, t.depends_on)
    buf.write_string(",\"write_paths\":")
    write_str_array_json(buf, t.write_paths)
    buf.write_string(",\"assigned_cell\":")
    write_json_escaped(buf, t.assigned_cell)
    buf.write_string(",\"observed_tier\":")
    write_json_escaped(buf, t.observed_tier.to_tag())
    buf.write_string(",\"claimed_tier\":")
    write_json_escaped(buf, t.claimed_tier.to_tag())
    buf.write_string(",\"observed_verdict\":")
    write_json_escaped(buf, t.observed_verdict.to_tag())
    buf.write_string(",\"claimed_verdict\":")
    write_json_escaped(buf, t.claimed_verdict.to_tag())
    buf.write_string(",\"required_tools\":")
    write_str_array_json(buf, t.required_tools)
    buf.write_string(",\"has_positive_control\":")
    buf.write_string(if t.has_positive_control { "true" } else { "false" })
    buf.write_char('}')
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn j_req_str(obj : Map[String, Json], key : String) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing or non-string field: " + key)
  }
}

///|
fn j_req_bool(obj : Map[String, Json], key : String) -> Result[Bool, String] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("missing or non-bool field: " + key)
  }
}

///|
fn j_req_int(obj : Map[String, Json], key : String) -> Result[Int32, String] {
  match obj.get(key) {
    Some(Number(_, repr=Some(raw))) => {
      let mut value = 0
      for i in 0..<raw.length() {
        let digit = raw[i].to_int() - 48
        if digit < 0 || digit > 9 || value > (2147483647 - digit) / 10 {
          return Err(
            "expected decimal integer in 0..2147483647 for field: " + key,
          )
        }
        value = value * 10 + digit
      }
      Ok(value)
    }
    _ => Err("missing or non-number field: " + key)
  }
}

///|
fn j_req_str_arr(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String], String] {
  match obj.get(key) {
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("non-string element in array: " + key)
        }
      }
      Ok(out)
    }
    _ => Err("missing or non-array field: " + key)
  }
}

///|
/// Strict typed parser for `gameplan.json` (`selune-coordinator-gameplan/1`).
pub fn parse_gameplan_json(raw : String) -> Result[Gameplan, String] {
  match parse_gameplan_root(raw) {
    Ok(root) => parse_gameplan_object(root)
    Err(e) => Err(e)
  }
}

///|
fn parse_gameplan_root(raw : String) -> Result[Map[String, Json], String] {
  if raw.length() > 65536 {
    return Err("gameplan exceeds 65536 UTF-16 code units")
  }
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid JSON: " + err.to_string())
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("root must be JSON object")
  }
}

///|
/// Decodes the fields of a `selune-coordinator-gameplan/1` object.
fn parse_gameplan_object(root : Map[String, Json]) -> Result[Gameplan, String] {
  if root.length() != 11 {
    return Err("missing or unknown gameplan fields")
  }
  let schema = match j_req_str(root, "schema") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != GAMEPLAN_SCHEMA {
    return Err("unsupported schema: " + schema)
  }
  let run_id = match j_req_str(root, "run_id") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let warden_armed_tick0 = match j_req_bool(root, "warden_armed_tick0") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let tick0_receipt_sha256 = match j_req_str(root, "tick0_receipt_sha256") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let frozen_paths = match j_req_str_arr(root, "frozen_paths") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let last_heartbeat_s = match j_req_i64_epoch(root, "last_heartbeat_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let coordinator_direct_edits = match
    j_req_int(root, "coordinator_direct_edits") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let installed_formal_tools = match
    j_req_str_arr(root, "installed_formal_tools") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let hb_obj = match root.get("host_budget") {
    Some(Object(m)) => m
    _ => return Err("missing host_budget object")
  }
  if hb_obj.length() != 4 {
    return Err("missing or unknown host_budget fields")
  }
  let free_ram_mb = match j_req_int(hb_obj, "free_ram_mb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let per_cell_cap_mb = match j_req_int(hb_obj, "per_cell_cap_mb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let disk_avail_gb = match j_req_int(hb_obj, "disk_avail_gb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let disk_stop_flag = match j_req_bool(hb_obj, "disk_stop_flag") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let raw_cells = match root.get("cells") {
    Some(Array(a)) => a
    _ => return Err("missing cells array")
  }
  let cells : Array[CellRecord] = []
  for item in raw_cells {
    let co = match item {
      Object(m) => m
      _ => return Err("cell entry must be object")
    }
    if co.length() != 7 {
      return Err("missing or unknown cell fields")
    }
    let cid = match j_req_str(co, "id") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let role_s = match j_req_str(co, "role") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let role = match CellRole::from_tag(role_s) {
      Some(r) => r
      None => return Err("invalid cell role: " + role_s)
    }
    let state_s = match j_req_str(co, "state") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let state = match CellState::from_tag(state_s) {
      Some(st) => st
      None => return Err("invalid cell state: " + state_s)
    }
    let write_paths = match j_req_str_arr(co, "write_paths") {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let assigned_task = match j_req_str(co, "assigned_task") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let last_progress_s = match j_req_i64_epoch(co, "last_progress_s") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let memory_cap_mb = match j_req_int(co, "memory_cap_mb") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    cells.push({
      id: cid,
      role,
      state,
      write_paths,
      assigned_task,
      last_progress_s,
      memory_cap_mb,
    })
  }
  let raw_tasks = match root.get("tasks") {
    Some(Array(a)) => a
    _ => return Err("missing tasks array")
  }
  let tasks : Array[TaskRecord] = []
  for item in raw_tasks {
    let to = match item {
      Object(m) => m
      _ => return Err("task entry must be object")
    }
    if to.length() != 14 {
      return Err("missing or unknown task fields")
    }
    let tid = match j_req_str(to, "id") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let title = match j_req_str(to, "title") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let wave = match j_req_int(to, "wave") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let prio_s = match j_req_str(to, "priority") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let priority = match TaskPriority::from_tag(prio_s) {
      Some(p) => p
      None => return Err("invalid task priority: " + prio_s)
    }
    let status_s = match j_req_str(to, "status") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let status = match TaskStatus::from_tag(status_s) {
      Some(st) => st
      None => return Err("invalid task status: " + status_s)
    }
    let depends_on = match j_req_str_arr(to, "depends_on") {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let write_paths = match j_req_str_arr(to, "write_paths") {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let assigned_cell = match j_req_str(to, "assigned_cell") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let ot_s = match j_req_str(to, "observed_tier") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let observed_tier = match EvidenceTier::from_tag(ot_s) {
      Some(t) => t
      None => return Err("invalid observed_tier: " + ot_s)
    }
    let ct_s = match j_req_str(to, "claimed_tier") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let claimed_tier = match EvidenceTier::from_tag(ct_s) {
      Some(t) => t
      None => return Err("invalid claimed_tier: " + ct_s)
    }
    let ov_s = match j_req_str(to, "observed_verdict") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let observed_verdict = match EvidenceVerdict::from_tag(ov_s) {
      Some(v) => v
      None => return Err("invalid observed_verdict: " + ov_s)
    }
    let cv_s = match j_req_str(to, "claimed_verdict") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let claimed_verdict = match EvidenceVerdict::from_tag(cv_s) {
      Some(v) => v
      None => return Err("invalid claimed_verdict: " + cv_s)
    }
    let required_tools = match j_req_str_arr(to, "required_tools") {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let has_positive_control = match j_req_bool(to, "has_positive_control") {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    tasks.push({
      id: tid,
      title,
      wave,
      priority,
      status,
      depends_on,
      write_paths,
      assigned_cell,
      observed_tier,
      claimed_tier,
      observed_verdict,
      claimed_verdict,
      has_positive_control,
      required_tools,
    })
  }
  Ok({
    schema,
    run_id,
    warden_armed_tick0,
    tick0_receipt_sha256,
    frozen_paths,
    last_heartbeat_s,
    coordinator_direct_edits,
    installed_formal_tools,
    host_budget: {
      free_ram_mb,
      per_cell_cap_mb,
      disk_avail_gb,
      disk_stop_flag,
    },
    cells,
    tasks,
  })
}

///|
/// Creates a canonical clean-passing starter `Gameplan` for `selune coordinator init`.
pub fn sample_gameplan(run_id : String) -> Gameplan {
  {
    schema: GAMEPLAN_SCHEMA,
    run_id,
    warden_armed_tick0: true,
    tick0_receipt_sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    frozen_paths: [],
    last_heartbeat_s: 1000,
    coordinator_direct_edits: 0,
    installed_formal_tools: ["quint", "lean", "moon prove", "cbmc"],
    host_budget: {
      free_ram_mb: 65536,
      per_cell_cap_mb: 4096,
      disk_avail_gb: 300,
      disk_stop_flag: false,
    },
    cells: [
      {
        id: "coordinator",
        role: Coordinator,
        state: Active,
        write_paths: ["docs/gameplan"],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
      {
        id: "warden",
        role: Warden,
        state: Active,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
      {
        id: "impl-01",
        role: Worker,
        state: Active,
        write_paths: ["libs/alpha"],
        assigned_task: "T1-ALPHA",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
      {
        id: "impl-02",
        role: Worker,
        state: Idle,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
      {
        id: "impl-03",
        role: Worker,
        state: Idle,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
    ],
    tasks: [
      {
        id: "T1-ALPHA",
        title: "Implement alpha kernel",
        wave: 1,
        priority: Q2Critical,
        status: Running,
        depends_on: [],
        write_paths: ["libs/alpha"],
        assigned_cell: "impl-01",
        observed_tier: L0Empirical,
        claimed_tier: L0Empirical,
        observed_verdict: Passed,
        claimed_verdict: Passed,
        has_positive_control: true,
        required_tools: [],
      },
      {
        id: "T2-FORMAL-PROVE",
        title: "Run the installed formal tools",
        wave: 2,
        priority: Q3FormalQa,
        status: Queued,
        depends_on: [],
        write_paths: ["libs/alpha_proofs"],
        assigned_cell: "",
        observed_tier: L2DeductiveBinary,
        claimed_tier: L2DeductiveBinary,
        observed_verdict: Unknown,
        claimed_verdict: Unknown,
        has_positive_control: false,
        required_tools: ["quint", "lean", "moon prove", "cbmc"],
      },
      {
        id: "T3-DEFECT-FIX",
        title: "Remediate signed overflow defect",
        wave: 1,
        priority: Q1Defect,
        status: Queued,
        depends_on: [],
        write_paths: ["libs/beta"],
        assigned_cell: "",
        observed_tier: L0Empirical,
        claimed_tier: L0Empirical,
        observed_verdict: Unknown,
        claimed_verdict: Unknown,
        has_positive_control: false,
        required_tools: [],
      },
    ],
  }
}
