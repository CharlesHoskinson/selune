///|
/// Silverfire Q08 native lint checks: Tick-0 Receipt bytes & tree (`Q08-24`),
/// Int64 epoch seconds timestamps (`Q08-25`), acyclic blocker graph (`Q08-26`),
/// self-blocking hold rejection (`Q08-28`), and proved-kernel binding audit
/// (`Q08-29`).

///|
/// Maximum Tick-0 Receipt age in seconds (15 minutes, per coordinator skill).
pub const TICK0_MAX_AGE_SEC : Int64 = 900L

///|
/// Canonical list of proved Q08 kernels cited by the Silverfire plan (`Q08-29`).
pub let proved_q08_kernels : Array[String] = [
  "proofs/q08_prove.mbt::q08_cell_state_pair_allowed",
  "proofs/q08_prove.mbt::q08_canonical_runtime_for_plan",
  "proofs/q08_prove.mbt::q08_can_close_cell",
  "proofs/q08_prove.mbt::q08_effective_in_scope",
  "proofs/q08_prove.mbt::q08_dispatch_decision",
  "proofs/q08_prove.mbt::q08_can_clear_hold",
  "proofs/q08_prove.mbt::q08_warden_heartbeat_fresh",
  "proofs/q08_prove.mbt::q08_can_clear_invalid_arming",
  "proofs/q08_prove.mbt::q08_ruling_unexpired",
  "proofs/q08_prove.mbt::q08_can_release_merge_hold",
  "proofs/q08_prove.mbt::q08_hold_repair_viable",
]

///|
/// Package-private validator for a `Tick0Receipt` whose fields were already
/// decoded exclusively from SHA-256-verified raw JSON bytes (`Q08-24`, `Q08-25`).
fn validate_decoded_tick0_receipt(
  receipt : Tick0Receipt,
  expected_tree_oid : String,
  clock_now_s : Int64,
) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  if !valid_identity(receipt.run_id) || !valid_identity(receipt.warden_id) {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt has invalid run_id or warden_id",
      ),
    )
  }
  if !is_sha256(receipt.recorded_sha256) {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt recorded_sha256 is not a valid 64-hex SHA-256",
      ),
    )
  } else {
    let actual_sha = q08_sha256_utf8_hex(receipt.raw_bytes)
    if actual_sha != receipt.recorded_sha256 {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Receipt bytes SHA-256 mismatch: expected " +
          receipt.recorded_sha256 +
          ", computed " +
          actual_sha,
        ),
      )
    }
  }
  if !is_git_oid(expected_tree_oid) || receipt.tree_oid != expected_tree_oid {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt tree mismatch: expected " +
        expected_tree_oid +
        ", got " +
        receipt.tree_oid,
      ),
    )
  }
  if receipt.observed_at_s < 0L ||
    clock_now_s < 0L ||
    receipt.observed_at_s > clock_now_s ||
    clock_now_s - receipt.observed_at_s > TICK0_MAX_AGE_SEC {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt observed_at_s invalid or outside freshness window",
      ),
    )
  }
  if !receipt.gate_pass ||
    receipt.critical_count != 0 ||
    receipt.high_count != 0 ||
    receipt.dirty_count != 0 {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt requires gate_pass=true, critical=0, high=0, dirty_count=0",
      ),
    )
  }
  findings
}

///|
/// Parses and verifies a raw Warden clearing tick JSON payload exclusively from
/// its SHA-256-checked raw bytes (`Q08-14`, `Q08-15`, `Q08-19`, `Q08-25`).
/// Never accepts separate caller-supplied struct fields alongside raw bytes.
pub fn parse_verified_tick_bytes(
  raw_tick_json : String,
  expected_sha256 : String,
) -> Result[TickReceipt, String] {
  if !is_sha256(expected_sha256) {
    return Err("tick expected_sha256 is not a valid 64-hex SHA-256")
  }
  let actual_sha = q08_sha256_utf8_hex(raw_tick_json)
  if actual_sha != expected_sha256 {
    return Err(
      "tick raw bytes SHA-256 mismatch: expected " +
      expected_sha256 +
      ", computed " +
      actual_sha,
    )
  }
  let time_findings = lint_json_time_fields_int64(raw_tick_json)
  if !time_findings.is_empty() {
    return Err("tick JSON failed Int64 time lint: " + time_findings[0].message)
  }
  let parsed = @json.parse(
    raw_tick_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid tick JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("tick JSON root must be object")
  }
  let tick_id = match j_req_str(obj, "tick_id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid tick_id: " + s)
    Err(e) => return Err(e)
  }
  let started_at_s = match j_req_i64_epoch(obj, "started_at_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let finished_at_s = match j_req_i64_epoch(obj, "finished_at_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match j_req_str(obj, "tree") {
    Ok(s) if is_git_oid(s) => s
    Ok(s) => return Err("tick tree must be a valid 40..64-hex git OID, got: " + s)
    Err(e) => return Err(e)
  }
  match obj.get("tree_oid") {
    None => ()
    Some(String(alt_tree)) if alt_tree == tree_oid => ()
    Some(_) =>
      return Err("tick JSON has conflicting tree and tree_oid fields")
  }
  let toolchain_digest = match j_req_str(obj, "toolchain_digest") {
    Ok(s) if is_sha256(s) => s
    Ok(s) => return Err("invalid tick toolchain_digest: " + s)
    Err(e) => return Err(e)
  }
  let flat_stop : Bool? = match obj.get("host_stop_present") {
    None => None
    Some(True) => Some(true)
    Some(False) => Some(false)
    Some(_) => return Err("tick host_stop_present must be boolean")
  }
  let nested_stop : Bool? = match obj.get("host") {
    None => None
    Some(Object(host_obj)) =>
      match host_obj.get("stop_flag_present") {
        None => None
        Some(True) => Some(true)
        Some(False) => Some(false)
        Some(_) => return Err("tick host.stop_flag_present must be boolean")
      }
    Some(_) => return Err("tick host field must be JSON object")
  }
  let host_stop_present = match (flat_stop, nested_stop) {
    (Some(a), Some(b)) =>
      if a != b {
        return Err(
          "tick JSON has conflicting host_stop_present and host.stop_flag_present",
        )
      } else {
        a
      }
    (Some(a), None) => a
    (None, Some(b)) => b
    (None, None) =>
      return Err(
        "tick JSON missing required host_stop_present (or host.stop_flag_present)",
      )
  }
  let findings : Array[UnifiedWardenFinding] = []
  let mut decoded_crit = 0
  let mut decoded_high = 0
  match obj.get("findings") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(f_obj) =>
            match parse_tick_finding_obj(f_obj) {
              Ok(f) => {
                if f.severity == Critical {
                  decoded_crit += 1
                } else if f.severity == High {
                  decoded_high += 1
                }
                findings.push(f)
              }
              Err(e) => return Err("invalid finding in tick JSON: " + e)
            }
          _ => return Err("non-object entry in tick findings array")
        }
      }
    _ => return Err("missing or non-array field: findings")
  }
  match obj.get("counts") {
    None => ()
    Some(Object(cnt_obj)) => {
      match cnt_obj.get("critical") {
        None => ()
        Some(_) =>
          match j_req_int(cnt_obj, "critical") {
            Ok(c) if c == decoded_crit => ()
            Ok(c) =>
              return Err(
                "tick counts.critical (" +
                c.to_string() +
                ") contradicts decoded findings (" +
                decoded_crit.to_string() +
                ")",
              )
            Err(e) => return Err(e)
          }
      }
      match cnt_obj.get("high") {
        None => ()
        Some(_) =>
          match j_req_int(cnt_obj, "high") {
            Ok(h) if h == decoded_high => ()
            Ok(h) =>
              return Err(
                "tick counts.high (" +
                h.to_string() +
                ") contradicts decoded findings (" +
                decoded_high.to_string() +
                ")",
              )
            Err(e) => return Err(e)
          }
      }
    }
    Some(_) => return Err("tick counts field must be JSON object")
  }
  match obj.get("gate_pass") {
    None => ()
    Some(True) =>
      if host_stop_present || decoded_crit > 0 || decoded_high > 0 {
        return Err(
          "tick gate_pass=true contradicts host_stop_present or CRITICAL/HIGH findings",
        )
      }
    Some(False) =>
      if !host_stop_present && findings.is_empty() {
        return Err(
          "tick gate_pass=false contradicts empty findings and host_stop_present=false",
        )
      }
    Some(_) => return Err("tick gate_pass must be boolean")
  }
  Ok({
    tick_id,
    started_at_s,
    finished_at_s,
    tree_oid,
    toolchain_digest,
    raw_bytes: raw_tick_json,
    expected_sha256,
    host_stop_present,
    findings,
  })
}

///|
/// Parses a raw Tick-0 Receipt JSON payload, verifies raw bytes SHA-256 first,
/// verifies Int64 epoch seconds (`Q08-25`), and verifies tree hash & gate fields
/// exclusively from the verified raw bytes (`Q08-24`).
pub fn lint_tick0_receipt_json(
  raw_json : String,
  recorded_sha256 : String,
  expected_tree_oid : String,
  clock_now_s : Int64,
) -> Result[Tick0Receipt, Array[CoordFinding]] {
  if !is_sha256(recorded_sha256) {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt recorded_sha256 is not a valid 64-hex SHA-256",
      ),
    ])
  }
  let actual_sha = q08_sha256_utf8_hex(raw_json)
  if actual_sha != recorded_sha256 {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt bytes SHA-256 mismatch: expected " +
        recorded_sha256 +
        ", computed " +
        actual_sha,
      ),
    ])
  }
  let time_findings = lint_json_time_fields_int64(raw_json)
  if !time_findings.is_empty() {
    return Err(time_findings)
  }
  let parsed = @json.parse(
    raw_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "invalid Tick-0 Receipt JSON: " + err.to_string(),
        ),
      ])
  }
  let obj = match parsed {
    Object(m) => m
    _ =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Receipt root must be JSON object",
        ),
      ])
  }
  let run_id = match j_req_str(obj, "run_id") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let warden_id = match j_req_str(obj, "warden_id") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let observed_at_s = match j_req_i64_epoch(obj, "observed_at_s") {
    Ok(v) => v
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let tree_oid = match j_req_str(obj, "tree") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let gate_pass = match j_req_bool(obj, "gate_pass") {
    Ok(b) => b
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let critical_count = match j_req_int(obj, "critical") {
    Ok(v) => v
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let high_count = match j_req_int(obj, "high") {
    Ok(v) => v
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let dirty_count = match obj.get("dirty_count") {
    None => 0
    Some(_) =>
      match j_req_int(obj, "dirty_count") {
        Ok(v) => v
        Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
      }
  }
  let receipt : Tick0Receipt = {
    run_id,
    warden_id,
    observed_at_s,
    tree_oid,
    raw_bytes: raw_json,
    recorded_sha256,
    gate_pass,
    critical_count,
    high_count,
    dirty_count,
  }
  let findings = validate_decoded_tick0_receipt(
    receipt, expected_tree_oid, clock_now_s,
  )
  if findings.is_empty() {
    Ok(receipt)
  } else {
    Err(findings)
  }
}

///|
fn is_time_field_key(key : String) -> Bool {
  key.has_suffix("_s") ||
  key.has_suffix("_epoch_s") ||
  key == "timestamp" ||
  key == "observed_at" ||
  key == "expires_at" ||
  key == "started_at" ||
  key == "finished_at" ||
  key == "last_heartbeat" ||
  key == "last_progress" ||
  key == "created_at" ||
  key == "updated_at"
}

///|
fn walk_json_time_fields(
  value : Json,
  path : String,
  findings : Array[CoordFinding],
) -> Unit {
  match value {
    Object(map) =>
      for entry in map {
        let (k, v) = entry
        let child_path = if path.is_empty() { k } else { path + "." + k }
        if is_time_field_key(k) {
          match v {
            Number(_, repr=Some(raw_num)) =>
              match parse_i64_epoch_str(raw_num) {
                Ok(_) => ()
                Err(err) =>
                  findings.push(
                    coord_finding(
                      "WD-COORD-005",
                      Critical,
                      "Invalid Int64 epoch timestamp at " +
                      child_path +
                      ": " +
                      err,
                    ),
                  )
              }
            _ =>
              findings.push(
                coord_finding(
                  "WD-COORD-005",
                  Critical,
                  "Time field at " +
                  child_path +
                  " must be Int64 epoch seconds integer",
                ),
              )
          }
        } else {
          walk_json_time_fields(v, child_path, findings)
        }
      }
    Array(items) =>
      for i in 0..<items.length() {
        walk_json_time_fields(
          items[i],
          path + "[" + i.to_string() + "]",
          findings,
        )
      }
    _ => ()
  }
}

///|
/// Native lint checker verifying that every time field in a JSON gameplan or
/// receipt bundle uses Int64 epoch seconds (no date strings, no floats, no
/// scientific notation, no negatives, no Int64 overflow) (`Q08-25`).
pub fn lint_json_time_fields_int64(raw_json : String) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  let parsed = @json.parse(
    raw_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Invalid JSON during Int64 time lint: " + err.to_string(),
        ),
      )
      return findings
    }
  }
  walk_json_time_fields(parsed, "", findings)
  findings
}

///|
/// Node in the cell blocker graph (`Q08-26`).
#derive(Eq, Debug)
pub(all) struct BlockerNode {
  cell_id : String
  blocked_by : Array[String]
}

///|
/// Native lint checker verifying that the cell blocker graph is acyclic (`Q08-26`).
/// Uses deterministic Kahn topological ordering; catches self-loops, 2-cycles,
/// multi-node cycles, duplicate node ids, and dangling blocker references.
pub fn lint_blocker_graph(
  nodes : Array[BlockerNode],
) -> (Array[String], Array[CoordFinding]) {
  let findings : Array[CoordFinding] = []
  let n = nodes.length()
  let id_to_idx : Map[String, Int32] = Map([])
  for i in 0..<n {
    let cid = nodes[i].cell_id
    if !valid_identity(cid) {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Invalid cell_id in blocker graph at index " + i.to_string(),
        ),
      )
      continue
    }
    if id_to_idx.contains(cid) {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Duplicate cell_id in blocker graph: " + cid,
        ),
      )
    } else {
      id_to_idx[cid] = i
    }
  }
  let indeg = FixedArray::make(n, 0)
  let adj : Array[Array[Int32]] = Array::makei(n, fn(_) { [] })
  for i in 0..<n {
    let node = nodes[i]
    let seen : Map[String, Bool] = Map([])
    for dep in node.blocked_by {
      if seen.contains(dep) {
        findings.push(
          coord_finding(
            "WD-COORD-005",
            Critical,
            "Duplicate blocker edge " + dep + " on cell " + node.cell_id,
          ),
        )
        continue
      }
      seen[dep] = true
      if dep == node.cell_id {
        findings.push(
          coord_finding(
            "WD-COORD-005",
            Critical,
            "Self-blocking cycle on cell " + node.cell_id,
          ),
        )
        indeg[i] = indeg[i] + 1
      } else {
        match id_to_idx.get(dep) {
          None =>
            findings.push(
              coord_finding(
                "WD-COORD-005",
                Critical,
                "Dangling blocker " + dep + " on cell " + node.cell_id,
              ),
            )
          Some(dep_idx) => {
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
  let topo : Array[String] = []
  while !ready.is_empty() {
    let mut best_pos = 0
    for k in 1..<ready.length() {
      if nodes[ready[k]].cell_id < nodes[ready[best_pos]].cell_id {
        best_pos = k
      }
    }
    let u = ready[best_pos]
    let last = ready.length() - 1
    ready[best_pos] = ready[last]
    let _ = ready.pop()
    topo.push(nodes[u].cell_id)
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
        cyc.write_string(nodes[i].cell_id)
      }
    }
    findings.push(
      coord_finding(
        "WD-COORD-005",
        Critical,
        "Blocker graph cycle detected involving cells: " + cyc.to_string(),
      ),
    )
  }
  (topo, findings)
}

///|
/// Collects all transitive blocker dependencies of `start_id` using BFS.
fn transitive_blockers(
  start_id : String,
  cell_map : Map[String, UnifiedCell],
) -> Map[String, Bool] {
  let visited : Map[String, Bool] = Map([])
  let queue : Array[String] = []
  match cell_map.get(start_id) {
    Some(c) =>
      for dep in c.blocked_by {
        if !visited.contains(dep) {
          visited[dep] = true
          queue.push(dep)
        }
      }
    None => ()
  }
  let mut head = 0
  while head < queue.length() {
    let cur = queue[head]
    head = head + 1
    match cell_map.get(cur) {
      Some(c) =>
        for dep in c.blocked_by {
          if !visited.contains(dep) {
            visited[dep] = true
            queue.push(dep)
          }
        }
      None => ()
    }
  }
  visited
}

///|
/// Native lint checker rejecting any hold whose sole designated repair cell(s)
/// depend directly or transitively on held work (`Q08-28`, `Q08-29`).
/// Invokes proved kernel `@proofs.q08_hold_repair_viable`.
pub fn lint_self_blocking_holds(
  cells : Array[UnifiedCell],
  findings : Array[UnifiedWardenFinding],
) -> Array[CoordFinding] {
  let lint_findings : Array[CoordFinding] = []
  let cell_map : Map[String, UnifiedCell] = Map([])
  for c in cells {
    cell_map[c.cell_id] = c
  }
  for f in findings {
    let is_global_crit = f.scope_class.is_global() && f.severity == Critical
    let is_scoped_hold = !f.scope_class.is_global() &&
      (f.severity == Critical || f.severity == High) &&
      f.in_run_scope.effective_in_scope()
    if !is_global_crit && !is_scoped_hold {
      continue
    }
    // Identify cells directly held by `f` (every non-repair affected cell)
    let held : Map[String, Bool] = Map([])
    let repair_cells : Array[UnifiedCell] = []
    for c in cells {
      if c.repair_for == Some(f.finding_id) {
        repair_cells.push(c)
      } else if is_global_crit || finding_affects_paths(f.paths, c.owned_paths) {
        held[c.cell_id] = true
      }
    }
    // Check each designated repair cell's transitive blocker closure against `held`
    let mut viable_count : Int32 = 0
    for rc in repair_cells {
      let deps = transitive_blockers(rc.cell_id, cell_map)
      let mut depends_on_held = false
      for entry in deps {
        let (dep_id, _) = entry
        if held.contains(dep_id) {
          depends_on_held = true
          break
        }
      }
      if !depends_on_held {
        viable_count = viable_count + 1
      }
    }
    if !@proofs.q08_hold_repair_viable(repair_cells.length(), viable_count) {
      lint_findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Self-blocking hold detected (Q08-28): every designated repair cell for finding " +
          f.finding_id +
          " depends on held work",
        ),
      )
    }
  }
  lint_findings
}

///|
/// Extracts the function name after `::` from a cited kernel spec like
/// `"proofs/q08_prove.mbt::q08_dispatch_decision"`.
fn kernel_fn_name(cited : String) -> String {
  let len = cited.length()
  let mut sep = -1
  for i in 0..<(len - 1) {
    if cited[i].to_int() == 58 && cited[i + 1].to_int() == 58 {
      sep = i + 2
    }
  }
  if sep < 0 || sep >= len {
    return cited
  }
  let buf = StringBuilder()
  for i in sep..<len {
    buf.write_char(cited[i].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Call-graph / source-binding audit verifying that production coordinator code
/// calls every proved kernel cited by the plan (`Q08-29`).
/// Detects bypassed proved kernels replaced with inline duplicate predicates.
pub fn verify_production_calls_cited_kernels(
  production_sources : Array[(String, String)],
  cited_kernels : Array[String],
) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  for cited in cited_kernels {
    let fn_name = kernel_fn_name(cited)
    let call_needle = "@proofs." + fn_name + "("
    let mut found = false
    for entry in production_sources {
      let (_, src) = entry
      if src.contains(call_needle) {
        found = true
        break
      }
    }
    if !found {
      findings.push(
        coord_finding(
          "WD-SF-008",
          Critical,
          "Production coordinator code bypasses cited proved kernel " +
          cited +
          " (expected call site '" +
          call_needle +
          "')",
        ),
      )
    }
  }
  findings
}
