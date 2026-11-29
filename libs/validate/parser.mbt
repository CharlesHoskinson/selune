///|
/// Raw result captured from executing a command inside the Bubblewrap sandbox.
#derive(Eq, Debug)
pub(all) struct RawExecutionResult {
  exit_code : Int?
  stdout : String
  stderr : String
  timed_out : Bool
  cancelled : Bool
  duration_ms : Int
}

///|
/// Named proved package obligation parsed from `moon prove` output (P1-08 / C15).
#derive(Eq, Debug)
pub(all) struct ProvedObligation {
  package_name : String
  goals_proved : Int
}

///|
/// Structured summary of `moon prove --frozen` output (P1-08 / C15).
#derive(Eq, Debug)
pub(all) struct ProveSummary {
  packages_proved : Int
  packages_total : Int
  total_goals_proved : Int
  failed_goals : Int
  timeout_goals : Int
  proved_obligations : Array[ProvedObligation]
  parsed_summary : Bool
}

///|
/// Compute canonical SHA-256 receipt digest (`sha256:<64-hex>`) over execution outputs.
pub fn compute_receipt_digest(
  method_kind : ValidationMethod,
  flags : Array[String],
  raw : RawExecutionResult,
) -> String {
  let exit_str = match raw.exit_code {
    Some(c) => c.to_string()
    None => "null"
  }
  let buf = StringBuilder()
  buf.write_string("{\"cancelled\":")
  buf.write_string(if raw.cancelled { "true" } else { "false" })
  buf.write_string(",\"exit_code\":")
  buf.write_string(exit_str)
  buf.write_string(",\"flags\":")
  buf.write_string(@ev.json_string_array(flags))
  buf.write_string(",\"method\":")
  buf.write_string(@ev.json_string(method_kind.as_str()))
  buf.write_string(",\"stderr_sha256\":")
  buf.write_string(@ev.json_string(@ev.sha256_utf8_hex(raw.stderr)))
  buf.write_string(",\"stdout_sha256\":")
  buf.write_string(@ev.json_string(@ev.sha256_utf8_hex(raw.stdout)))
  buf.write_string(",\"timed_out\":")
  buf.write_string(if raw.timed_out { "true" } else { "false" })
  buf.write_char('}')
  "sha256:" + @ev.sha256_utf8_hex(buf.to_string())
}

///|
fn ascii_to_lower(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn trim_ascii(s : String) -> String {
  let mut start = 0
  let mut end_excl = s.length()
  while start < end_excl {
    let c = s.code_unit_at(start).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      start = start + 1
    } else {
      break
    }
  }
  while end_excl > start {
    let c = s.code_unit_at(end_excl - 1).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      end_excl = end_excl - 1
    } else {
      break
    }
  }
  let buf = StringBuilder()
  for i = start; i < end_excl; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn parse_int_before(s : String, suffix : String) -> Int? {
  let idx = index_of_substr(s, suffix, 0)
  if idx <= 0 {
    return None
  }
  let mut end_p = idx
  while end_p > 0 && s.code_unit_at(end_p - 1).to_int() == 32 {
    end_p = end_p - 1
  }
  let mut start_p = end_p
  while start_p > 0 {
    let c = s.code_unit_at(start_p - 1).to_int()
    if c >= 48 && c <= 57 {
      start_p = start_p - 1
    } else {
      break
    }
  }
  if start_p == end_p {
    return None
  }
  let mut val = 0
  for i = start_p; i < end_p; i = i + 1 {
    val = val * 10 + (s.code_unit_at(i).to_int() - 48)
  }
  Some(val)
}

///|
fn parse_first_int_after(s : String, prefix : String) -> Int? {
  let idx = index_of_substr(s, prefix, 0)
  if idx < 0 {
    return None
  }
  let mut p = idx + prefix.length()
  while p < s.length() && s.code_unit_at(p).to_int() == 32 {
    p = p + 1
  }
  let mut val = 0
  let mut found = false
  while p < s.length() {
    let c = s.code_unit_at(p).to_int()
    if c >= 48 && c <= 57 {
      val = val * 10 + (c - 48)
      found = true
      p = p + 1
    } else {
      break
    }
  }
  if found {
    Some(val)
  } else {
    None
  }
}

///|
/// Parse real MoonBit 1.0 RC1 `moon prove --frozen` output into a ProveSummary (P1-08 / C15).
/// Recognizes package sections (`<pkg>\n  Succeeded: <N> goals proved`) and `Summary:` counts.
pub fn parse_moon_prove_summary(output : String) -> ProveSummary {
  let lines = split_lines(output)
  let obligations : Array[ProvedObligation] = []
  let mut current_pkg = ""
  let mut in_summary = false
  let mut packages_proved = 0
  let mut packages_total = 0
  let mut total_goals_proved = 0
  let mut failed_goals = 0
  let mut timeout_goals = 0
  let mut parsed_summary = false

  for raw_line in lines {
    let trimmed = trim_ascii(raw_line)
    if trimmed.length() == 0 {
      continue
    }
    if trimmed == "Summary:" {
      in_summary = true
      current_pkg = ""
      continue
    }
    let is_indented = raw_line.has_prefix(" ") || raw_line.has_prefix("\t")
    let low_trimmed = ascii_to_lower(trimmed)
    if !in_summary {
      if !is_indented && !trimmed.contains(":") && !trimmed.contains(" ") {
        current_pkg = trimmed
      } else if low_trimmed.has_prefix("succeeded:") {
        let g = match parse_int_before(low_trimmed, "goals proved") {
          Some(n) => Some(n)
          None => parse_int_before(low_trimmed, "goal proved")
        }
        match g {
          Some(n) =>
            if current_pkg.length() > 0 && n > 0 {
              obligations.push({ package_name: current_pkg, goals_proved: n })
            }
          None => ()
        }
      } else if low_trimmed.has_prefix("failed goals:") {
        match parse_first_int_after(low_trimmed, "failed goals:") {
          Some(n) => failed_goals = failed_goals + n
          None => ()
        }
      }
    } else {
      // Summary lines:
      //   1 of 1 packages proved
      //   3 goals proved
      //   0 goals proved, 1 timeout
      if low_trimmed.contains("packages proved") ||
        low_trimmed.contains("package proved") {
        let suf = if low_trimmed.contains("packages proved") {
          "packages proved"
        } else {
          "package proved"
        }
        match parse_int_before(low_trimmed, "of") {
          Some(p) => packages_proved = p
          None => ()
        }
        match parse_int_before(low_trimmed, suf) {
          Some(t) => {
            packages_total = t
            parsed_summary = true
          }
          None => ()
        }
      }
      if low_trimmed.contains("goals proved") ||
        low_trimmed.contains("goal proved") {
        let suf = if low_trimmed.contains("goals proved") {
          "goals proved"
        } else {
          "goal proved"
        }
        match parse_int_before(low_trimmed, suf) {
          Some(g) => {
            total_goals_proved = g
            parsed_summary = true
          }
          None => ()
        }
      }
      if low_trimmed.contains("timeout") {
        match parse_int_before(low_trimmed, "timeout") {
          Some(to_n) => timeout_goals = timeout_goals + to_n
          None => ()
        }
      }
    }
  }

  // Fallback if Summary was omitted but named package obligations were proved
  if !parsed_summary && obligations.length() > 0 {
    let mut gsum = 0
    for ob in obligations {
      gsum = gsum + ob.goals_proved
    }
    total_goals_proved = gsum
    packages_proved = obligations.length()
    packages_total = obligations.length()
    parsed_summary = true
  }

  {
    packages_proved,
    packages_total,
    total_goals_proved,
    failed_goals,
    timeout_goals,
    proved_obligations: obligations,
    parsed_summary,
  }
}

///|
/// Classify raw sandbox execution output into the strict 10-value EvidenceStatus vocabulary,
/// enforcing OOM detection and optional `required_proved_packages` for `MoonProve` (P1-08 / C15).
pub fn classify_execution_with_policy(
  method_kind : ValidationMethod,
  raw : RawExecutionResult,
  oom_killed? : Bool = false,
  required_proved_packages? : Array[String] = [],
) -> (@ev.EvidenceStatus, Array[String]) {
  if raw.cancelled {
    return (@ev.Cancelled, ["execution_cancelled"])
  }
  if raw.timed_out {
    return (@ev.Timeout, ["timeout_exceeded"])
  }
  if oom_killed {
    return (@ev.ToolError, ["sandbox_oom_killed"])
  }
  let combined = raw.stdout + "\n" + raw.stderr
  let low = ascii_to_lower(combined)
  match method_kind {
    MoonProve => {
      let summary = parse_moon_prove_summary(combined)
      match raw.exit_code {
        Some(0) =>
          if !summary.parsed_summary {
            (@ev.Unknown, ["prover_unparseable_goal_summary"])
          } else if summary.total_goals_proved <= 0 ||
            summary.proved_obligations.length() == 0 {
            (@ev.Unsupported, ["prover_zero_goals_proved"])
          } else if summary.packages_total <= 0 ||
            summary.packages_proved < summary.packages_total ||
            summary.failed_goals > 0 {
            (@ev.Failed, ["prover_incomplete_packages"])
          } else if summary.timeout_goals > 0 {
            (@ev.Timeout, ["prover_goal_timeout"])
          } else {
            let proved_names : Map[String, Bool] = Map([])
            for ob in summary.proved_obligations {
              if ob.goals_proved > 0 {
                proved_names[ob.package_name] = true
              }
            }
            let missing_req : Array[String] = []
            for req_pkg in required_proved_packages {
              if !proved_names.contains(req_pkg) {
                missing_req.push(req_pkg)
              }
            }
            if missing_req.length() > 0 {
              missing_req.sort()
              let joined = StringBuilder()
              for i = 0; i < missing_req.length(); i = i + 1 {
                if i > 0 {
                  joined.write_char(',')
                }
                joined.write_string(missing_req[i])
              }
              (
                @ev.Failed,
                ["prover_missing_required_packages:" + joined.to_string()],
              )
            } else {
              let notes : Array[String] = [
                "proved_goals_total:" + summary.total_goals_proved.to_string(),
              ]
              for ob in summary.proved_obligations {
                notes.push(
                  "proved_obligation:" +
                  ob.package_name +
                  ":" +
                  ob.goals_proved.to_string(),
                )
              }
              (@ev.Proved, notes)
            }
          }
        _ =>
          if low.contains("failed to locate any smt solver") ||
            low.contains("unrecognized subcommand") ||
            low.contains("unknown subcommand") ||
            low.contains("no such command") ||
            low.contains("why3") ||
            low.contains("not found") ||
            low.contains("not installed") ||
            low.contains("unsupported") {
            (@ev.Unsupported, ["prover_or_why3_unavailable"])
          } else if low.contains("counterexample") {
            (@ev.Counterexample, [])
          } else if low.contains("disproved") ||
            low.contains("refuted") ||
            low.contains("falsified") {
            (@ev.Disproved, [])
          } else if summary.timeout_goals > 0 ||
            low.contains("timeout") ||
            low.contains("timed out") {
            (@ev.Timeout, ["prover_timeout"])
          } else if low.contains("unknown") {
            (@ev.Unknown, ["prover_unknown"])
          } else if summary.failed_goals > 0 {
            (@ev.Failed, ["prover_failed_goals:" + summary.failed_goals.to_string()])
          } else {
            (@ev.ToolError, ["prover_tool_error"])
          }
      }
    }
    MoonCheck | MoonTest =>
      match raw.exit_code {
        Some(0) => (@ev.Passed, [])
        Some(126) | Some(127) | None =>
          (@ev.ToolError, ["sandbox_or_binary_error"])
        Some(_) =>
          if raw.stderr.contains("bwrap:") {
            (@ev.ToolError, ["bwrap_error"])
          } else {
            (@ev.Failed, [])
          }
      }
  }
}

///|
/// Classify raw sandbox execution output into the strict 10-value EvidenceStatus vocabulary.
/// P1-08 / C15: For `MoonProve`, exit code 0 alone is NEVER sufficient for `Proved` —
/// requires a parsed nonempty list of named proved obligations (`N goals proved` with `N > 0`)
/// and all proof packages verified (`packages_proved == packages_total > 0`).
pub fn classify_execution(
  method_kind : ValidationMethod,
  raw : RawExecutionResult,
) -> (@ev.EvidenceStatus, Array[String]) {
  classify_execution_with_policy(method_kind, raw)
}

///|
fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 10 {
      out.push(buf.to_string())
      buf.reset()
    } else if cu != 13 {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  let tail = buf.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn index_of_substr(haystack : String, needle : String, start : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return start
  }
  if start + nlen > hlen {
    return -1
  }
  for i = start; i <= hlen - nlen; i = i + 1 {
    let mut ok = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
/// Extract a JSON string value for `"key":"..."` from a single NDJSON object line.
fn extract_json_str(line : String, key : String) -> String? {
  let pat = "\"" + key + "\":"
  let idx = index_of_substr(line, pat, 0)
  if idx < 0 {
    return None
  }
  let mut p = idx + pat.length()
  while p < line.length() && line.code_unit_at(p).to_int() == 32 {
    p = p + 1
  }
  if p >= line.length() || line.code_unit_at(p).to_int() != 34 {
    return None
  }
  p = p + 1
  let buf = StringBuilder()
  while p < line.length() {
    let c = line.code_unit_at(p).to_int()
    if c == 34 {
      return Some(buf.to_string())
    }
    if c == 92 && p + 1 < line.length() {
      let next = line.code_unit_at(p + 1).to_int()
      if next == 110 {
        buf.write_char('\n')
      } else if next == 116 {
        buf.write_char('\t')
      } else if next == 114 {
        buf.write_char('\r')
      } else {
        buf.write_char(next.unsafe_to_char())
      }
      p = p + 2
    } else {
      buf.write_char(c.unsafe_to_char())
      p = p + 1
    }
  }
  None
}

///|
/// Extract an integer value for `"key":123` from a single NDJSON object line.
fn extract_json_int(line : String, key : String) -> Int? {
  let pat = "\"" + key + "\":"
  let idx = index_of_substr(line, pat, 0)
  if idx < 0 {
    return None
  }
  let mut p = idx + pat.length()
  while p < line.length() && line.code_unit_at(p).to_int() == 32 {
    p = p + 1
  }
  let mut val = 0
  let mut found = false
  while p < line.length() {
    let c = line.code_unit_at(p).to_int()
    if c >= 48 && c <= 57 {
      val = val * 10 + (c - 48)
      found = true
      p = p + 1
    } else {
      break
    }
  }
  if found {
    Some(val)
  } else {
    None
  }
}

///|
/// Parse `"L1:C1-L2:C2"` loc string emitted by `moon check --output-json`.
fn parse_loc_range(loc : String) -> (Int, Int, Int?, Int?) {
  let nums : Array[Int] = []
  let mut cur = 0
  let mut in_num = false
  for i = 0; i < loc.length(); i = i + 1 {
    let c = loc.code_unit_at(i).to_int()
    if c >= 48 && c <= 57 {
      cur = cur * 10 + (c - 48)
      in_num = true
    } else if in_num {
      nums.push(cur)
      cur = 0
      in_num = false
    }
  }
  if in_num {
    nums.push(cur)
  }
  let sl = if nums.length() >= 1 { nums[0] } else { 1 }
  let sc = if nums.length() >= 2 { nums[1] } else { 1 }
  let el : Int? = if nums.length() >= 3 { Some(nums[2]) } else { None }
  let ec : Int? = if nums.length() >= 4 { Some(nums[3]) } else { None }
  (sl, sc, el, ec)
}

///|
fn slice_ascii(s : String, start : Int, end_excl : Int) -> String {
  let buf = StringBuilder()
  let s0 = if start < 0 { 0 } else { start }
  let e0 = if end_excl > s.length() { s.length() } else { end_excl }
  for i = s0; i < e0; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn parse_uint_at(s : String, start : Int) -> (Int, Int)? {
  let mut p = start
  let mut val = 0
  let mut found = false
  while p < s.length() {
    let c = s.code_unit_at(p).to_int()
    if c >= 48 && c <= 57 {
      val = val * 10 + (c - 48)
      found = true
      p = p + 1
    } else {
      break
    }
  }
  if found {
    Some((val, p))
  } else {
    None
  }
}

///|
/// Text fallback diagnostic parser matching `error[CODE]: file:line:col[-end_line:end_col] msg`.
fn parse_text_diagnostic(
  line : String,
  default_rule : String,
) -> @ev.Diagnostic? {
  let low = ascii_to_lower(line)
  let err_idx = index_of_substr(low, "error", 0)
  let warn_idx = index_of_substr(low, "warning", 0)
  let (idx, level, kw_len) = if err_idx >= 0 &&
    (warn_idx < 0 || err_idx < warn_idx) {
    (err_idx, @ev.Error, 5)
  } else if warn_idx >= 0 {
    (warn_idx, @ev.Warning, 7)
  } else {
    return None
  }
  let mut p = idx + kw_len
  let mut code = default_rule
  if p < line.length() && line.code_unit_at(p).to_int() == 91 {
    let close = index_of_substr(line, "]", p + 1)
    if close < 0 {
      return None
    }
    code = slice_ascii(line, p + 1, close)
    p = close + 1
  }
  if p >= line.length() || line.code_unit_at(p).to_int() != 58 {
    return None
  }
  p = p + 1
  while p < line.length() && line.code_unit_at(p).to_int() == 32 {
    p = p + 1
  }
  let file_start = p
  while p < line.length() {
    let c = line.code_unit_at(p).to_int()
    if c == 58 || c == 32 || c == 9 {
      break
    }
    p = p + 1
  }
  if p <= file_start ||
    p >= line.length() ||
    line.code_unit_at(p).to_int() != 58 {
    return None
  }
  let file_uri = slice_ascii(line, file_start, p)
  p = p + 1
  let (sl, p1) = match parse_uint_at(line, p) {
    Some(r) => r
    None => return None
  }
  if p1 >= line.length() || line.code_unit_at(p1).to_int() != 58 {
    return None
  }
  let (sc, p2) = match parse_uint_at(line, p1 + 1) {
    Some(r) => r
    None => return None
  }
  let mut p_cur = p2
  let mut el : Int? = None
  let mut ec : Int? = None
  if p_cur < line.length() && line.code_unit_at(p_cur).to_int() == 45 {
    match parse_uint_at(line, p_cur + 1) {
      Some((el_v, p3)) =>
        if p3 < line.length() && line.code_unit_at(p3).to_int() == 58 {
          match parse_uint_at(line, p3 + 1) {
            Some((ec_v, p4)) => {
              el = Some(el_v)
              ec = Some(ec_v)
              p_cur = p4
            }
            None => ()
          }
        }
      None => ()
    }
  }
  let msg_raw = trim_ascii(slice_ascii(line, p_cur, line.length()))
  let msg = if msg_raw.length() > 0 { msg_raw } else { line }
  Some(
    @ev.Diagnostic::new(
      rule_id=code,
      level~,
      message=msg,
      file_uri~,
      start_line=sl,
      start_column=sc,
      end_line=el,
      end_column=ec,
    ),
  )
}

///|
/// Parse MoonBit 1.0 RC1 JSON diagnostic lines from `moon check --output-json`,
/// `moon test --test-failure-json`, and `moon prove` into SARIF Diagnostics (with text fallback).
pub fn parse_moon_diagnostics(
  output : String,
  method_kind : ValidationMethod,
) -> Array[@ev.Diagnostic] {
  let diags : Array[@ev.Diagnostic] = []
  for raw_line in split_lines(output) {
    let line = trim_ascii(raw_line)
    if line.length() == 0 {
      continue
    }
    if line.has_prefix("{") {
      match extract_json_str(line, "$message_type") {
        Some("diagnostic") => {
          let lvl_str = extract_json_str(line, "level").unwrap_or("error")
          let level : @ev.SarifLevel = if lvl_str == "warning" {
            @ev.Warning
          } else if lvl_str == "note" {
            @ev.Note
          } else {
            @ev.Error
          }
          let rule_id = match extract_json_int(line, "error_code") {
            Some(code) => "E" + code.to_string()
            None => method_kind.as_str()
          }
          let path = extract_json_str(line, "path").unwrap_or("")
          let msg = extract_json_str(line, "message").unwrap_or(line)
          let loc = extract_json_str(line, "loc").unwrap_or("1:1")
          let (sl, sc, el, ec) = parse_loc_range(loc)
          diags.push(
            @ev.Diagnostic::new(
              rule_id~,
              level~,
              message=msg,
              file_uri=path,
              start_line=sl,
              start_column=sc,
              end_line=el,
              end_column=ec,
            ),
          )
          continue
        }
        _ => ()
      }
      match extract_json_str(line, "test_name") {
        Some(tname) => {
          let pkg = extract_json_str(line, "package").unwrap_or("")
          let fname = extract_json_str(line, "filename").unwrap_or("")
          let msg = extract_json_str(line, "message").unwrap_or(
            "test failed: " + tname,
          )
          let uri = if pkg.length() > 0 && fname.length() > 0 {
            pkg + "/" + fname
          } else {
            fname
          }
          diags.push(
            @ev.Diagnostic::new(
              rule_id="moon-test.failure",
              level=@ev.Error,
              message="[" + tname + "] " + msg,
              file_uri=uri,
              start_line=1,
              start_column=1,
            ),
          )
          continue
        }
        None => ()
      }
    }
    match parse_text_diagnostic(line, method_kind.as_str()) {
      Some(d) => diags.push(d)
      None => ()
    }
  }
  diags
}
