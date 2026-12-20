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
/// Canonical registered negative-control fault ID for each installed tool (`W4-08`).
pub fn q16_fb_expected_negative_fault_id(tool_id : String) -> String {
  match tool_id {
    "moon-prove" => "Q16-NEG-MOON-PROVE"
    "quint" => "Q16-NEG-QUINT"
    "lean4" => "Q16-NEG-LEAN4"
    "mars" => "Q16-NEG-MARS"
    "drwatt" => "Q16-NEG-DRWATT"
    "openspec" => "Q16-NEG-OPENSPEC"
    "z3" => "Q16-NEG-Z3"
    "cvc5" => "Q16-NEG-CVC5"
    "bitwuzla" => "Q16-NEG-BITWUZLA"
    "cbmc" => "Q16-NEG-CBMC"
    _ => ""
  }
}

///|
fn q16_fb_allowed_executables(tool_id : String) -> Array[String] {
  match tool_id {
    "moon-prove" => ["moon", "moon-prove"]
    "quint" => ["quint"]
    "lean4" => ["lean", "lake", "elan"]
    "mars" => ["mars1", "mars", "selune"]
    "drwatt" => ["drwatt", "selune"]
    "openspec" => ["openspec", "selune"]
    "z3" => ["z3"]
    "cvc5" => ["cvc5"]
    "bitwuzla" => ["bitwuzla"]
    "cbmc" => ["cbmc"]
    _ => []
  }
}

///|
fn q16_fb_path_basename(raw : String) -> String {
  let s = raw.trim().to_owned()
  let mut start = 0
  for i in 0..<s.length() {
    let cu = s.code_unit_at(i).to_int()
    if cu == 47 || cu == 92 {
      start = i + 1
    }
  }
  s[start:].to_owned()
}

///|
fn q16_fb_is_nonzero_sha256_hex(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  if !is_valid_sha256_hex(s) {
    return false
  }
  for i in 0..<s.length() {
    if s.code_unit_at(i).to_int() != 48 {
      return true
    }
  }
  false
}

///|
fn q16_fb_is_valid_toolchain_digest(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  if s.has_prefix("tc:sha256:") {
    q16_fb_is_nonzero_sha256_hex(s[10:].to_owned())
  } else {
    q16_fb_is_nonzero_sha256_hex(s)
  }
}

///|
fn q16_fb_is_generic_or_incidental_diagnostic(raw : String) -> Bool {
  let low = raw.trim().to_lower().to_owned()
  low == "" ||
  low.length() < 4 ||
  low == "ok" ||
  low == "pass" ||
  low == "passed" ||
  low == "fail" ||
  low == "failed" ||
  low == "error" ||
  low == "err" ||
  low == "negative" ||
  low == "positive" ||
  low == "unknown" ||
  low == "planted-fault-caught" ||
  low.contains("command not found") ||
  low.contains("no such file or directory") ||
  low.contains("segmentation fault") ||
  low.contains("usage:") ||
  low.contains("unknown argument")
}

///|
#derive(Eq, Debug)
pub(all) struct Q16ControlRecord {
  tool_id : String
  control_kind : String
  row : String
  method_name : String
  target_path : String
  input_sha256 : String
  executable : String
  command : Array[String]
  checker_digest : String
  toolchain_digest : String
  fault_id : String
  expected_verdict : EvidenceVerdict
  observed_verdict : EvidenceVerdict
  expected_exit_code : Int
  exit_code : Int
  tree_oid : String
  dirty_count : Int
  expected_diagnostic : String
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
fn q16_fb_allowed_negative_exit_codes(tool_id : String) -> Array[Int] {
  match tool_id {
    "cbmc" => [10]
    "drwatt" => [1, 2]
    "moon-prove"
    | "quint"
    | "lean4"
    | "mars"
    | "openspec"
    | "z3"
    | "cvc5"
    | "bitwuzla" => [1]
    _ => []
  }
}

///|
fn q16_fb_allowed_negative_verdicts(tool_id : String) -> Array[String] {
  match tool_id {
    "moon-prove" => ["disproved", "failed"]
    "quint" => ["counterexample", "disproved"]
    "lean4" => ["failed", "disproved"]
    "mars" | "drwatt" | "openspec" => ["failed"]
    "z3" | "cvc5" | "bitwuzla" => ["counterexample", "disproved", "failed"]
    "cbmc" => ["counterexample", "failed"]
    _ => []
  }
}

///|
fn q16_fb_is_ascii_alnum_or_underscore(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn q16_fb_contains_bounded_code(text : String, code : String) -> Bool {
  let t = text.to_array()
  let c = code.to_array()
  let tn = t.length()
  let cn = c.length()
  if cn == 0 || cn > tn {
    return false
  }
  for i in 0..=(tn - cn) {
    let mut matched = true
    for j in 0..<cn {
      if t[i + j] != c[j] {
        matched = false
        break
      }
    }
    if matched {
      let left_ok = i == 0 || !q16_fb_is_ascii_alnum_or_underscore(t[i - 1])
      let right_ok = i + cn == tn ||
        !q16_fb_is_ascii_alnum_or_underscore(t[i + cn])
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn q16_fb_authorized_negative_diagnostic_markers(
  tool_id : String,
  fault_id : String,
) -> Array[String] {
  match (tool_id, fault_id) {
    ("moon-prove", "Q16-NEG-MOON-PROVE") =>
      ["Failed goals:", "goal failed", "proof_ensure"]
    ("quint", "Q16-NEG-QUINT") => ["[violation]"]
    ("lean4", "Q16-NEG-LEAN4") => ["sorryAx"]
    ("mars", "Q16-NEG-MARS") => ["MARS-E091"]
    ("drwatt", "Q16-NEG-DRWATT") =>
      ["statement must match a supported EARS sentence"]
    ("openspec", "Q16-NEG-OPENSPEC") => ["Scenario"]
    ("z3", "Q16-NEG-Z3") =>
      ["check annotation that says unsat", "sat: counterexample model"]
    ("cvc5", "Q16-NEG-CVC5") =>
      ["Expected result unsat but got sat", "sat: counterexample model"]
    ("bitwuzla", "Q16-NEG-BITWUZLA") =>
      ["'sat' but status is 'unsat'", "sat: counterexample model"]
    ("cbmc", "Q16-NEG-CBMC") => ["VERIFICATION FAILED"]
    _ => []
  }
}

///|
fn q16_fb_has_authorized_negative_marker(
  tool_id : String,
  fault_id : String,
  text : String,
) -> Bool {
  if tool_id == "mars" && fault_id == "Q16-NEG-MARS" {
    return q16_fb_contains_bounded_code(text, "MARS-E091")
  }
  q16_fb_authorized_negative_diagnostic_markers(tool_id, fault_id)
  .iter()
  .any(fn(m) { text.contains(m) })
}

///|
fn q16_fb_is_version_or_help_arg(raw : String) -> Bool {
  let low = raw.trim().to_lower().to_owned()
  low == "version" ||
  low == "--version" ||
  low == "-version" ||
  low == "-v" ||
  low == "help" ||
  low == "--help" ||
  low == "-h"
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
    sb.write_string(",\"row\":")
    write_quoted_json_str(sb, c.row)
    sb.write_string(",\"method_name\":")
    write_quoted_json_str(sb, c.method_name)
    sb.write_string(",\"target_path\":")
    write_quoted_json_str(sb, c.target_path)
    sb.write_string(",\"input_sha256\":")
    write_quoted_json_str(sb, c.input_sha256)
    sb.write_string(",\"executable\":")
    write_quoted_json_str(sb, c.executable)
    sb.write_string(",\"command\":[")
    for ci in 0..<c.command.length() {
      if ci > 0 {
        sb.write_string(",")
      }
      write_quoted_json_str(sb, c.command[ci])
    }
    sb.write_string("],\"checker_digest\":")
    write_quoted_json_str(sb, c.checker_digest)
    sb.write_string(",\"toolchain_digest\":")
    write_quoted_json_str(sb, c.toolchain_digest)
    sb.write_string(",\"fault_id\":")
    write_quoted_json_str(sb, c.fault_id)
    sb.write_string(",\"expected_verdict\":")
    write_quoted_json_str(sb, c.expected_verdict.as_str())
    sb.write_string(",\"observed_verdict\":")
    write_quoted_json_str(sb, c.observed_verdict.as_str())
    sb.write_string(",\"expected_exit_code\":")
    sb.write_string(c.expected_exit_code.to_string())
    sb.write_string(",\"exit_code\":")
    sb.write_string(c.exit_code.to_string())
    sb.write_string(",\"tree_oid\":")
    write_quoted_json_str(sb, c.tree_oid)
    sb.write_string(",\"dirty_count\":")
    sb.write_string(c.dirty_count.to_string())
    sb.write_string(",\"expected_diagnostic\":")
    write_quoted_json_str(sb, c.expected_diagnostic)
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
        let row = match q16_fb_req_str(obj, "row") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let method_name = match q16_fb_req_str(obj, "method_name") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let target_path = match q16_fb_req_str(obj, "target_path") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let input_sha256 = match q16_fb_req_str(obj, "input_sha256") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let executable = match q16_fb_req_str(obj, "executable") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let command : Array[String] = match obj.get("command") {
          Some(JArr(xs)) => {
            let out_cmd : Array[String] = []
            for x in xs {
              match x {
                JStr(s) => out_cmd.push(s)
                _ =>
                  return Err(
                    "Q16[invalid-manifest-json]: 'command' elements must be strings",
                  )
              }
            }
            out_cmd
          }
          Some(_) =>
            return Err("Q16[invalid-manifest-json]: 'command' must be an array")
          None =>
            return Err(
              "Q16[invalid-manifest-json]: missing required field 'command'",
            )
        }
        let checker_digest = match q16_fb_req_str(obj, "checker_digest") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let toolchain_digest = match q16_fb_req_str(obj, "toolchain_digest") {
          Ok(s) => s
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
        }
        let fault_id = match q16_fb_req_str(obj, "fault_id") {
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
        let expected_exit_code = match
          q16_fb_req_int(obj, "expected_exit_code") {
          Ok(n) => n
          Err(e) => return Err("Q16[invalid-manifest-json]: " + e)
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
        let expected_diagnostic = match
          q16_fb_req_str(obj, "expected_diagnostic") {
          Ok(s) => s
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
          row,
          method_name,
          target_path,
          input_sha256,
          executable,
          command,
          checker_digest,
          toolchain_digest,
          fault_id,
          expected_verdict,
          observed_verdict,
          expected_exit_code,
          exit_code,
          tree_oid: r_tree,
          dirty_count: r_dirty,
          expected_diagnostic,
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
  if !q16_fb_is_nonzero_sha256_hex(record.input_sha256) {
    return Err(
      "Q16[empty-control-reads]: tool '" +
      record.tool_id +
      "' control missing valid non-zero 64-hex input_sha256",
    )
  }
  if !q16_fb_is_nonzero_sha256_hex(record.checker_digest) {
    return Err(
      "Q16[missing-checker-digest]: tool '" +
      record.tool_id +
      "' control missing valid non-zero 64-hex checker_digest",
    )
  }
  if !q16_fb_is_valid_toolchain_digest(record.toolchain_digest) {
    return Err(
      "Q16[toolchain-digest-mismatch]: tool '" +
      record.tool_id +
      "' control missing valid toolchain_digest",
    )
  }
  let expected_row = "QA-" + record.tool_id + "-" + record.control_kind
  let expected_method = "formal-qa-" +
    record.tool_id +
    "-" +
    record.control_kind
  if record.row != expected_row || record.method_name != expected_method {
    return Err(
      "Q16[swapped-control-case]: tool '" +
      record.tool_id +
      "' row='" +
      record.row +
      "' method='" +
      record.method_name +
      "' != expected '" +
      expected_row +
      "'/'" +
      expected_method +
      "'",
    )
  }
  if record.command.length() < 2 {
    return Err(
      "Q16[nominal-or-missing-command]: tool '" +
      record.tool_id +
      "' control missing executable/arguments in command",
    )
  }
  for arg in record.command {
    let t = arg.trim().to_owned()
    if t == "" || t == "--qa" || q16_fb_is_version_or_help_arg(t) {
      return Err(
        "Q16[nominal-or-missing-command]: tool '" +
        record.tool_id +
        "' command contains empty, nominal '--qa', or version/help-only argument '" +
        t +
        "'",
      )
    }
  }
  let allowed_exes = q16_fb_allowed_executables(record.tool_id)
  let exe_cmd = q16_fb_path_basename(record.command[0])
  let exe_field = q16_fb_path_basename(record.executable)
  if !allowed_exes.contains(exe_cmd) || !allowed_exes.contains(exe_field) {
    return Err(
      "Q16[swapped-control-case]: tool '" +
      record.tool_id +
      "' executable '" +
      record.executable +
      "'/'" +
      record.command[0] +
      "' is not valid for '" +
      record.tool_id +
      "'",
    )
  }
  if record.tool_id == "moon-prove" &&
    exe_cmd == "moon" &&
    record.command[1].trim().to_owned() != "prove" {
    return Err(
      "Q16[nominal-or-missing-command]: tool 'moon-prove' command using 'moon' must invoke 'prove'",
    )
  }
  let tp = record.target_path.trim().to_owned()
  let mut mentions_target = false
  for ci in 1..<record.command.length() {
    let a = record.command[ci].trim().to_owned()
    if a == tp || tp.has_prefix(a + "/") || a.has_suffix("/" + tp) {
      mentions_target = true
    }
  }
  if !mentions_target {
    return Err(
      "Q16[nominal-or-missing-command]: tool '" +
      record.tool_id +
      "' command does not reference measured target_path '" +
      tp +
      "'",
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
      record.observed_verdict != record.expected_verdict ||
      record.expected_exit_code != 0 ||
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
    if record.fault_id.trim().to_owned() != "" {
      return Err(
        "Q16[swapped-control-case]: tool '" +
        record.tool_id +
        "' positive control must not carry negative fault_id '" +
        record.fault_id +
        "'",
      )
    }
    Ok(())
  } else if record.control_kind == "negative" {
    let allowed_verdicts = q16_fb_allowed_negative_verdicts(record.tool_id)
    let obs_v_str = record.observed_verdict.as_str()
    let exp_v_str = record.expected_verdict.as_str()
    if !q16_fb_is_negative_fault_caught(record.observed_verdict) ||
      !q16_fb_is_negative_fault_caught(record.expected_verdict) ||
      !allowed_verdicts.contains(obs_v_str) ||
      !allowed_verdicts.contains(exp_v_str) {
      return Err(
        "Q16[negative-control-not-caught]: tool '" +
        record.tool_id +
        "' observed='" +
        obs_v_str +
        "' expected='" +
        exp_v_str +
        "' is not in checker-authorized verdicts [" +
        allowed_verdicts.join(", ") +
        "]",
      )
    }
    let reg_fault = q16_fb_expected_negative_fault_id(record.tool_id)
    if reg_fault == "" || record.fault_id.trim().to_owned() != reg_fault {
      return Err(
        "Q16[swapped-control-case]: tool '" +
        record.tool_id +
        "' negative control fault_id '" +
        record.fault_id +
        "' != registered '" +
        reg_fault +
        "'",
      )
    }
    if record.observed_verdict != record.expected_verdict {
      return Err(
        "Q16[negative-control-diagnostic-mismatch]: tool '" +
        record.tool_id +
        "' observed_verdict='" +
        obs_v_str +
        "' != expected_verdict='" +
        exp_v_str +
        "'",
      )
    }
    let exp_diag = record.expected_diagnostic.trim().to_owned()
    let obs_diag = record.diagnostic_excerpt.trim().to_owned()
    let obs_has_marker = q16_fb_has_authorized_negative_marker(
      record.tool_id,
      record.fault_id,
      obs_diag,
    )
    let exp_has_marker = if exp_diag != "" {
      q16_fb_has_authorized_negative_marker(
        record.tool_id,
        record.fault_id,
        exp_diag,
      )
    } else {
      false
    }
    if q16_fb_is_generic_or_incidental_diagnostic(exp_diag) ||
      q16_fb_is_generic_or_incidental_diagnostic(obs_diag) ||
      !obs_has_marker ||
      !exp_has_marker ||
      !obs_diag.contains(exp_diag) {
      return Err(
        "Q16[negative-control-diagnostic-mismatch]: tool '" +
        record.tool_id +
        "' diagnostic_excerpt '" +
        obs_diag +
        "' / expected_diagnostic '" +
        exp_diag +
        "' does not satisfy checker-authorized markers for '" +
        record.tool_id +
        "'",
      )
    }
    let allowed_exits = q16_fb_allowed_negative_exit_codes(record.tool_id)
    if record.expected_exit_code == 0 ||
      record.exit_code == 0 ||
      !allowed_exits.contains(record.exit_code) ||
      !allowed_exits.contains(record.expected_exit_code) ||
      record.exit_code != record.expected_exit_code {
      return Err(
        "Q16[negative-control-exit-mismatch]: tool '" +
        record.tool_id +
        "' exit_code=" +
        record.exit_code.to_string() +
        " expected_exit_code=" +
        record.expected_exit_code.to_string() +
        " violates checker-authorized exit codes",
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
