///|
fn parse_nonneg_int(s : String) -> Int32? {
  let trimmed = s.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in trimmed {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      return None
    }
    acc = acc * 10 + (code - 48)
  }
  Some(acc)
}

///|
fn parse_pos(s : String) -> SourcePos? {
  guard s.split_once(":") is Some((l_v, c_v)) else { return None }
  match (parse_nonneg_int(l_v.to_owned()), parse_nonneg_int(c_v.to_owned())) {
    (Some(line), Some(col)) => Some({ line, col, })
    _ => None
  }
}

///|
/// Parse a one-based `"line:col-line:col"` range string.
pub fn parse_range(s : String) -> SourceRange raise ToolchainParseError {
  let trimmed = s.trim().to_owned()
  guard trimmed.split_once("-") is Some((lhs_v, rhs_v)) else {
    raise InvalidRange(input=s)
  }
  match (parse_pos(lhs_v.to_owned()), parse_pos(rhs_v.to_owned())) {
    (Some(start), Some(end)) => { start, end, }
    _ => raise InvalidRange(input=s)
  }
}

///|
fn json_str_field(
  obj : Map[String, Json],
  key : String,
) -> String raise ToolchainParseError {
  match obj.get(key) {
    Some(String(s)) => s
    Some(_) => raise InvalidJson(msg="field '" + key + "' is not a string")
    None => raise InvalidJson(msg="missing string field '" + key + "'")
  }
}

///|
fn json_opt_str_field(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn json_int_field(obj : Map[String, Json], key : String) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
fn parse_diagnostic_object(
  obj : Map[String, Json],
) -> Diagnostic raise ToolchainParseError {
  let level = json_str_field(obj, "level")
  let error_code = json_int_field(obj, "error_code")
  let path = json_opt_str_field(obj, "path")
  let loc_str = json_opt_str_field(obj, "loc")
  let range : SourceRange? = if loc_str.is_empty() {
    None
  } else {
    Some(parse_range(loc_str))
  }
  let message = json_str_field(obj, "message")
  let context = json_opt_str_field(obj, "context")
  { level, error_code, path, range, message, context, }
}

///|
/// Parse NDJSON + summary output from `moon check --output-json`.
pub fn parse_check_json(
  output : String,
) -> CheckResult raise ToolchainParseError {
  let diagnostics : Array[Diagnostic] = []
  let mut warning_count = 0
  let mut error_count = 0
  let mut up_to_date = false
  let normalized = canonicalize_text_lf(output)
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.is_empty() {
      continue
    }
    if line.has_prefix("{") {
      let parsed = @json.parse(line) catch {
        err => raise InvalidJson(msg=err.to_string())
      }
      guard parsed is Object(obj) else { continue }
      if json_opt_str_field(obj, "$message_type") == "diagnostic" {
        let diag = parse_diagnostic_object(obj)
        if diag.level == "error" {
          error_count = error_count + 1
        } else if diag.level == "warning" {
          warning_count = warning_count + 1
        }
        diagnostics.push(diag)
      }
    } else if line.has_prefix("Finished. moon:") {
      up_to_date = true
    }
  }
  { diagnostics, warning_count, error_count, up_to_date, }
}

///|
fn extract_labeled_int(line : String, label : String) -> Int32? {
  guard line.find(label) is Some(idx) else { return None }
  let after = line[idx + label.length():].to_owned()
  let mut digits = ""
  for ch in after {
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      digits = digits + ch.to_string()
    } else if !digits.is_empty() {
      break
    }
  }
  parse_nonneg_int(digits)
}

///|
/// Parse NDJSON failures + summary line from `moon test --test-failure-json`.
pub fn parse_test_output(
  output : String,
) -> TestResult raise ToolchainParseError {
  let failures : Array[TestFailure] = []
  let mut total = 0
  let mut passed = 0
  let mut failed = 0
  let mut unsupported = 0
  let normalized = canonicalize_text_lf(output)
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.is_empty() {
      continue
    }
    if line.has_prefix("{") {
      let parsed = @json.parse(line) catch {
        err => raise InvalidJson(msg=err.to_string())
      }
      guard parsed is Object(obj) else { continue }
      if obj.contains("test_name") && obj.contains("package") {
        failures.push({
          pkg: json_str_field(obj, "package"),
          filename: json_opt_str_field(obj, "filename"),
          index: json_opt_str_field(obj, "index"),
          test_name: json_str_field(obj, "test_name"),
          message: json_opt_str_field(obj, "message"),
        })
      }
    } else if line.has_prefix("Total tests:") {
      match extract_labeled_int(line, "Total tests:") {
        Some(n) => total = n
        None => ()
      }
      match extract_labeled_int(line, "passed:") {
        Some(n) => passed = n
        None => ()
      }
      match extract_labeled_int(line, "failed:") {
        Some(n) => failed = n
        None => ()
      }
      // rc2 adds `unsupported: N`; it is reported, never counted as passed.
      match extract_labeled_int(line, "unsupported:") {
        Some(n) => unsupported = n
        None => ()
      }
    }
  }
  { total, passed, failed, unsupported, failures, }
}

///|
/// Parse `moon prove --output-json` output without ever upgrading missing-solver
/// or tool errors into a proved result.
pub fn parse_prove_output(
  exit_code : Int32,
  output : String,
) -> ProveResult raise ToolchainParseError {
  let diagnostics : Array[Diagnostic] = []
  let mut raw_error : String? = None
  let mut missing_solver : String? = None
  let normalized = canonicalize_text_lf(output)
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.is_empty() {
      continue
    }
    if line.has_prefix("{") {
      let parsed = @json.parse(line) catch {
        err => raise InvalidJson(msg=err.to_string())
      }
      guard parsed is Object(obj) else { continue }
      if json_opt_str_field(obj, "$message_type") == "diagnostic" {
        diagnostics.push(parse_diagnostic_object(obj))
      }
    } else if line.contains("failed to locate any SMT solver") {
      missing_solver = Some(line)
      raw_error = Some(line)
    } else if line.has_prefix("Error:") {
      raw_error = Some(line)
    }
  }
  let mut has_error_diag = false
  let mut has_proof_failure = false
  for d in diagnostics {
    if d.level == "error" {
      has_error_diag = true
    }
  }
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.has_prefix("Failed:") ||
      line.contains("goals failed") ||
      line.contains("could not be proved") ||
      line.contains("counterexample") ||
      line.contains("Counterexample") {
      has_proof_failure = true
    }
  }
  let status : ProveStatus = match missing_solver {
    Some(msg) => MissingSolver(msg)
    None =>
      if exit_code == 0 && !has_error_diag && !has_proof_failure && raw_error is None {
        Proved
      } else if has_error_diag || has_proof_failure {
        Failed
      } else {
        ToolError(raw_error.unwrap_or("moon prove exited non-zero"))
      }
  }
  { status, diagnostics, raw_error, }
}
