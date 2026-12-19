///|
/// Silverfire v1.0.0 Change-Root Ledger Generator, Spec Gate Layout Enforcer,
/// Executable Spec-Gate Fixtures, and Interoperability Spec Conformance Check
/// (`Q14-23`, `Q14-24`, `Q14-25`, `Q14-26`, `Q14-27`).
///
/// Directly invokes dual-prelude proved kernels `@vproofs.q14_ledger_layout_admissible`
/// and `@vproofs.q14_interop_doc_conforms`.

///|
pub const CANONICAL_CHANGE_LEDGER_TEMPLATE : String = "openspec/changes/<change>/obligations.mars"

///|
#derive(Eq, Debug)
pub(all) struct DraftObligationRow {
  name : String
  title : String
  uid : String
  digest : String
  statement : String
}

///|
#derive(Eq, Debug)
pub(all) struct SpecGateReport {
  passed : Bool
  accepted_ledgers : Array[String]
  violations : Array[String]
}

///|
fn sg_trim(s : String) -> String {
  let b = @utf8.encode(s)
  let mut lo = 0
  let mut hi = b.length()
  while lo < hi &&
        (b[lo] == b' ' || b[lo] == b'\t' || b[lo] == b'\n' || b[lo] == b'\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (
          b[hi - 1] == b' ' ||
          b[hi - 1] == b'\t' ||
          b[hi - 1] == b'\n' ||
          b[hi - 1] == b'\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(b[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn sg_lowercase_ascii(s : String) -> String {
  let b = @utf8.encode(s)
  let sb = StringBuilder()
  for i = 0; i < b.length(); i = i + 1 {
    let ch = b[i]
    if ch >= b'A' && ch <= b'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch.to_int().unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn sg_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let b = @utf8.encode(s)
  for i = 0; i < b.length(); i = i + 1 {
    let ch = b[i]
    if ch == b'\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != b'\r' {
      sb.write_char(ch.to_int().unsafe_to_char())
    }
  }
  if sb.to_string().length() > 0 || out.length() == 0 {
    out.push(sb.to_string())
  }
  out
}

///|
fn sg_is_valid_segment(seg : String) -> Bool {
  let b = @utf8.encode(seg)
  if b.length() == 0 {
    return false
  }
  for i = 0; i < b.length(); i = i + 1 {
    let c = b[i]
    let ok = (c >= b'a' && c <= b'z') ||
      (c >= b'A' && c <= b'Z') ||
      (c >= b'0' && c <= b'9') ||
      c == b'-' ||
      c == b'_' ||
      c == b'.'
    if !ok {
      return false
    }
  }
  seg != "." && seg != ".."
}

///|
fn sg_normalize_path(raw : String) -> String {
  let t = sg_trim(raw)
  if t.has_prefix("./") {
    t[2:].to_owned()
  } else {
    t
  }
}

///|
fn sg_classify_openspec_ledger_path(
  raw_path : String,
) -> (Bool, Bool, Bool, Bool) {
  let p = sg_normalize_path(raw_path)
  let has_traversal = p == "" || p.has_prefix("/") || p.contains("..")
  let is_under_openspec_specs = p == "openspec/specs" ||
    p.has_prefix("openspec/specs/")
  let is_delta_file = p == "obligations.delta.mars" ||
    p.has_suffix("/obligations.delta.mars") ||
    p.has_suffix(".delta.mars")
  let is_canonical_change_root = if !p.has_prefix("openspec/changes/") ||
    !p.has_suffix("/obligations.mars") {
    false
  } else {
    let prefix_len = "openspec/changes/".length()
    let suffix_len = "/obligations.mars".length()
    if p.length() <= prefix_len + suffix_len {
      false
    } else {
      let mid = p[prefix_len:p.length() - suffix_len].to_owned()
      !mid.contains("/") && sg_is_valid_segment(mid)
    }
  }
  (
    is_under_openspec_specs,
    is_delta_file,
    is_canonical_change_root,
    has_traversal,
  )
}

///|
/// Q14-23: Compute the canonical change-root ledger path `openspec/changes/<change>/obligations.mars`.
pub fn canonical_change_ledger_path(
  change_name : String,
) -> Result[String, String] {
  let clean = sg_trim(change_name)
  if !sg_is_valid_segment(clean) || clean.contains("/") {
    return Err("invalid OpenSpec change name: '" + change_name + "'")
  }
  let path = "openspec/changes/" + clean + "/obligations.mars"
  match validate_change_ledger_output_path(path) {
    Ok(_) => Ok(path)
    Err(e) => Err(e)
  }
}

///|
/// Q14-23 & Q14-24: Validate a candidate OpenSpec ledger output path through
/// proved kernel `@vproofs.q14_ledger_layout_admissible`.
pub fn validate_change_ledger_output_path(
  output_path : String,
) -> Result[Unit, String] {
  let (is_specs, is_delta, is_canonical, has_traversal) = sg_classify_openspec_ledger_path(
    output_path,
  )
  if !@vproofs.q14_ledger_layout_admissible(
      is_specs, is_delta, is_canonical, has_traversal,
    ) {
    if is_specs {
      return Err(
        "Q14-23/Q14-24 violation: forbidden ledger path under openspec/specs: " +
        output_path,
      )
    }
    if is_delta {
      return Err(
        "Q14-23/Q14-24 violation: forbidden obligations.delta.mars ledger path: " +
        output_path,
      )
    }
    return Err(
      "Q14-23/Q14-24 violation: non-canonical OpenSpec ledger path (expected openspec/changes/<change>/obligations.mars): " +
      output_path,
    )
  }
  Ok(())
}

///|
/// Q14-23: Generate a MARS 1.0 change-root obligation ledger strictly targeting
/// `openspec/changes/<change>/obligations.mars`. Rejects any non-canonical
/// override path (such as `openspec/specs/...` or `obligations.delta.mars`).
pub fn generate_change_root_ledger(
  change_name : String,
  module_name : String,
  rows : Array[DraftObligationRow],
  output_path_override? : String = "",
) -> Result[(String, String), String] {
  let canonical = match canonical_change_ledger_path(change_name) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let target = if sg_trim(output_path_override) != "" {
    sg_normalize_path(output_path_override)
  } else {
    canonical
  }
  match validate_change_ledger_output_path(target) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if target != canonical {
    return Err(
      "Q14-23 violation: output path '" +
      target +
      "' differs from canonical change-root ledger '" +
      canonical +
      "'",
    )
  }
  let mod_name = if sg_trim(module_name) == "" {
    "ChangeObligations"
  } else {
    sg_trim(module_name)
  }
  let sb = StringBuilder()
  sb.write_string("mars 1.0\n")
  sb.write_string("module ")
  sb.write_string(mod_name)
  sb.write_string(" version 1.0.0\n")
  sb.write_string("source drwatt \"requirements.json\"\n")
  for row in rows {
    sb.write_string("\nrequirement ")
    sb.write_string(row.name)
    sb.write_string(" \"")
    sb.write_string(row.title)
    sb.write_string("\":\n")
    sb.write_string("  status open\n")
    sb.write_string("  scope implementation\n")
    sb.write_string("  priority MUST\n")
    sb.write_string("  THE `")
    sb.write_string(row.name)
    sb.write_string("` SHALL PROVE \"")
    sb.write_string(row.statement)
    sb.write_string("\"\n")
    if sg_trim(row.uid) != "" && sg_trim(row.digest) != "" {
      sb.write_string("  covers \"")
      sb.write_string(row.uid)
      sb.write_string("\" digest \"")
      sb.write_string(row.digest)
      sb.write_string("\"\n")
    }
    sb.write_string("end\n")
  }
  Ok((target, sb.to_string()))
}

///|
/// Q14-24: Spec gate ledger layout checker over workspace relative paths.
/// Rejects ANY `.mars` ledger under `openspec/specs/`, ANY `obligations.delta.mars`
/// (or `*.delta.mars`) file anywhere in the workspace, and ANY capability-directory
/// ledger under `openspec/changes/<change>/specs/`.
pub fn check_spec_gate_ledger_layout(
  workspace_rel_paths : Array[String],
) -> SpecGateReport {
  let accepted : Array[String] = []
  let violations : Array[String] = []
  for raw in workspace_rel_paths {
    let p = sg_normalize_path(raw)
    if !p.has_suffix(".mars") {
      continue
    }
    let is_delta_anywhere = p == "obligations.delta.mars" ||
      p.has_suffix("/obligations.delta.mars") ||
      p.has_suffix(".delta.mars")
    let is_under_openspec = p.has_prefix("openspec/")
    if !is_under_openspec && !is_delta_anywhere {
      continue
    }
    let (is_specs_root, is_delta, is_canonical, has_traversal) = sg_classify_openspec_ledger_path(
      p,
    )
    let is_nested_cap_specs = p.has_prefix("openspec/changes/") &&
      p.contains("/specs/")
    let is_specs = is_specs_root || is_nested_cap_specs
    let is_change_ledger = is_canonical ||
      (p.has_prefix("openspec/changes/") && !is_specs && !is_delta && !has_traversal)
    if !@vproofs.q14_ledger_layout_admissible(
        is_specs, is_delta, is_change_ledger, has_traversal,
      ) {
      if is_specs {
        violations.push(
          "Q14-24 violation: forbidden ledger under openspec/specs: " + p,
        )
      } else if is_delta {
        violations.push(
          "Q14-24 violation: forbidden delta ledger file: " + p,
        )
      } else {
        violations.push(
          "Q14-24 violation: non-canonical openspec ledger path (must be openspec/changes/<change>/obligations.mars): " +
          p,
        )
      }
    } else {
      accepted.push(p)
    }
  }
  { passed: violations.length() == 0, accepted_ledgers: accepted, violations }
}

///|
/// Q14-25: Executable spec-gate fixture verifying that a change-root ledger at
/// `openspec/changes/demo/obligations.mars` is accepted, and adding a stray
/// `obligations.delta.mars` beside it causes rejection.
pub fn run_spec_gate_fixture_change_root() -> Result[Unit, String] {
  let clean_ws = ["openspec/changes/demo/obligations.mars"]
  let rep_ok = check_spec_gate_ledger_layout(clean_ws)
  if !rep_ok.passed ||
    !rep_ok.accepted_ledgers.contains("openspec/changes/demo/obligations.mars") {
    return Err("Q14-25 fixture failed: valid change-root ledger was not accepted")
  }
  let stray_delta_ws = [
    "openspec/changes/demo/obligations.mars",
    "openspec/changes/demo/obligations.delta.mars",
  ]
  let rep_bad = check_spec_gate_ledger_layout(stray_delta_ws)
  if rep_bad.passed || rep_bad.violations.length() == 0 {
    return Err(
      "Q14-25 negative control failed: stray obligations.delta.mars was not rejected",
    )
  }
  Ok(())
}

///|
/// Q14-26: Executable spec-gate fixture harness verifying that `gate_fn` rejects
/// `openspec/specs/demo/obligations.mars` with result `failed`.
/// Fails if a defective `gate_fn` permits ledgers inside `openspec/specs/`.
pub fn run_spec_gate_fixture_specs_dir(
  gate_fn : (Array[String]) -> SpecGateReport,
) -> Result[Unit, String] {
  let forbidden_ws = ["openspec/specs/demo/obligations.mars"]
  let rep = gate_fn(forbidden_ws)
  if rep.passed {
    return Err(
      "Q14-26 fixture failed: defective spec gate permitted openspec/specs/demo/obligations.mars",
    )
  }
  if rep.violations.length() == 0 {
    return Err(
      "Q14-26 fixture failed: spec gate rejected openspec/specs/demo/obligations.mars without identifying the forbidden path",
    )
  }
  Ok(())
}

///|
fn sg_line_is_prohibition(lower_line : String) -> Bool {
  lower_line.contains("reject") ||
  lower_line.contains("forbid") ||
  lower_line.contains("prohibit") ||
  lower_line.contains("disallow") ||
  lower_line.contains("must not") ||
  lower_line.contains("shall not") ||
  lower_line.contains("never") ||
  lower_line.contains("do not") ||
  lower_line.contains("removed") ||
  lower_line.contains("retired") ||
  lower_line.contains("legacy") ||
  lower_line.contains("invalid") ||
  lower_line.contains("deprecated")
}

///|
/// Q14-27: Conformance check over an interoperability specification document.
/// Verifies via proved kernel `@vproofs.q14_interop_doc_conforms` that the doc
/// specifies `openspec/changes/<change>/obligations.mars` as canonical and does
/// NOT prescribe `openspec/specs/.../obligations.mars` or `obligations.delta.mars`.
pub fn check_interop_spec_change_root_layout(
  doc_content : String,
) -> Result[Unit, String] {
  let mut has_canonical_change_root = false
  let mut prescribes_legacy_specs_dir = false
  let mut prescribes_legacy_delta = false
  for line in sg_split_lines(doc_content) {
    let lower = sg_lowercase_ascii(line)
    if line.contains(CANONICAL_CHANGE_LEDGER_TEMPLATE) &&
      !sg_line_is_prohibition(lower) {
      has_canonical_change_root = true
    }
    let mentions_specs_ledger = lower.contains("openspec/specs/") &&
      lower.contains("obligations.mars")
    if mentions_specs_ledger && !sg_line_is_prohibition(lower) {
      prescribes_legacy_specs_dir = true
    }
    let mentions_delta = lower.contains("obligations.delta.mars")
    if mentions_delta && !sg_line_is_prohibition(lower) {
      prescribes_legacy_delta = true
    }
  }
  if !@vproofs.q14_interop_doc_conforms(
      has_canonical_change_root, prescribes_legacy_specs_dir, prescribes_legacy_delta,
    ) {
    if !has_canonical_change_root {
      return Err(
        "Q14-27 violation: interop spec omits canonical layout openspec/changes/<change>/obligations.mars",
      )
    }
    if prescribes_legacy_specs_dir {
      return Err(
        "Q14-27 violation: interop spec prescribes legacy openspec/specs/.../obligations.mars layout",
      )
    }
    return Err(
      "Q14-27 violation: interop spec prescribes legacy obligations.delta.mars layout",
    )
  }
  Ok(())
}
