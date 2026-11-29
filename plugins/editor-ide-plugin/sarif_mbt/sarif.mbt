///| Pure MoonBit SARIF 2.1.0 converter for `moonbit-evidence/1` records and
/// MoonBit compiler diagnostics.
///
/// Preserves the strict Sec 8 10-value status vocabulary and never upgrades
/// `timeout`, `unknown`, `unsupported`, or `cancelled` to pass.

///|
pub const SARIF_SCHEMA : String = "https://json.schemastore.org/sarif-2.1.0.json"

///|
pub const SARIF_VERSION : String = "2.1.0"

///|
priv struct SarifRule {
  id : String
  name : String?
  short_description : String
  precision : String?
  provenance : String
}

///|
priv struct SarifResult {
  rule_id : String
  level : String
  message : String
  uri : String
  start_line : Int
  start_col : Int
  evidence_props : EvidenceProps?
}

///|
priv struct EvidenceProps {
  evidence_id : String?
  result : String
  method_ : String?
  toolchain_digest : String?
  closure_digest : String?
}

///| Map Sec 8 10-value status vocabulary strictly to SARIF 2.1.0 levels.
pub fn status_to_sarif_level(status : String) -> String {
  match status {
    "proved" | "passed" => "note"
    "failed" | "disproved" | "counterexample" | "tool-error" => "error"
    "timeout" | "unknown" | "unsupported" | "cancelled" => "warning"
    _ => "warning"
  }
}

///|
fn str_field_or(m : Map[String, Json], key : String, dflt : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => dflt
  }
}

///|
fn opt_str_field(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn int_field_or(m : Map[String, Json], key : String, dflt : Int) -> Int {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => dflt
  }
}

///|
fn obj_field_or_empty(m : Map[String, Json], key : String) -> Map[String, Json] {
  match m.get(key) {
    Some(Object(sub)) => sub
    _ => Map([])
  }
}

///|
fn arr_field_or_empty(m : Map[String, Json], key : String) -> Array[Json] {
  match m.get(key) {
    Some(Array(xs)) => xs
    _ => []
  }
}

///|
fn max_one(n : Int) -> Int {
  if n < 1 { 1 } else { n }
}

///|
fn to_ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    let cp = ch.to_int()
    if cp >= 65 && cp <= 90 {
      buf.write_char(Int::unsafe_to_char(cp + 32))
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    match cp {
      34 => buf.write_string("\\\"")
      92 => buf.write_string("\\\\")
      8 => buf.write_string("\\b")
      12 => buf.write_string("\\f")
      10 => buf.write_string("\\n")
      13 => buf.write_string("\\r")
      9 => buf.write_string("\\t")
      _ =>
        if cp < 32 {
          let hex = "0123456789abcdef"
          buf.write_string("\\u00")
          let hi = (cp >> 4) & 0xF
          let lo = cp & 0xF
          buf.write_string(hex[hi:hi + 1].to_owned())
          buf.write_string(hex[lo:lo + 1].to_owned())
        } else {
          buf.write_char(ch)
        }
    }
  }
  buf.write_char('"')
}

///|
fn write_opt_str(buf : StringBuilder, s : String?) -> Unit {
  match s {
    None => buf.write_string("null")
    Some(v) => write_json_str(buf, v)
  }
}

///|
fn write_indent(buf : StringBuilder, spaces : Int) -> Unit {
  for _i = 0; _i < spaces; _i = _i + 1 {
    buf.write_char(' ')
  }
}

///| Convert parsed JSON input (either `[records]` or `{records/evidence, diagnostics}`)
/// into deterministic, pretty-printed SARIF 2.1.0 JSON.
pub fn evidence_json_to_sarif(
  raw_data : Json,
  tool_version? : String = "1.0.0",
) -> String {
  let (records, diagnostics) : (Array[Json], Array[Json]) = match raw_data {
    Object(m) => {
      let recs = match m.get("records") {
        Some(Array(xs)) => xs
        _ => arr_field_or_empty(m, "evidence")
      }
      let diags = arr_field_or_empty(m, "diagnostics")
      (recs, diags)
    }
    Array(xs) => (xs, [])
    _ => ([], [])
  }

  let rules_map : Map[String, SarifRule] = Map([])
  let results : Array[SarifResult] = []

  for item in records {
    guard item is Object(rec) else { continue }
    let result_status = str_field_or(rec, "result", "unknown")
    let level = status_to_sarif_level(result_status)
    let claim = obj_field_or_empty(rec, "claim")
    let subject = obj_field_or_empty(rec, "subject")
    let obligation = str_field_or(claim, "obligation", "agentic.validation")
    let rule_id = "agentic/" + obligation

    if rules_map.get(rule_id) is None {
      rules_map[rule_id] = {
        id: rule_id,
        name: Some(obligation),
        short_description: "MoonBit Agentic Platform obligation: " + obligation,
        precision: Some("high"),
        provenance: "formal_evidence",
      }
    }

    let uri = match opt_str_field(rec, "file") {
      Some(f) => f
      None => str_field_or(subject, "file", "moon.mod.json")
    }
    let start_line = max_one(int_field_or(rec, "line", 1))
    let start_col = max_one(int_field_or(rec, "column", 1))
    let evidence_id_opt = opt_str_field(rec, "evidence_id")
    let closure_opt = opt_str_field(subject, "closure_digest")
    let ev_display = match evidence_id_opt {
      Some(v) => v
      None => "unknown"
    }
    let cl_display = match closure_opt {
      Some(v) => v
      None => "unknown"
    }
    let msg = "[" +
      result_status +
      "] obligation=" +
      obligation +
      " evidence=" +
      ev_display +
      " closure=" +
      cl_display

    results.push({
      rule_id,
      level,
      message: msg,
      uri,
      start_line,
      start_col,
      evidence_props: Some({
        evidence_id: evidence_id_opt,
        result: result_status,
        method_: opt_str_field(rec, "method"),
        toolchain_digest: opt_str_field(rec, "toolchain_digest"),
        closure_digest: closure_opt,
      }),
    })
  }

  for item in diagnostics {
    guard item is Object(diag) else { continue }
    let rule_id = str_field_or(diag, "code", "moon/diagnostic")
    if rules_map.get(rule_id) is None {
      rules_map[rule_id] = {
        id: rule_id,
        name: None,
        short_description: "MoonBit compiler diagnostic " + rule_id,
        precision: None,
        provenance: "compiler_resolved",
      }
    }
    let sev = to_ascii_lower(str_field_or(diag, "severity", "error"))
    let level = if sev == "error" {
      "error"
    } else if sev == "warning" {
      "warning"
    } else {
      "note"
    }
    let uri = str_field_or(diag, "file", "moon.mod.json")
    let start_line = max_one(int_field_or(diag, "line", 1))
    let start_col = max_one(int_field_or(diag, "column", 1))
    let msg = str_field_or(diag, "message", "")
    results.push({
      rule_id,
      level,
      message: msg,
      uri,
      start_line,
      start_col,
      evidence_props: None,
    })
  }

  let rule_keys : Array[String] = []
  rules_map.each(fn(k, _v) { rule_keys.push(k) })
  rule_keys.sort()

  let buf = StringBuilder()
  buf.write_string("{\n")
  buf.write_string("  \"$schema\": ")
  write_json_str(buf, SARIF_SCHEMA)
  buf.write_string(",\n")
  buf.write_string("  \"runs\": [\n")
  buf.write_string("    {\n")
  buf.write_string("      \"results\": [")
  if !results.is_empty() {
    buf.write_char('\n')
    for i = 0; i < results.length(); i = i + 1 {
      let r = results[i]
      write_indent(buf, 8)
      buf.write_string("{\n")
      write_indent(buf, 10)
      buf.write_string("\"level\": ")
      write_json_str(buf, r.level)
      buf.write_string(",\n")
      write_indent(buf, 10)
      buf.write_string("\"locations\": [\n")
      write_indent(buf, 12)
      buf.write_string("{\n")
      write_indent(buf, 14)
      buf.write_string("\"physicalLocation\": {\n")
      write_indent(buf, 16)
      buf.write_string("\"artifactLocation\": {\n")
      write_indent(buf, 18)
      buf.write_string("\"uri\": ")
      write_json_str(buf, r.uri)
      buf.write_char('\n')
      write_indent(buf, 16)
      buf.write_string("},\n")
      write_indent(buf, 16)
      buf.write_string("\"region\": {\n")
      write_indent(buf, 18)
      buf.write_string("\"startColumn\": ")
      buf.write_string(r.start_col.to_string())
      buf.write_string(",\n")
      write_indent(buf, 18)
      buf.write_string("\"startLine\": ")
      buf.write_string(r.start_line.to_string())
      buf.write_char('\n')
      write_indent(buf, 16)
      buf.write_string("}\n")
      write_indent(buf, 14)
      buf.write_string("}\n")
      write_indent(buf, 12)
      buf.write_string("}\n")
      write_indent(buf, 10)
      buf.write_string("],\n")
      write_indent(buf, 10)
      buf.write_string("\"message\": {\n")
      write_indent(buf, 12)
      buf.write_string("\"text\": ")
      write_json_str(buf, r.message)
      buf.write_char('\n')
      write_indent(buf, 10)
      buf.write_string("},\n")
      match r.evidence_props {
        Some(ep) => {
          write_indent(buf, 10)
          buf.write_string("\"properties\": {\n")
          write_indent(buf, 12)
          buf.write_string("\"closure_digest\": ")
          write_opt_str(buf, ep.closure_digest)
          buf.write_string(",\n")
          write_indent(buf, 12)
          buf.write_string("\"evidence_id\": ")
          write_opt_str(buf, ep.evidence_id)
          buf.write_string(",\n")
          write_indent(buf, 12)
          buf.write_string("\"method\": ")
          write_opt_str(buf, ep.method_)
          buf.write_string(",\n")
          write_indent(buf, 12)
          buf.write_string("\"result\": ")
          write_json_str(buf, ep.result)
          buf.write_string(",\n")
          write_indent(buf, 12)
          buf.write_string("\"toolchain_digest\": ")
          write_opt_str(buf, ep.toolchain_digest)
          buf.write_char('\n')
          write_indent(buf, 10)
          buf.write_string("},\n")
        }
        None => ()
      }
      write_indent(buf, 10)
      buf.write_string("\"ruleId\": ")
      write_json_str(buf, r.rule_id)
      buf.write_char('\n')
      write_indent(buf, 8)
      buf.write_char('}')
      if i + 1 < results.length() {
        buf.write_char(',')
      }
      buf.write_char('\n')
    }
    write_indent(buf, 6)
  }
  buf.write_string("],\n")
  buf.write_string("      \"tool\": {\n")
  buf.write_string("        \"driver\": {\n")
  buf.write_string(
    "          \"informationUri\": \"https://github.com/moonbitlang/moonbit-agent-guide\",\n",
  )
  buf.write_string("          \"name\": \"moonbit-agentic-platform\",\n")
  buf.write_string("          \"rules\": [")
  if !rule_keys.is_empty() {
    buf.write_char('\n')
    for i = 0; i < rule_keys.length(); i = i + 1 {
      let rk = rule_keys[i]
      let rule = rules_map.get(rk).unwrap()
      write_indent(buf, 12)
      buf.write_string("{\n")
      write_indent(buf, 14)
      buf.write_string("\"id\": ")
      write_json_str(buf, rule.id)
      buf.write_string(",\n")
      match rule.name {
        Some(nm) => {
          write_indent(buf, 14)
          buf.write_string("\"name\": ")
          write_json_str(buf, nm)
          buf.write_string(",\n")
        }
        None => ()
      }
      write_indent(buf, 14)
      buf.write_string("\"properties\": {\n")
      match rule.precision {
        Some(pr) => {
          write_indent(buf, 16)
          buf.write_string("\"precision\": ")
          write_json_str(buf, pr)
          buf.write_string(",\n")
        }
        None => ()
      }
      write_indent(buf, 16)
      buf.write_string("\"provenance\": ")
      write_json_str(buf, rule.provenance)
      buf.write_char('\n')
      write_indent(buf, 14)
      buf.write_string("},\n")
      write_indent(buf, 14)
      buf.write_string("\"shortDescription\": {\n")
      write_indent(buf, 16)
      buf.write_string("\"text\": ")
      write_json_str(buf, rule.short_description)
      buf.write_char('\n')
      write_indent(buf, 14)
      buf.write_string("}\n")
      write_indent(buf, 12)
      buf.write_char('}')
      if i + 1 < rule_keys.length() {
        buf.write_char(',')
      }
      buf.write_char('\n')
    }
    write_indent(buf, 10)
  }
  buf.write_string("],\n")
  buf.write_string("          \"version\": ")
  write_json_str(buf, tool_version)
  buf.write_char('\n')
  buf.write_string("        }\n")
  buf.write_string("      }\n")
  buf.write_string("    }\n")
  buf.write_string("  ],\n")
  buf.write_string("  \"version\": \"2.1.0\"\n")
  buf.write_string("}\n")
  buf.to_string()
}

///| Parse JSON text and convert to SARIF 2.1.0 string.
pub fn convert_evidence_text_to_sarif(
  json_text : String,
  tool_version? : String = "1.0.0",
) -> Result[String, String] {
  let trimmed = json_text.trim().to_owned()
  let parsed : Json = if trimmed.is_empty() {
    Json::array([])
  } else {
    @json.parse(trimmed) catch {
      err => return Err("invalid input JSON: " + err.to_string())
    }
  }
  Ok(evidence_json_to_sarif(parsed, tool_version~))
}
