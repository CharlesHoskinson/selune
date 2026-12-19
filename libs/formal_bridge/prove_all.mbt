///|
/// Silverfire v1.0.0 Q04 Coordinator `prove-all` Orchestration, `NEEDS-RUN`
/// Status Reporting, and Fail-Closed Stage / Release Gate Evaluation
/// (`Q04-04`, `Q04-05`, `Q04-06`, `Q04-07`, `Q04-08`).
///
/// Gate decisions invoke the dual-prelude `moon prove` kernel in
/// `hoskinson/formal_bridge/proofs` directly.

///|
/// One scheduled obligation item inside a `prove-all` plan (`Q04-04`).
#derive(Eq, Debug)
pub(all) struct ProveAllItem {
  row : String
  backend_tool_id : String
  method_name : String
  mode : BackendMode
  target_path : String
  checker_digest : String
  limits : BackendLimits
  reads : Array[BackendReadEntry]
}

///|
/// Single-tree multi-Backend `prove-all` execution plan (`Q04-04`).
#derive(Eq, Debug)
pub(all) struct ProveAllPlan {
  tree : String
  dirty_count : Int
  dirty_paths : Array[String]
  toolchain_digest : String
  items : Array[ProveAllItem]
}

///|
/// Per-row status inside a coordinator status report (`Q04-05`).
/// `NeedsRun` exists ONLY in coordinator reports and NEVER inside a Receipt.
#derive(Eq, Debug)
pub(all) enum CoordinatorRowStatus {
  Recorded(BackendReceipt)
  NeedsRun(String)
}

///|
pub fn CoordinatorRowStatus::status_label(self : CoordinatorRowStatus) -> String {
  match self {
    Recorded(rec) => rec.result.as_str()
    NeedsRun(_) => COORDINATOR_NEEDS_RUN_STATUS
  }
}

///|
pub fn CoordinatorRowStatus::is_needs_run(self : CoordinatorRowStatus) -> Bool {
  match self {
    NeedsRun(_) => true
    Recorded(_) => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CoordinatorCheckEntry {
  row : String
  backend_tool_id : String
  tree : String
  status : CoordinatorRowStatus
  effective_cap : LatticeLevel?
  planned_mode : BackendMode
  planned_request : BackendRequest?
}

///|
/// Coordinator status report produced by `run_prove_all` or
/// `build_coordinator_status_report` (`Q04-04`, `Q04-05`).
#derive(Eq, Debug)
pub(all) struct CoordinatorStatusReport {
  tree : String
  entries : Array[CoordinatorCheckEntry]
  invoked_via_uniform_interface : Bool
}

///|
pub fn CoordinatorStatusReport::to_canonical_json(
  self : CoordinatorStatusReport,
) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"entries\":[")
  for i = 0; i < self.entries.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let e = self.entries[i]
    sb.write_string("{\"backend_tool_id\":")
    write_quoted_json_str(sb, e.backend_tool_id)
    match e.effective_cap {
      Some(cap) => {
        sb.write_string(",\"effective_cap\":")
        write_quoted_json_str(sb, cap.as_str())
      }
      None => ()
    }
    match e.status {
      Recorded(rec) => {
        sb.write_string(",\"receipt\":")
        sb.write_string(rec.to_canonical_json())
        sb.write_string(",\"status\":")
        write_quoted_json_str(sb, rec.result.as_str())
      }
      NeedsRun(reason) => {
        sb.write_string(",\"needs_run_reason\":")
        write_quoted_json_str(sb, reason)
        sb.write_string(",\"status\":")
        write_quoted_json_str(sb, COORDINATOR_NEEDS_RUN_STATUS)
      }
    }
    sb.write_string(",\"row\":")
    write_quoted_json_str(sb, e.row)
    sb.write_string(",\"tree\":")
    write_quoted_json_str(sb, e.tree)
    sb.write_char('}')
  }
  sb.write_string("],\"invoked_via_uniform_interface\":")
  sb.write_string(if self.invoked_via_uniform_interface { "true" } else { "false" })
  sb.write_string(",\"schema\":\"silverfire-coordinator-report/1\",\"tree\":")
  write_quoted_json_str(sb, self.tree)
  sb.write_char('}')
  sb.to_string()
}

///|
fn array_contains_str(xs : Array[String], needle : String) -> Bool {
  for s in xs {
    if s == needle {
      return true
    }
  }
  false
}

///|
/// Execute `prove-all` across every scheduled `(row, backend)` item strictly
/// through `BackendRegistry::invoke` on ONE active tree (`Q04-04`).
///
/// Any scheduled item whose Backend plugin is not registered (or excluded by
/// `execute_tools`) is reported as `CoordinatorRowStatus::NeedsRun` with NO
/// `Receipt` emitted (`Q04-05`).
pub fn run_prove_all(
  registry : BackendRegistry,
  plan : ProveAllPlan,
  execute_tools? : Array[String]? = None,
) -> Result[CoordinatorStatusReport, BackendError] {
  if !is_valid_git_tree_sha(plan.tree) {
    return Err(
      InvalidField(
        field="plan.tree",
        detail="prove-all requires a valid single active tree SHA: " + plan.tree,
      ),
    )
  }
  if plan.dirty_count < 0 {
    return Err(
      InvalidField(field="plan.dirty_count", detail="dirty_count must be >= 0"),
    )
  }
  if !is_valid_sha256_hex(plan.toolchain_digest) {
    return Err(
      InvalidField(
        field="plan.toolchain_digest",
        detail="must be 64-char lowercase hex sha256",
      ),
    )
  }
  let entries : Array[CoordinatorCheckEntry] = []
  let seen_plan_keys : Map[String, Bool] = Map([])
  let consumed_digests : Map[String, String] = Map([])
  for item in plan.items {
    if !is_valid_row_key(item.row) {
      return Err(
        InvalidField(field="item.row", detail="invalid row key: " + item.row),
      )
    }
    let item_key = item.row + "\u0000" + item.backend_tool_id
    if seen_plan_keys.contains(item_key) {
      return Err(
        CoordinatorAuditFailed(
          "duplicate planned invocation for (" +
          item.row +
          ", " +
          item.backend_tool_id +
          ")",
        ),
      )
    }
    seen_plan_keys[item_key] = true
    let req : BackendRequest = {
      row: item.row,
      backend_tool_id: item.backend_tool_id,
      tree: plan.tree,
      dirty_count: plan.dirty_count,
      dirty_paths: plan.dirty_paths,
      method_name: item.method_name,
      mode: item.mode,
      checker_digest: item.checker_digest,
      toolchain_digest: plan.toolchain_digest,
      target_path: item.target_path,
      limits: item.limits,
      reads: item.reads,
    }
    let scheduled_now = match execute_tools {
      Some(allow) => array_contains_str(allow, item.backend_tool_id)
      None => true
    }
    if !scheduled_now {
      let cap_opt = match registry.get_registration(item.backend_tool_id) {
        Some(r) => Some(r.effective_max)
        None => None
      }
      entries.push({
        row: item.row,
        backend_tool_id: item.backend_tool_id,
        tree: plan.tree,
        status: NeedsRun("backend run deferred on active tree"),
        effective_cap: cap_opt,
        planned_mode: item.mode,
        planned_request: Some(req),
      })
      continue
    }
    if !registry.has_plugin(item.backend_tool_id) {
      let cap_opt = match registry.get_registration(item.backend_tool_id) {
        Some(r) => Some(r.effective_max)
        None => None
      }
      entries.push({
        row: item.row,
        backend_tool_id: item.backend_tool_id,
        tree: plan.tree,
        status: NeedsRun(
          "no live backend plugin registered for tool_id=" + item.backend_tool_id,
        ),
        effective_cap: cap_opt,
        planned_mode: item.mode,
        planned_request: Some(req),
      })
      continue
    }
    let inv = match registry.invoke(req) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    match consumed_digests.get(inv.receipt.receipt_sha256) {
      Some(prev_owner) =>
        return Err(
          CoordinatorAuditFailed(
            "receipt digest " +
            inv.receipt.receipt_sha256 +
            " already bound to " +
            prev_owner,
          ),
        )
      None =>
        consumed_digests[inv.receipt.receipt_sha256] = item.row +
          ":" +
          item.backend_tool_id
    }
    entries.push({
      row: inv.row,
      backend_tool_id: inv.backend_tool_id,
      tree: inv.tree,
      status: Recorded(inv.receipt),
      effective_cap: Some(inv.effective_cap),
      planned_mode: item.mode,
      planned_request: Some(req),
    })
  }
  Ok({ tree: plan.tree, entries, invoked_via_uniform_interface: true })
}

///|
/// Build a coordinator status report from collected evidence Receipts bound to a
/// full `ProveAllPlan` (`W2-02` / `Q04-04`..`Q04-08`).
/// Validates EVERY planned input (exact `tool_id`, `checker_digest`, `method_name`,
/// `toolchain_digest`, `reads`, `row`, `tree`, dirty state, and per-run cap),
/// binds each verified receipt uniquely to at most ONE planned invocation, and
/// rejects ambiguous duplicate receipts or unregistered tools.
pub fn build_coordinator_status_report_for_plan(
  plan : ProveAllPlan,
  receipts : Array[BackendReceipt],
  registry : BackendRegistry,
) -> Result[CoordinatorStatusReport, BackendError] {
  if !is_valid_git_tree_sha(plan.tree) {
    return Err(
      InvalidField(
        field="plan.tree",
        detail="invalid active tree SHA: " + plan.tree,
      ),
    )
  }
  if plan.dirty_count < 0 {
    return Err(
      InvalidField(field="plan.dirty_count", detail="dirty_count must be >= 0"),
    )
  }
  if !is_valid_sha256_hex(plan.toolchain_digest) {
    return Err(
      InvalidField(
        field="plan.toolchain_digest",
        detail="must be 64-char lowercase hex sha256",
      ),
    )
  }
  for rec in receipts {
    match rec.verify_self_digest() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if !@proofs.backend_receipt_kind_allowed(
        rec.kind.code(),
        rec.issuer.role.code(),
      ) {
      return Err(
        ForbiddenReceiptKind(
          kind=rec.kind.as_str(),
          issuer_role=rec.issuer.role.as_str(),
        ),
      )
    }
  }
  let entries : Array[CoordinatorCheckEntry] = []
  let seen_items : Map[String, Bool] = Map([])
  let consumed_idx : Map[Int, Bool] = Map([])
  let consumed_digests : Map[String, Bool] = Map([])
  for item in plan.items {
    if !is_valid_row_key(item.row) {
      return Err(
        InvalidField(field="item.row", detail="invalid row key: " + item.row),
      )
    }
    let item_key = item.row + "\u0000" + item.backend_tool_id
    if seen_items.contains(item_key) {
      return Err(
        CoordinatorAuditFailed(
          "duplicate planned invocation for (" +
          item.row +
          ", " +
          item.backend_tool_id +
          ")",
        ),
      )
    }
    seen_items[item_key] = true
    let req : BackendRequest = {
      row: item.row,
      backend_tool_id: item.backend_tool_id,
      tree: plan.tree,
      dirty_count: plan.dirty_count,
      dirty_paths: plan.dirty_paths,
      method_name: item.method_name,
      mode: item.mode,
      checker_digest: item.checker_digest,
      toolchain_digest: plan.toolchain_digest,
      target_path: item.target_path,
      limits: item.limits,
      reads: item.reads,
    }
    // Exact tool_id match ONLY (NEVER family alias!)
    let matches : Array[(Int, BackendReceipt)] = []
    for idx = 0; idx < receipts.length(); idx = idx + 1 {
      let rec = receipts[idx]
      if rec.row == item.row &&
        rec.backend == item.backend_tool_id &&
        rec.tree == plan.tree {
        matches.push((idx, rec))
      }
    }
    if matches.length() > 1 {
      return Err(
        CoordinatorAuditFailed(
          "ambiguous duplicate receipts for (" +
          item.row +
          ", " +
          item.backend_tool_id +
          ")",
        ),
      )
    }
    if matches.length() == 0 {
      let cap_opt = match registry.get_registration(item.backend_tool_id) {
        Some(r) => Some(r.effective_max)
        None => None
      }
      entries.push({
        row: item.row,
        backend_tool_id: item.backend_tool_id,
        tree: plan.tree,
        status: NeedsRun(
          "missing current-tree evidence receipt on " + plan.tree,
        ),
        effective_cap: cap_opt,
        planned_mode: item.mode,
        planned_request: Some(req),
      })
      continue
    }
    let (midx, rec) = matches[0]
    if consumed_idx.contains(midx) || consumed_digests.contains(rec.receipt_sha256) {
      return Err(
        CoordinatorAuditFailed(
          "receipt digest " +
          rec.receipt_sha256 +
          " already consumed by another planned invocation",
        ),
      )
    }
    let reg = match registry.get_registration(item.backend_tool_id) {
      Some(r) => r
      None => return Err(PluginNotRegistered(item.backend_tool_id))
    }
    let validated = match validate_backend_receipt_for_request(req, reg, rec) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    consumed_idx[midx] = true
    consumed_digests[rec.receipt_sha256] = true
    entries.push({
      row: item.row,
      backend_tool_id: item.backend_tool_id,
      tree: plan.tree,
      status: Recorded(validated.receipt),
      effective_cap: Some(validated.effective_cap),
      planned_mode: item.mode,
      planned_request: Some(req),
    })
  }
  Ok({ tree: plan.tree, entries, invoked_via_uniform_interface: true })
}

///|
/// Build a coordinator status report from collected evidence Receipts on
/// `active_tree` (`Q04-05`). Any required `(row, backend)` lacking a current-tree
/// evidence Receipt is explicitly reported as `NeedsRun` (never omitted and never
/// written as a Receipt result word).
pub fn build_coordinator_status_report(
  active_tree : String,
  required_items : Array[(String, String)],
  receipts : Array[BackendReceipt],
  registry : BackendRegistry,
  planned_modes? : Map[String, BackendMode] = Map([]),
  planned_requests? : Map[String, BackendRequest] = Map([]),
) -> Result[CoordinatorStatusReport, BackendError] {
  if !is_valid_git_tree_sha(active_tree) {
    return Err(
      InvalidField(
        field="active_tree",
        detail="invalid active tree SHA: " + active_tree,
      ),
    )
  }
  // Pre-validate every supplied receipt for self-digest and evidence-only kind (Q04-07)
  for rec in receipts {
    match rec.verify_self_digest() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if !@proofs.backend_receipt_kind_allowed(
        rec.kind.code(),
        rec.issuer.role.code(),
      ) {
      return Err(
        ForbiddenReceiptKind(
          kind=rec.kind.as_str(),
          issuer_role=rec.issuer.role.as_str(),
        ),
      )
    }
  }
  let entries : Array[CoordinatorCheckEntry] = []
  let seen_req_keys : Map[String, Bool] = Map([])
  let consumed_idx : Map[Int, Bool] = Map([])
  let consumed_digests : Map[String, Bool] = Map([])
  for pair in required_items {
    let (row, tool_id) = pair
    let req_key = row + "\u0000" + tool_id
    if seen_req_keys.contains(req_key) {
      return Err(
        CoordinatorAuditFailed(
          "duplicate required invocation (" + row + ", " + tool_id + ")",
        ),
      )
    }
    seen_req_keys[req_key] = true
    let reg_opt = registry.get_registration(tool_id)
    let cap_opt = match reg_opt {
      Some(r) => Some(r.effective_max)
      None => None
    }
    // Exact tool_id match ONLY — NEVER family-name alias matching (W2-02)
    let matches : Array[(Int, BackendReceipt)] = []
    for idx = 0; idx < receipts.length(); idx = idx + 1 {
      let rec = receipts[idx]
      if rec.row == row && rec.backend == tool_id && rec.tree == active_tree {
        matches.push((idx, rec))
      }
    }
    if matches.length() > 1 {
      return Err(
        CoordinatorAuditFailed(
          "ambiguous duplicate receipts matching (" + row + ", " + tool_id + ")",
        ),
      )
    }
    let plan_mode = match planned_modes.get(row + "\u0000" + tool_id) {
      Some(m) => m
      None =>
        match planned_modes.get(tool_id) {
          Some(m) => m
          None => ModeBounded
        }
    }
    let plan_req_opt = match planned_requests.get(row + "\u0000" + tool_id) {
      Some(r) => Some(r)
      None => None
    }
    if matches.length() == 1 {
      let (midx, rec) = matches[0]
      if consumed_idx.contains(midx) ||
        consumed_digests.contains(rec.receipt_sha256) {
        return Err(
          CoordinatorAuditFailed(
            "receipt digest " +
            rec.receipt_sha256 +
            " already consumed by another required check",
          ),
        )
      }
      let reg = match reg_opt {
        Some(r) => r
        None => return Err(PluginNotRegistered(tool_id))
      }
      // Require an independent planned_request for EVERY imported receipt (W2-02)
      let req = match plan_req_opt {
        Some(r) => r
        None => return Err(MissingPlannedRequest(row~, backend_tool_id=tool_id))
      }
      if req.row != row {
        return Err(
          RequestReceiptMismatch(field="row", expected=row, actual=req.row),
        )
      }
      if req.backend_tool_id != tool_id {
        return Err(
          RequestReceiptMismatch(
            field="backend_tool_id",
            expected=tool_id,
            actual=req.backend_tool_id,
          ),
        )
      }
      if req.tree != active_tree {
        return Err(
          RequestReceiptMismatch(
            field="tree",
            expected=active_tree,
            actual=req.tree,
          ),
        )
      }
      let validated = match validate_backend_receipt_for_request(req, reg, rec) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      consumed_idx[midx] = true
      consumed_digests[rec.receipt_sha256] = true
      entries.push({
        row,
        backend_tool_id: tool_id,
        tree: active_tree,
        status: Recorded(validated.receipt),
        effective_cap: Some(validated.effective_cap),
        planned_mode: req.mode,
        planned_request: Some(req),
      })
    } else {
      entries.push({
        row,
        backend_tool_id: tool_id,
        tree: active_tree,
        status: NeedsRun("missing current-tree evidence receipt on " + active_tree),
        effective_cap: cap_opt,
        planned_mode: plan_mode,
        planned_request: plan_req_opt,
      })
    }
  }
  Ok({ tree: active_tree, entries, invoked_via_uniform_interface: true })
}

///|
/// Audit a coordinator status report (`Q04-04`, `Q04-05`, `Q04-07` negative controls):
/// - Rejects reports not produced through the uniform Backend interface
/// - Rejects divergent trees across entries or receipts
/// - Rejects reports omitting any required `(row, backend)` obligation
/// - Rejects any receipt carrying prohibited kind (`gate` / `run-open`)
pub fn audit_coordinator_status_report(
  report : CoordinatorStatusReport,
  required_items : Array[(String, String)],
  active_tree : String,
) -> Result[Unit, BackendError] {
  if !report.invoked_via_uniform_interface {
    return Err(
      CoordinatorAuditFailed(
        "prove-all bypassed the uniform Backend interface",
      ),
    )
  }
  if report.tree != active_tree {
    return Err(
      CoordinatorAuditFailed(
        "report tree " + report.tree + " != active tree " + active_tree,
      ),
    )
  }
  let seen_entry_keys : Map[String, Bool] = Map([])
  let seen_receipt_digests : Map[String, Bool] = Map([])
  for e in report.entries {
    let ekey = e.row + "\u0000" + e.backend_tool_id
    if seen_entry_keys.contains(ekey) {
      return Err(
        CoordinatorAuditFailed(
          "duplicate coordinator entry for (" +
          e.row +
          ", " +
          e.backend_tool_id +
          ")",
        ),
      )
    }
    seen_entry_keys[ekey] = true
    if e.tree != active_tree {
      return Err(
        CoordinatorAuditFailed(
          "entry for row " +
          e.row +
          " recorded on divergent tree " +
          e.tree +
          " (expected " +
          active_tree +
          ")",
        ),
      )
    }
    match e.status {
      Recorded(rec) => {
        match e.planned_request {
          None =>
            return Err(
              MissingPlannedRequest(row=e.row, backend_tool_id=e.backend_tool_id),
            )
          Some(req) =>
            if req.row != e.row ||
              req.backend_tool_id != e.backend_tool_id ||
              req.tree != active_tree {
              return Err(
                CoordinatorAuditFailed(
                  "planned_request identity mismatch for (" +
                  e.row +
                  ", " +
                  e.backend_tool_id +
                  ")",
                ),
              )
            }
        }
        match rec.verify_self_digest() {
          Ok(_) => ()
          Err(err) => return Err(err)
        }
        if rec.backend != e.backend_tool_id {
          return Err(
            CoordinatorAuditFailed(
              "receipt backend " +
              rec.backend +
              " does not equal exact required tool_id " +
              e.backend_tool_id,
            ),
          )
        }
        if seen_receipt_digests.contains(rec.receipt_sha256) {
          return Err(
            CoordinatorAuditFailed(
              "duplicate receipt digest reused in report: " + rec.receipt_sha256,
            ),
          )
        }
        seen_receipt_digests[rec.receipt_sha256] = true
        if rec.tree != active_tree {
          return Err(
            CoordinatorAuditFailed(
              "receipt for row " +
              e.row +
              " bound to divergent tree " +
              rec.tree +
              " (expected " +
              active_tree +
              ")",
            ),
          )
        }
        if !@proofs.backend_receipt_kind_allowed(
            rec.kind.code(),
            rec.issuer.role.code(),
          ) {
          return Err(
            ForbiddenReceiptKind(
              kind=rec.kind.as_str(),
              issuer_role=rec.issuer.role.as_str(),
            ),
          )
        }
      }
      NeedsRun(_) => ()
    }
  }
  for pair in required_items {
    let (row, tool_id) = pair
    let mut found = false
    for e in report.entries {
      if e.row == row && e.backend_tool_id == tool_id {
        found = true
        break
      }
    }
    if !found {
      return Err(
        CoordinatorAuditFailed(
          "required check (" +
          row +
          ", " +
          tool_id +
          ") omitted from coordinator status report",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Reject custom aggregate verdict files / bespoke prove-all JSON outputs
/// (`Q04-04` negative control).
pub fn audit_prove_all_raw_json(
  raw_json : String,
  active_tree : String,
) -> Result[Unit, BackendError] {
  let root = match parse_json_strict(raw_json) {
    Ok(v) => v
    Err(e) => return Err(InvalidJson(e))
  }
  let obj = match root {
    JObj(m) => m
    _ =>
      return Err(
        CoordinatorAuditFailed("prove-all output root must be a JSON object"),
      )
  }
  if obj.contains("custom_verdict") ||
    obj.contains("aggregate_verdict") ||
    obj.contains("summary_status") {
    return Err(
      CoordinatorAuditFailed(
        "custom aggregate verdict type is prohibited by Q04-04",
      ),
    )
  }
  let schema = match obj_get_str(obj, "schema") {
    Ok(s) => s
    Err(_) =>
      return Err(
        CoordinatorAuditFailed(
          "prove-all report missing required schema silverfire-coordinator-report/1",
        ),
      )
  }
  if schema != "silverfire-coordinator-report/1" {
    return Err(
      CoordinatorAuditFailed(
        "unexpected prove-all report schema (bespoke format rejected): " + schema,
      ),
    )
  }
  let uniform = match obj_get_bool(obj, "invoked_via_uniform_interface") {
    Ok(b) => b
    Err(_) => false
  }
  if !uniform {
    return Err(
      CoordinatorAuditFailed(
        "prove-all report was not produced via uniform Backend interface",
      ),
    )
  }
  let tree = match obj_get_str(obj, "tree") {
    Ok(s) => s
    Err(e) => return Err(CoordinatorAuditFailed(e))
  }
  if tree != active_tree {
    return Err(
      CoordinatorAuditFailed(
        "prove-all tree " + tree + " != active tree " + active_tree,
      ),
    )
  }
  let entries = match obj_get_arr(obj, "entries") {
    Ok(a) => a
    Err(e) => return Err(CoordinatorAuditFailed(e))
  }
  for item in entries {
    match item {
      JObj(em) => {
        let et = match obj_get_str(em, "tree") {
          Ok(s) => s
          Err(e) => return Err(CoordinatorAuditFailed(e))
        }
        if et != active_tree {
          return Err(
            CoordinatorAuditFailed(
              "prove-all entry bound to divergent tree: " + et,
            ),
          )
        }
        let st = match obj_get_str(em, "status") {
          Ok(s) => s
          Err(e) => return Err(CoordinatorAuditFailed(e))
        }
        if st == COORDINATOR_NEEDS_RUN_STATUS {
          if em.contains("receipt") {
            return Err(
              CoordinatorAuditFailed(
                "NEEDS-RUN entry must NOT carry a Receipt object (Q04-05)",
              ),
            )
          }
        } else {
          match parse_evidence_verdict_strict(st) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          match em.get("receipt") {
            Some(JObj(rm)) => {
              let rec_schema = match obj_get_str(rm, "schema") {
                Ok(s) => s
                Err(_) => ""
              }
              if rec_schema != SILVERFIRE_EVIDENCE_SCHEMA_V2 {
                return Err(
                  CoordinatorAuditFailed(
                    "entry receipt is not silverfire-evidence/2",
                  ),
                )
              }
              let rec_tree = match obj_get_str(rm, "tree") {
                Ok(s) => s
                Err(_) => ""
              }
              if rec_tree != active_tree {
                return Err(
                  CoordinatorAuditFailed(
                    "entry receipt tree " + rec_tree + " != " + active_tree,
                  ),
                )
              }
              let rec_kind = match obj_get_str(rm, "kind") {
                Ok(s) => s
                Err(_) => ""
              }
              if rec_kind != "evidence" {
                return Err(
                  ForbiddenReceiptKind(kind=rec_kind, issuer_role="unknown"),
                )
              }
              let rec_res = match obj_get_str(rm, "result") {
                Ok(s) => s
                Err(_) => ""
              }
              match parse_evidence_verdict_strict(rec_res) {
                Ok(_) => ()
                Err(e) => return Err(e)
              }
            }
            _ =>
              return Err(
                CoordinatorAuditFailed(
                  "non-NEEDS-RUN entry must carry a silverfire-evidence/2 receipt",
                ),
              )
          }
        }
      }
      _ =>
        return Err(
          CoordinatorAuditFailed("prove-all entry must be a JSON object"),
        )
    }
  }
  Ok(())
}

///|
/// Fail-closed Stage / Release Gate evaluation result (`Q04-06`, `Q04-07`, `Q04-08`).
#derive(Eq, Debug)
pub(all) struct GateEvaluationResult {
  gate_passes : Bool
  is_release_gate : Bool
  required_total : Int
  passed_count : Int
  needs_run_rows : Array[String]
  failed_rows : Array[String]
  dirty_rejected_rows : Array[String]
  kind_rejected_rows : Array[String]
  cap_rejected_rows : Array[String]
  reasons : Array[String]
}

///|
fn evaluate_gate_internal(
  report : CoordinatorStatusReport,
  required_items : Array[(String, String)],
  registry : BackendRegistry,
  is_release_gate : Bool,
) -> GateEvaluationResult {
  let needs_run_rows : Array[String] = []
  let failed_rows : Array[String] = []
  let dirty_rejected_rows : Array[String] = []
  let kind_rejected_rows : Array[String] = []
  let cap_rejected_rows : Array[String] = []
  let reasons : Array[String] = []
  let mut passed_count = 0

  if !report.invoked_via_uniform_interface {
    reasons.push("coordinator report bypassed uniform Backend interface (Q04-04)")
    return {
      gate_passes: false,
      is_release_gate,
      required_total: required_items.length(),
      passed_count: 0,
      needs_run_rows,
      failed_rows,
      dirty_rejected_rows,
      kind_rejected_rows,
      cap_rejected_rows,
      reasons,
    }
  }

  let seen_req_keys : Map[String, Bool] = Map([])
  let consumed_digests : Map[String, String] = Map([])
  for pair in required_items {
    let (row, tool_id) = pair
    let req_key = row + "\u0000" + tool_id
    if seen_req_keys.contains(req_key) {
      failed_rows.push(row)
      reasons.push(
        "duplicate required invocation (" + row + ", " + tool_id + ") (W2-02)",
      )
      continue
    }
    seen_req_keys[req_key] = true
    let matched_entries : Array[CoordinatorCheckEntry] = []
    for e in report.entries {
      if e.row == row && e.backend_tool_id == tool_id {
        matched_entries.push(e)
      }
    }
    if matched_entries.length() > 1 {
      failed_rows.push(row)
      reasons.push(
        "ambiguous duplicate coordinator entries for (" +
        row +
        ", " +
        tool_id +
        ") (W2-02)",
      )
      continue
    }
    let entry_opt : CoordinatorCheckEntry? = if matched_entries.length() == 1 {
      Some(matched_entries[0])
    } else {
      None
    }
    match entry_opt {
      None => {
        needs_run_rows.push(row)
        reasons.push(
          "row " + row + " (" + tool_id + ") omitted from report => NEEDS-RUN",
        )
      }
      Some(entry) =>
        match entry.status {
          NeedsRun(reason) => {
            // Proved kernel check: NEEDS-RUN NEVER passes (Q04-06)
            let ok = @proofs.gate_check_passes_kernel(
              false, true, 0, 0, 6, true, true, is_release_gate, 0, 0,
            )
            if !ok {
              needs_run_rows.push(row)
              reasons.push(
                "row " + row + " (" + tool_id + ") is NEEDS-RUN: " + reason,
              )
            }
          }
          Recorded(rec) => {
            let digest_ok = rec.verify_self_digest() is Ok(_)
            let kind_ok = @proofs.backend_receipt_kind_allowed(
              rec.kind.code(),
              rec.issuer.role.code(),
            )
            if !kind_ok {
              kind_rejected_rows.push(row)
              reasons.push(
                "row " +
                row +
                " rejected: prohibited receipt kind=" +
                rec.kind.as_str() +
                " role=" +
                rec.issuer.role.as_str() +
                " (Q04-07)",
              )
            }
            // W2-02: exact tool_id match ONLY + unique receipt binding + LIVE registration required
            let exact_tool_ok = rec.backend == tool_id
            if !exact_tool_ok {
              reasons.push(
                "row " +
                row +
                " rejected: receipt backend '" +
                rec.backend +
                "' != exact required tool_id '" +
                tool_id +
                "' (W2-02)",
              )
            }
            let unique_receipt_ok = match
              consumed_digests.get(rec.receipt_sha256) {
              Some(prev_owner) => {
                reasons.push(
                  "row " +
                  row +
                  " rejected: receipt digest " +
                  rec.receipt_sha256 +
                  " already consumed by " +
                  prev_owner +
                  " (W2-02)",
                )
                false
              }
              None => {
                consumed_digests[rec.receipt_sha256] = row + ":" + tool_id
                true
              }
            }
            let reg_opt = registry.get_registration(tool_id)
            let live_reg_ok = reg_opt is Some(_)
            if !live_reg_ok {
              reasons.push(
                "row " +
                row +
                " rejected: unregistered backend plugin '" +
                tool_id +
                "' (no entry-supplied cap fallback permitted, W2-02)",
              )
            }
            let req_match_ok = match (entry.planned_request, reg_opt) {
              (Some(req), Some(reg)) =>
                match validate_backend_receipt_for_request(req, reg, rec) {
                  Ok(_) => true
                  Err(err) => {
                    reasons.push(
                      "row " +
                      row +
                      " rejected: planned request/receipt mismatch: " +
                      err.to_string() +
                      " (W2-02)",
                    )
                    false
                  }
                }
              (Some(_), None) => false
              (None, _) => {
                reasons.push(
                  "row " +
                  row +
                  " rejected: missing-planned-request (unplanned-receipt-refused, W2-02)",
                )
                false
              }
            }
            let tree_matches = entry.tree == report.tree &&
              rec.tree == report.tree &&
              rec.row == row &&
              exact_tool_ok &&
              unique_receipt_ok &&
              live_reg_ok &&
              req_match_ok
            let cap_ok = match reg_opt {
              Some(reg) => {
                let run_cap = compute_effective_run_cap(
                  reg,
                  entry.planned_mode,
                  rec,
                )
                @proofs.receipt_level_within_cap(
                  rec.evidence_level.to_rank(),
                  run_cap.to_rank(),
                )
              }
              None => false
            }
            if live_reg_ok && !cap_ok {
              cap_rejected_rows.push(row)
              reasons.push(
                "row " +
                row +
                " rejected: evidence_level " +
                rec.evidence_level.as_str() +
                " exceeds per-run effective cap (W2-01 / Q04-03)",
              )
            }
            let (req_dirty_c, req_dirty_p) = match entry.planned_request {
              Some(req) => (req.dirty_count, req.dirty_paths.length())
              None => (0, 0)
            }
            let clean_ok = @proofs.release_gate_request_and_receipt_clean_kernel(
              req_dirty_c,
              req_dirty_p,
              rec.dirty_count,
              rec.dirty_paths.length(),
            )
            if is_release_gate && !clean_ok {
              dirty_rejected_rows.push(row)
              reasons.push(
                "row " +
                row +
                " rejected at release Gate: req_dirty=" +
                req_dirty_c.to_string() +
                "/" +
                req_dirty_p.to_string() +
                ", rec_dirty=" +
                rec.dirty_count.to_string() +
                "/" +
                rec.dirty_paths.length().to_string() +
                " (Q04-08 / W2-02)",
              )
            }
            let eff_dirty_count = if req_dirty_c != 0 {
              req_dirty_c
            } else {
              rec.dirty_count
            }
            let eff_dirty_paths = if req_dirty_p > rec.dirty_paths.length() {
              req_dirty_p
            } else {
              rec.dirty_paths.length()
            }
            let check_passes = digest_ok &&
              @proofs.gate_check_passes_kernel(
                true,
                false,
                rec.kind.code(),
                rec.issuer.role.code(),
                rec.result.code(),
                tree_matches,
                cap_ok,
                is_release_gate,
                eff_dirty_count,
                eff_dirty_paths,
              )
            if check_passes {
              passed_count = passed_count + 1
            } else if kind_ok &&
              (!live_reg_ok || cap_ok) &&
              (!is_release_gate || clean_ok) {
              failed_rows.push(row)
              reasons.push(
                "row " +
                row +
                " failed gate check: verdict=" +
                rec.result.as_str() +
                ", tree_matches=" +
                tree_matches.to_string() +
                ", digest_ok=" +
                digest_ok.to_string(),
              )
            }
          }
        }
    }
  }

  let gate_passes = @proofs.stage_gate_aggregate_passes_kernel(
    required_items.length(),
    passed_count,
    needs_run_rows.length(),
    failed_rows.length(),
    dirty_rejected_rows.length(),
    kind_rejected_rows.length(),
    cap_rejected_rows.length(),
  )
  if required_items.length() == 0 {
    reasons.push("zero required checks cannot pass a Gate")
  }
  {
    gate_passes,
    is_release_gate,
    required_total: required_items.length(),
    passed_count,
    needs_run_rows,
    failed_rows,
    dirty_rejected_rows,
    kind_rejected_rows,
    cap_rejected_rows,
    reasons,
  }
}

///|
/// Evaluate a stage Gate (`Q04-06`, `Q04-07`).
/// Any `NEEDS-RUN` entry or prohibited receipt kind blocks stage exit.
pub fn evaluate_stage_gate(
  report : CoordinatorStatusReport,
  required_items : Array[(String, String)],
  registry : BackendRegistry,
) -> GateEvaluationResult {
  evaluate_gate_internal(report, required_items, registry, false)
}

///|
/// Evaluate a release Gate (`Q04-06`, `Q04-07`, `Q04-08`).
/// Rejects `NEEDS-RUN`, prohibited receipt kinds, cap violations, AND any
/// dirty-tree receipt (`dirty_count > 0` or non-empty `dirty_paths`).
pub fn evaluate_release_gate(
  report : CoordinatorStatusReport,
  required_items : Array[(String, String)],
  registry : BackendRegistry,
) -> GateEvaluationResult {
  evaluate_gate_internal(report, required_items, registry, true)
}

///|
/// Live git workspace identity resolved from `git rev-parse HEAD^{tree}` and
/// `git status --porcelain` (`W2-17`).
#derive(Eq, Debug)
pub(all) struct LiveGitWorkspaceState {
  repo_root : String
  tree_oid : String
  dirty_count : Int
  dirty_paths : Array[String]
}

///|
/// Reconcile optional CLI overrides (`--tree`, `--dirty`/`--dirty-count`,
/// `--dirty-path(s)`) against the live resolved git workspace state (`W2-17`).
/// Rejects placeholder all-zero tree OIDs and ANY override that contradicts the
/// live git tree OID or live git dirtiness fail-closed.
pub fn reconcile_live_git_overrides(
  live : LiveGitWorkspaceState,
  tree_override~ : String?,
  dirty_count_override~ : Int?,
  dirty_paths_override~ : Array[String]?,
) -> Result[LiveGitWorkspaceState, BackendError] {
  if !is_valid_git_tree_sha(live.tree_oid) {
    return Err(
      InvalidField(
        field="tree",
        detail="invalid or placeholder live git HEAD^{tree} OID: " +
        live.tree_oid,
      ),
    )
  }
  if live.dirty_count < 0 {
    return Err(
      InvalidField(field="dirty_count", detail="live dirty_count must be >= 0"),
    )
  }
  let canon_live_paths = sort_strings_utf8_fb(live.dirty_paths, dedup=true)
  let eff_live_dirty = if canon_live_paths.length() > live.dirty_count {
    canon_live_paths.length()
  } else {
    live.dirty_count
  }
  match tree_override {
    Some(t) => {
      if !is_valid_git_tree_sha(t) {
        return Err(
          InvalidField(
            field="tree",
            detail="invalid or all-zero placeholder --tree OID: " + t,
          ),
        )
      }
      if t != live.tree_oid {
        return Err(
          InvalidField(
            field="tree",
            detail="tree-override-contradiction: --tree '" +
            t +
            "' contradicts live git HEAD^{tree} '" +
            live.tree_oid +
            "'",
          ),
        )
      }
    }
    None => ()
  }
  match dirty_count_override {
    Some(dc) => {
      if dc < 0 {
        return Err(
          InvalidField(field="dirty_count", detail="dirty_count must be >= 0"),
        )
      }
      if dc != eff_live_dirty {
        return Err(
          InvalidField(
            field="dirty_count",
            detail="dirty-override-contradiction: --dirty/--dirty-count " +
            dc.to_string() +
            " contradicts live git dirty count " +
            eff_live_dirty.to_string(),
          ),
        )
      }
    }
    None => ()
  }
  match dirty_paths_override {
    Some(dp) => {
      let canon_ov = sort_strings_utf8_fb(dp, dedup=true)
      if canon_ov != canon_live_paths {
        return Err(
          InvalidField(
            field="dirty_paths",
            detail="dirty-override-contradiction: --dirty-path(s) (" +
            canon_ov.length().to_string() +
            ") contradict live git status --porcelain (" +
            canon_live_paths.length().to_string() +
            ")",
          ),
        )
      }
    }
    None => ()
  }
  Ok({
    repo_root: live.repo_root,
    tree_oid: live.tree_oid,
    dirty_count: eff_live_dirty,
    dirty_paths: canon_live_paths,
  })
}

///|
/// Standalone release-gate tree cleanliness check (`Q04-08`).
pub fn verify_release_receipt_clean_tree(
  receipt : BackendReceipt,
) -> Result[Unit, BackendError] {
  if !@proofs.release_gate_clean_tree_kernel(
      receipt.dirty_count,
      receipt.dirty_paths.length(),
    ) {
    return Err(
      DirtyTreeRejected(
        dirty_count=receipt.dirty_count,
        dirty_paths=receipt.dirty_paths,
      ),
    )
  }
  Ok(())
}
