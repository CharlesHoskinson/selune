///|
/// Silverfire v1.0.0 T16 Formal QA Tool-Adapter Manifest & Control-Record Bridge
/// (`libs/formal_bridge/q16_qa_bridge.mbt`, wasm-clean across `native`, `wasm`,
/// `wasm-gc`, and `js`).
///
/// Governs all decisions directly via dual-prelude `moon prove` kernels in
/// `hoskinson/formal_bridge/proofs` (`q16_kernel.mbt`):
/// - `@proofs.q16_bridge_control_pair_ok`
/// - `@proofs.q16_bridge_uninstalled_policy_ok`
/// - `@proofs.q16_bridge_manifest_verdict_code`

///|
pub const Q16_QA_MANIFEST_SCHEMA_V1 : String = "silverfire-formal-qa-manifest/1"

///|
/// Authoritative 10 installed formal tools (`GAMEPLAN.md:334`).
pub fn q16_installed_tool_ids() -> Array[String] {
  [
    "moon-prove", "quint", "lean4", "mars", "drwatt", "openspec", "z3", "cvc5",
    "bitwuzla", "cbmc",
  ]
}

///|
/// Authoritative 4 uninstalled owner-gated tools (`T-OWN-02`).
pub fn q16_uninstalled_owner_gated_tool_ids() -> Array[String] {
  ["jasminc", "jasmin-ct", "jasmin2ec", "easycrypt"]
}

///|
#derive(Eq, Debug)
pub(all) struct Q16ControlRecord {
  tool_id : String
  control_kind : String
  target_path : String
  expected_verdict : EvidenceVerdict
  observed_verdict : EvidenceVerdict
  exit_code : Int
  tree_oid : String
  dirty_count : Int
  diagnostic_excerpt : String
  receipt_path : String
}

///|
#derive(Eq, Debug)
pub(all) struct Q16UninstalledToolDisclosure {
  tool_id : String
  owner_gate : String
  status : String
  release_credit : Bool
  claimed_installed : Bool
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct Q16ToolAdapterManifest {
  schema : String
  tree_oid : String
  dirty_count : Int
  installed_tool_controls : Array[Q16ControlRecord]
  uninstalled_disclosures : Array[Q16UninstalledToolDisclosure]
}

///|
#derive(Eq, Debug)
pub(all) struct Q16BridgeValidationReport {
  ok : Bool
  verdict_code : Int
  verdict : EvidenceVerdict
  installed_tools_covered : Int
  missing_tools : Array[String]
  uninstalled_falsely_credited : Int
  needs_run_tools : Array[String]
  reasons : Array[String]
}

///|
fn q16_fb_push_unique(dst : Array[String], item : String) -> Unit {
  if !dst.contains(item) {
    dst.push(item)
  }
}

///|
fn q16_fb_is_nonzero_tree_oid(s : String) -> Bool {
  if !is_valid_git_tree_sha(s) {
    return false
  }
  let mut all_zero = true
  for i in 0..<s.length() {
    if s.code_unit_at(i).to_int() != 48 {
      all_zero = false
    }
  }
  !all_zero
}

///|
fn q16_fb_is_installed_tool(tool_id : String) -> Bool {
  q16_installed_tool_ids().contains(tool_id)
}

///|
fn q16_fb_is_negative_fault_caught(v : EvidenceVerdict) -> Bool {
  match v {
    VerdictFailed | VerdictDisproved | VerdictCounterexample => true
    _ => false
  }
}

///|
/// Serialize a `Q16ToolAdapterManifest` to canonical JSON.
pub fn Q16ToolAdapterManifest::to_canonical_json(
  self : Q16ToolAdapterManifest,
) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("{\"schema\":")
  write_quoted_json_str(sb, self.schema)
  sb.write_string(",\"tree_oid\":")
  write_quoted_json_str(sb, self.tree_oid)
  sb.write_string(",\"dirty_count\":")
  sb.write_string(self.dirty_count.to_string())
  sb.write_string(",\"installed_tool_controls\":[")
  for i in 0..<self.installed_tool_controls.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let c = self.installed_tool_controls[i]
    sb.write_string("{\"tool_id\":")
    write_quoted_json_str(sb, c.tool_id)
    sb.write_string(",\"control_kind\":")
    write_quoted_json_str(sb, c.control_kind)
    sb.write_string(",\"target_path\":")
    write_quoted_json_str(sb, c.target_path)
    sb.write_string(",\"expected_verdict\":")
    write_quoted_json_str(sb, c.expected_verdict.as_str())
    sb.write_string(",\"observed_verdict\":")
    write_quoted_json_str(sb, c.observed_verdict.as_str())
    sb.write_string(",\"exit_code\":")
    sb.write_string(c.exit_code.to_string())
    sb.write_string(",\"tree_oid\":")
    write_quoted_json_str(sb, c.tree_oid)
    sb.write_string(",\"dirty_count\":")
    sb.write_string(c.dirty_count.to_string())
    sb.write_string(",\"diagnostic_excerpt\":")
    write_quoted_json_str(sb, c.diagnostic_excerpt)
    sb.write_string(",\"receipt_path\":")
    write_quoted_json_str(sb, c.receipt_path)
    sb.write_string("}")
  }
  sb.write_string("],\"uninstalled_disclosures\":[")
  for i in 0..<self.uninstalled_disclosures.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let d = self.uninstalled_disclosures[i]
    sb.write_string("{\"tool_id\":")
    write_quoted_json_str(sb, d.tool_id)
    sb.write_string(",\"owner_gate\":")
    write_quoted_json_str(sb, d.owner_gate)
    sb.write_string(",\"status\":")
    write_quoted_json_str(sb, d.status)
    sb.write_string(",\"release_credit\":")
    sb.write_string(if d.release_credit { "true" } else { "false" })
    sb.write_string(",\"claimed_installed\":")
    sb.write_string(if d.claimed_installed { "true" } else { "false" })
    sb.write_string(",\"reason\":")
    write_quoted_json_str(sb, d.reason)
    sb.write_string("}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn q16_fb_req_str(obj : Map[String, JsonVal], key : String) -> Result[String, String] {
  match obj.get(key) {
    Some(JStr(s)) => Ok(s)
    Some(_) => Err("field '" + key + "' must be a string")
    None => Err("missing required field '" + key + "'")
  }
}

///|
fn q16_fb_req_int(obj : Map[String, JsonVal], key : String) -> Result[Int, String] {
  match obj.get(key) {
    Some(JInt(n)) => Ok(n)
    Some(_) => Err("field '" + key + "' must be an integer")
    None => Err("missing required field '" + key + "'")
  }
}

///|
fn q16_fb_req_bool(obj : Map[String, JsonVal], key : String) -> Result[Bool, String] {
  match obj.get(key) {
    Some(JBool(b)) => Ok(b)
    Some(_) => Err("field '" + key + "' must be a boolean")
    None => Err("missing required field '" + key + "'")
  }
}

///|
/// Parse a strict `silverfire-formal-qa-manifest/1` JSON payload.
pub fn parse_q16_qa_manifest_json(
  raw : String,
) -> Result[Q16ToolAdapterManifest, String] {
  let root = match parse_json_strict(raw) {
    Ok(JObj(m)) => m
    Ok(_) => return Err("Q16[invalid-manifest-json]: root must be a JSON object")
    Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
  }
  let schema = match q16_fb_req_str(root, "schema") {
    Ok(s) => s
    Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
  }
  let tree_oid = match q16_fb_req_str(root, "tree_oid") {
    Ok(s) => s
    Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
  }
  let dirty_count = match q16_fb_req_int(root, "dirty_count") {
    Ok(n) => n
    Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
  }
  let controls : Array[Q16ControlRecord] = []
  match root.get("installed_tool_controls") {
    Some(JArr(items)) =>
      for item in items {
        let obj = match item {
          JObj(m) => m
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: installed_tool_controls elements must be objects",
            )
        }
        let tool_id = match q16_fb_req_str(obj, "tool_id") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let control_kind = match q16_fb_req_str(obj, "control_kind") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let target_path = match q16_fb_req_str(obj, "target_path") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let exp_s = match q16_fb_req_str(obj, "expected_verdict") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let expected_verdict = match parse_evidence_verdict_strict(exp_s) {
          Ok(v) => v
          Err(e) =>
            return Err("Q16[invalid-verdict]: " + e.to_string())
        }
        let obs_s = match q16_fb_req_str(obj, "observed_verdict") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let observed_verdict = match parse_evidence_verdict_strict(obs_s) {
          Ok(v) => v
          Err(e) =>
            return Err("Q16[invalid-verdict]: " + e.to_string())
        }
        let exit_code = match q16_fb_req_int(obj, "exit_code") {
          Ok(n) => n
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let r_tree = match q16_fb_req_str(obj, "tree_oid") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let r_dirty = match q16_fb_req_int(obj, "dirty_count") {
          Ok(n) => n
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let diagnostic_excerpt = match q16_fb_req_str(obj, "diagnostic_excerpt") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let receipt_path = match q16_fb_req_str(obj, "receipt_path") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        controls.push({
          tool_id,
          control_kind,
          target_path,
          expected_verdict,
          observed_verdict,
          exit_code,
          tree_oid: r_tree,
          dirty_count: r_dirty,
          diagnostic_excerpt,
          receipt_path,
        })
      }
    _ =>
      return Err(
        "Q16[invalid-manifest-json]: missing array 'installed_tool_controls'",
      )
  }
  let disclosures : Array[Q16UninstalledToolDisclosure] = []
  match root.get("uninstalled_disclosures") {
    None => ()
    Some(JArr(items)) =>
      for item in items {
        let obj = match item {
          JObj(m) => m
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: uninstalled_disclosures elements must be objects",
            )
        }
        let tool_id = match q16_fb_req_str(obj, "tool_id") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let owner_gate = match q16_fb_req_str(obj, "owner_gate") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let status = match q16_fb_req_str(obj, "status") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let release_credit = match q16_fb_req_bool(obj, "release_credit") {
          Ok(b) => b
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let claimed_installed = match obj.get("claimed_installed") {
          Some(JBool(b)) => b
          None => false
          Some(_) =>
            return Err(
              "Q16[invalid-manifest-json]: 'claimed_installed' must be bool",
            )
        }
        let reason = match q16_fb_req_str(obj, "reason") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        disclosures.push({
          tool_id,
          owner_gate,
          status,
          release_credit,
          claimed_installed,
          reason,
        })
      }
    Some(_) =>
      return Err(
        "Q16[invalid-manifest-json]: 'uninstalled_disclosures' must be an array",
      )
  }
  Ok({
    schema,
    tree_oid,
    dirty_count,
    installed_tool_controls: controls,
    uninstalled_disclosures: disclosures,
  })
}

///|
/// Validate one individual `Q16ControlRecord` against out-of-band tree OID and
/// clean-tree expectations.
pub fn validate_q16_control_record(
  record : Q16ControlRecord,
  expected_tree_oid : String,
  expected_dirty_count : Int,
) -> Result[Unit, String] {
  if !q16_fb_is_installed_tool(record.tool_id) {
    return Err(
      "Q16[uninstalled-tool-credit-rejected]: tool '" +
      record.tool_id +
      "' is not in the authoritative 10 installed tools",
    )
  }
  if record.target_path.trim().to_owned() == "" ||
    record.receipt_path.trim().to_owned() == "" {
    return Err(
      "Q16[empty-control-path]: tool '" +
      record.tool_id +
      "' control missing target_path or receipt_path",
    )
  }
  if !q16_fb_is_nonzero_tree_oid(expected_tree_oid) ||
    !q16_fb_is_nonzero_tree_oid(record.tree_oid) ||
    record.tree_oid != expected_tree_oid {
    return Err(
      "Q16[tree-mismatch]: tool '" +
      record.tool_id +
      "' tree '" +
      record.tree_oid +
      "' != expected '" +
      expected_tree_oid +
      "'",
    )
  }
  if expected_dirty_count != 0 || record.dirty_count != 0 {
    return Err(
      "Q16[dirty-tree-rejected]: tool '" +
      record.tool_id +
      "' dirty_count=" +
      record.dirty_count.to_string(),
    )
  }
  if record.control_kind == "positive" {
    if !record.observed_verdict.is_passing() ||
      !record.expected_verdict.is_passing() ||
      record.exit_code != 0 {
      return Err(
        "Q16[positive-control-not-passing]: tool '" +
        record.tool_id +
        "' observed='" +
        record.observed_verdict.as_str() +
        "' exit_code=" +
        record.exit_code.to_string(),
      )
    }
    Ok(())
  } else if record.control_kind == "negative" {
    if !q16_fb_is_negative_fault_caught(record.observed_verdict) ||
      !q16_fb_is_negative_fault_caught(record.expected_verdict) {
      return Err(
        "Q16[negative-control-not-caught]: tool '" +
        record.tool_id +
        "' observed='" +
        record.observed_verdict.as_str() +
        "' (must be failed, disproved, or counterexample)",
      )
    }
    Ok(())
  } else {
    Err(
      "Q16[invalid-control-kind]: tool '" +
      record.tool_id +
      "' unknown control_kind '" +
      record.control_kind +
      "'",
    )
  }
}

///|
/// Validate a complete `Q16ToolAdapterManifest` against out-of-band expected
/// `tree_oid` and `dirty_count`, governed directly by `@proofs.q16_bridge_*`.
pub fn validate_q16_qa_manifest(
  manifest : Q16ToolAdapterManifest,
  expected_tree_oid : String,
  expected_dirty_count : Int,
) -> Q16BridgeValidationReport {
  let reasons : Array[String] = []
  let schema_ok = manifest.schema == Q16_QA_MANIFEST_SCHEMA_V1
  if !schema_ok {
    q16_fb_push_unique(
      reasons,
      "Q16[invalid-manifest-schema]: got '" + manifest.schema + "'",
    )
  }
  let tree_valid = q16_fb_is_nonzero_tree_oid(expected_tree_oid) &&
    manifest.tree_oid == expected_tree_oid
  if !tree_valid {
    q16_fb_push_unique(
      reasons,
      "Q16[tree-mismatch]: manifest tree '" +
      manifest.tree_oid +
      "' != expected '" +
      expected_tree_oid +
      "'",
    )
  }
  let clean_tree = expected_dirty_count == 0 && manifest.dirty_count == 0
  if !clean_tree {
    q16_fb_push_unique(
      reasons,
      "Q16[dirty-tree-rejected]: manifest dirty_count=" +
      manifest.dirty_count.to_string() +
      " expected_dirty_count=" +
      expected_dirty_count.to_string(),
    )
  }

  let pos_map : Map[String, Q16ControlRecord] = Map([])
  let neg_map : Map[String, Q16ControlRecord] = Map([])
  let mut duplicate_count = 0
  let mut uninstalled_falsely_credited = 0

  for rec in manifest.installed_tool_controls {
    if !q16_fb_is_installed_tool(rec.tool_id) {
      let pol = @proofs.q16_bridge_uninstalled_policy_ok(false, true, true)
      if !pol {
        uninstalled_falsely_credited = uninstalled_falsely_credited + 1
        q16_fb_push_unique(
          reasons,
          "Q16[uninstalled-tool-credit-rejected]: non-installed tool '" +
          rec.tool_id +
          "' in installed_tool_controls",
        )
      }
      continue
    }
    if rec.control_kind == "positive" {
      if pos_map.contains(rec.tool_id) {
        duplicate_count = duplicate_count + 1
        q16_fb_push_unique(
          reasons,
          "Q16[duplicate-control-record]: duplicate positive control for '" +
          rec.tool_id +
          "'",
        )
      } else {
        pos_map[rec.tool_id] = rec
      }
    } else if rec.control_kind == "negative" {
      if neg_map.contains(rec.tool_id) {
        duplicate_count = duplicate_count + 1
        q16_fb_push_unique(
          reasons,
          "Q16[duplicate-control-record]: duplicate negative control for '" +
          rec.tool_id +
          "'",
        )
      } else {
        neg_map[rec.tool_id] = rec
      }
    } else {
      duplicate_count = duplicate_count + 1
      q16_fb_push_unique(
        reasons,
        "Q16[invalid-control-kind]: tool '" +
        rec.tool_id +
        "' kind '" +
        rec.control_kind +
        "'",
      )
    }
  }

  let missing_tools : Array[String] = []
  let mut installed_tools_covered = 0
  let mut failed_count = 0

  for tool in q16_installed_tool_ids() {
    let mut pos_ok = false
    let mut neg_ok = false
    let mut t_tree_ok = false
    let mut t_clean_ok = false
    match pos_map.get(tool) {
      None => {
        q16_fb_push_unique(missing_tools, tool)
        q16_fb_push_unique(
          reasons,
          "Q16[missing-positive-control]: missing positive control for '" +
          tool +
          "'",
        )
      }
      Some(rec) =>
        match
          validate_q16_control_record(
            rec, expected_tree_oid, expected_dirty_count,
          ) {
          Ok(_) => {
            pos_ok = true
            t_tree_ok = rec.tree_oid == expected_tree_oid
            t_clean_ok = rec.dirty_count == 0 && expected_dirty_count == 0
          }
          Err(e) => q16_fb_push_unique(reasons, e)
        }
    }
    match neg_map.get(tool) {
      None => {
        q16_fb_push_unique(missing_tools, tool)
        q16_fb_push_unique(
          reasons,
          "Q16[missing-negative-control]: missing negative control for '" +
          tool +
          "'",
        )
      }
      Some(rec) =>
        match
          validate_q16_control_record(
            rec, expected_tree_oid, expected_dirty_count,
          ) {
          Ok(_) => {
            neg_ok = true
            t_tree_ok = t_tree_ok && rec.tree_oid == expected_tree_oid
            t_clean_ok = t_clean_ok &&
              rec.dirty_count == 0 &&
              expected_dirty_count == 0
          }
          Err(e) => q16_fb_push_unique(reasons, e)
        }
    }
    let pair_code = @proofs.q16_bridge_control_pair_ok(
      pos_ok, neg_ok, t_tree_ok, t_clean_ok,
    )
    if pair_code == 1 {
      installed_tools_covered = installed_tools_covered + 1
    } else if !missing_tools.contains(tool) {
      failed_count = failed_count + 1
    }
  }

  let needs_run_tools : Array[String] = []
  let seen_uninst : Map[String, Bool] = Map([])
  for d in manifest.uninstalled_disclosures {
    if q16_fb_is_installed_tool(d.tool_id) {
      failed_count = failed_count + 1
      q16_fb_push_unique(
        reasons,
        "Q16[installed-tool-marked-uninstalled]: '" +
        d.tool_id +
        "' is an installed tool",
      )
      continue
    }
    let low = d.status.trim().to_lower().to_owned()
    let claimed_pos = low == "passed" ||
      low == "proved" ||
      d.claimed_installed
    let pol = @proofs.q16_bridge_uninstalled_policy_ok(
      false,
      claimed_pos,
      d.release_credit,
    )
    if !pol {
      uninstalled_falsely_credited = uninstalled_falsely_credited + 1
      q16_fb_push_unique(
        reasons,
        "Q16[uninstalled-tool-credit-rejected]: uninstalled tool '" +
        d.tool_id +
        "' claimed status='" +
        d.status +
        "' release_credit=" +
        d.release_credit.to_string(),
      )
      continue
    }
    if seen_uninst.contains(d.tool_id) {
      duplicate_count = duplicate_count + 1
      q16_fb_push_unique(
        reasons,
        "Q16[duplicate-uninstalled-claim]: duplicate '" + d.tool_id + "'",
      )
      continue
    }
    seen_uninst[d.tool_id] = true
    if low == "needs-run" || low == "unknown" || low == "unsupported" {
      q16_fb_push_unique(needs_run_tools, d.tool_id)
    } else {
      failed_count = failed_count + 1
      q16_fb_push_unique(
        reasons,
        "Q16[invalid-uninstalled-status]: '" +
        d.tool_id +
        "' has invalid status '" +
        d.status +
        "'",
      )
    }
  }
  for gated in q16_uninstalled_owner_gated_tool_ids() {
    if !seen_uninst.contains(gated) {
      q16_fb_push_unique(needs_run_tools, gated)
    }
  }

  let verdict_code = @proofs.q16_bridge_manifest_verdict_code(
    schema_ok && tree_valid,
    installed_tools_covered,
    missing_tools.length(),
    failed_count,
    clean_tree,
    uninstalled_falsely_credited,
    duplicate_count,
  )
  let ok = verdict_code == 0
  {
    ok,
    verdict_code,
    verdict: if ok {
      VerdictPassed
    } else {
      VerdictFailed
    },
    installed_tools_covered,
    missing_tools,
    uninstalled_falsely_credited,
    needs_run_tools,
    reasons,
  }
}

///|
/// Parse and validate a `silverfire-formal-qa-manifest/1` JSON string.
pub fn validate_q16_qa_manifest_json(
  raw : String,
  expected_tree_oid : String,
  expected_dirty_count : Int,
) -> Q16BridgeValidationReport {
  match parse_q16_qa_manifest_json(raw) {
    Ok(m) => validate_q16_qa_manifest(m, expected_tree_oid, expected_dirty_count)
    Err(e) =>
      {
        ok: false,
        verdict_code: 1,
        verdict: VerdictFailed,
        installed_tools_covered: 0,
        missing_tools: q16_installed_tool_ids(),
        uninstalled_falsely_credited: 0,
        needs_run_tools: q16_uninstalled_owner_gated_tool_ids(),
        reasons: [e],
      }
  }
}
