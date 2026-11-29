///|
pub const SARIF_SCHEMA_V2_1_0 : String = "https://json.schemastore.org/sarif-2.1.0.json"

///|
pub const SARIF_VERSION_2_1_0 : String = "2.1.0"

///|
#derive(Eq, Debug)
pub(all) enum SarifLevel {
  Error
  Warning
  Note
}

///|
pub fn SarifLevel::as_str(self : SarifLevel) -> String {
  match self {
    Error => "error"
    Warning => "warning"
    Note => "note"
  }
}

///|
/// Structured diagnostic convertible into OASIS SARIF v2.1.0 Result.
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  rule_id : String
  level : SarifLevel
  message : String
  file_uri : String
  start_line : Int
  start_column : Int
  end_line : Int?
  end_column : Int?
}

///|
pub fn Diagnostic::new(
  rule_id~ : String,
  level~ : SarifLevel,
  message~ : String,
  file_uri? : String = "",
  start_line? : Int = 1,
  start_column? : Int = 1,
  end_line? : Int? = None,
  end_column? : Int? = None,
) -> Diagnostic {
  {
    rule_id,
    level,
    message,
    file_uri,
    start_line,
    start_column,
    end_line,
    end_column,
  }
}

///|
/// Export an EvidenceRecord and its diagnostics as OASIS SARIF v2.1.0 JSON.
pub fn export_sarif_v2_1_0(
  record : EvidenceRecord,
  diagnostics : Array[Diagnostic],
  tool_version? : String = "1.0.0",
) -> String {
  let status = record.result()
  let exec_ok = status.is_positive()
  let effective : Array[Diagnostic] = []
  for d in diagnostics {
    effective.push(d)
  }
  if effective.length() == 0 && !exec_ok {
    let lvl : SarifLevel = match status {
      Failed | Disproved | Counterexample | Timeout | ToolError => Error
      _ => Warning
    }
    effective.push(
      Diagnostic::new(
        rule_id="moonbit.evidence." + status.as_str(),
        level=lvl,
        message="Obligation " +
        record.claim().obligation() +
        " ended with status " +
        status.as_str(),
      ),
    )
  }

  // Deduplicate and sort rule IDs deterministically
  let rule_set : Map[String, Bool] = Map([])
  let rule_ids : Array[String] = []
  for d in effective {
    if !rule_set.contains(d.rule_id) {
      rule_set[d.rule_id] = true
      rule_ids.push(d.rule_id)
    }
  }
  rule_ids.sort()

  let buf = StringBuilder()
  buf.write_string("{\"$schema\":")
  buf.write_string(json_string(SARIF_SCHEMA_V2_1_0))
  buf.write_string(",\"runs\":[{\"invocations\":[{\"executionSuccessful\":")
  buf.write_string(if exec_ok { "true" } else { "false" })
  buf.write_string(",\"properties\":{")
  buf.write_string("\"candidate\":")
  buf.write_string(json_string(record.subject().candidate()))
  buf.write_string(",\"closure_digest\":")
  buf.write_string(json_string(record.subject().closure_digest()))
  buf.write_string(",\"evidence_id\":")
  buf.write_string(json_string(record.evidence_id()))
  buf.write_string(",\"method\":")
  buf.write_string(json_string(record.method_name()))
  buf.write_string(",\"obligation\":")
  buf.write_string(json_string(record.claim().obligation()))
  buf.write_string(",\"receipt_digest\":")
  buf.write_string(json_string(record.receipt_digest()))
  buf.write_string(",\"status\":")
  buf.write_string(json_string(status.as_str()))
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(json_string(record.toolchain_digest()))
  buf.write_string("}}],\"results\":[")

  for i = 0; i < effective.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let d = effective[i]
    buf.write_string("{\"level\":")
    buf.write_string(json_string(d.level.as_str()))
    if d.file_uri.length() > 0 {
      let sl = if d.start_line < 1 { 1 } else { d.start_line }
      let sc = if d.start_column < 1 { 1 } else { d.start_column }
      buf.write_string(",\"locations\":[{\"physicalLocation\":{\"artifactLocation\":{\"uri\":")
      buf.write_string(json_string(d.file_uri))
      buf.write_string("},\"region\":{")
      match d.end_column {
        Some(ec) => {
          let ec_v = if ec < 1 { 1 } else { ec }
          buf.write_string("\"endColumn\":")
          buf.write_string(ec_v.to_string())
          buf.write_char(',')
        }
        None => ()
      }
      match d.end_line {
        Some(el) => {
          let el_v = if el < sl { sl } else { el }
          buf.write_string("\"endLine\":")
          buf.write_string(el_v.to_string())
          buf.write_char(',')
        }
        None => ()
      }
      buf.write_string("\"startColumn\":")
      buf.write_string(sc.to_string())
      buf.write_string(",\"startLine\":")
      buf.write_string(sl.to_string())
      buf.write_string("}}}]")
    }
    buf.write_string(",\"message\":{\"text\":")
    buf.write_string(json_string(d.message))
    buf.write_string("},\"properties\":{\"evidence_id\":")
    buf.write_string(json_string(record.evidence_id()))
    buf.write_string(",\"obligation\":")
    buf.write_string(json_string(record.claim().obligation()))
    buf.write_string(",\"status\":")
    buf.write_string(json_string(status.as_str()))
    buf.write_string("},\"ruleId\":")
    buf.write_string(json_string(d.rule_id))
    buf.write_char('}')
  }

  buf.write_string("],\"tool\":{\"driver\":{\"informationUri\":\"https://moonbitlang.com\",\"name\":\"moonbit-agentic-validator\",\"rules\":[")
  for i = 0; i < rule_ids.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let rid = rule_ids[i]
    buf.write_string("{\"id\":")
    buf.write_string(json_string(rid))
    buf.write_string(",\"shortDescription\":{\"text\":")
    buf.write_string(json_string("MoonBit validation rule " + rid))
    buf.write_string("}}")
  }
  buf.write_string("],\"version\":")
  buf.write_string(json_string(tool_version))
  buf.write_string("}}}],\"version\":")
  buf.write_string(json_string(SARIF_VERSION_2_1_0))
  buf.write_char('}')
  buf.to_string()
}
