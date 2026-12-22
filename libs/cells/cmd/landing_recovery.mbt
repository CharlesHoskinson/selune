///|
/// Git publishes main and consumes candidate refs atomically. A process
/// can stop before updating SQLite, including before recording git_landed.
/// Recover only the exact, journaled first-parent merge and frozen OIDs.
/// Never infer success from a missing ref alone or republish a commit.
fn WorktreeCellsManager::recover_landed_queue(
  self : WorktreeCellsManager,
) -> Result[Unit, HostError] {
  let pending = match self.db.list_journal_ops(incomplete_only=true) {
    Ok(rows) => rows
    Err(e) => return Err(e)
  }
  for row in pending {
    if row.op_type != "land" || (row.phase != "cas_pending" && row.phase != "git_landed") {
      continue
    }
    let target = row.target_commit.unwrap_or("")
    let previous = row.expected_head.unwrap_or("")
    let tree = row.validated_tree.unwrap_or("")
    if target.is_empty() || previous.is_empty() || tree.is_empty() ||
      row.op_id != "land-" + str_prefix(target, 12) {
      continue
    }
    let line = run_cmd(["git", "-C", self.hub_path, "log", "--first-parent",
      "--format=%H", previous + "..refs/heads/main", "--"])
    if line.returncode != 0 || !str_split_lines(line.stdout).contains(target) {
      continue
    }
    let actual = run_cmd(["git", "-C", self.hub_path, "show", "-s",
      "--format=%T %P", target, "--"])
    let fields = str_split_ws(actual.stdout)
    let ids = str_split_char(row.cell, 44)
    if actual.returncode != 0 || fields.length() != ids.length() + 2 ||
      fields[0] != tree || fields[1] != previous ||
      row.members_json != Some(json_str_arr(ids)) {
      return Err(MemberCommitMismatch("invalid landed journal " + row.op_id))
    }
    // The receipt binds each cell to a specific parent, in order.
    let pairs : Array[String] = []
    for i, cid in ids {
      pairs.push(json_str_arr([cid, fields[i + 2]]))
    }
    let receipt = try {
      @json.parse(row.receipt_json.unwrap_or(""))
    } catch {
      _ => return Err(MemberCommitMismatch("invalid landing receipt " + row.op_id))
    }
    match receipt {
      Object(obj) if obj.get("passed") == Some(Json::boolean(true)) &&
        obj.get("sandboxed") == Some(Json::boolean(true)) &&
        obj.get("tree_oid") == Some(Json::string(tree)) &&
        obj.get("member_commits").map(fn(v) { v.stringify() }) == Some(json_raw_arr(pairs)) => ()
      _ => return Err(MemberCommitMismatch("inconsistent landing receipt " + row.op_id))
    }
    let mut complete = true
    for i, cid in ids {
      let oid = fields[i + 2]
      match self.db.get_queue_entry(cid) {
        Ok(Some(q)) if q.commit_oid == oid => {
          if q.status != "landed" {
            match self.db.set_queue_status(cid, "landed", oid) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
        }
        Err(e) => return Err(e)
        _ => complete = false
      }
    }
    if complete {
      match self.db.record_journal(op_id=row.op_id, op_type="land", cell=row.cell, phase="completed") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  Ok(())
}
