// MoonBit Wasm Component Model Guest Stub Template
// Regenerate bindings with:
//   wit-bindgen moonbit wit/ --world agentic-guest --out-dir . \
//     --derive-debug --derive-eq --derive-error --ignore-stub
//
// Keep custom implementation inside stub.mbt; use --ignore-stub on regeneration
// so wit-bindgen refreshes ABI glue without overwriting your logic.

///|
#derive(Debug, Eq)
pub(all) enum EvidenceStatus {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
#derive(Debug, Eq)
pub(all) struct SymbolRef {
  logical_id : String
  interface_digest : String
  body_digest : String
  pkg : String
}

///|
#derive(Debug, Eq)
pub(all) struct Diagnostic {
  rule_id : String
  severity : String
  message : String
  file_path : String
  line : UInt
  column : UInt
}

///|
#derive(Debug, Eq)
pub(all) struct EvidenceSummary {
  evidence_id : String
  closure_digest : String
  status : EvidenceStatus
  obligation : String
}

///|
/// Exact Sec 8 rule: only `proved` and `passed` satisfy acceptance gates.
/// `timeout`, `unknown`, `unsupported`, and `cancelled` are never upgraded.
pub fn is_evidence_acceptable(status : EvidenceStatus) -> Bool {
  match status {
    Proved | Passed => true
    _ => false
  }
}

///|
pub fn format_symbol_card(sym : SymbolRef) -> String {
  "[\{sym.pkg}] \{sym.logical_id} (if=\{sym.interface_digest}, body=\{sym.body_digest})"
}

///|
/// Enforces Global Commit Invariant 3: evidence must bind the candidate's exact closure.
pub fn verify_evidence_binding(
  ev : EvidenceSummary,
  expected_closure : String,
) -> Bool {
  ev.closure_digest == expected_closure && is_evidence_acceptable(ev.status)
}

///|
/// RFC 8259 compliant JSON string escaping (quotes, backslashes, and control chars < 0x20).
pub fn json_escape_string(s : String) -> String {
  let hex : FixedArray[Char] = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e',
    'f',
  ]
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let code = s[i].to_int()
    if code == 34 {
      buf.write_string("\\\"")
    } else if code == 92 {
      buf.write_string("\\\\")
    } else if code == 8 {
      buf.write_string("\\b")
    } else if code == 12 {
      buf.write_string("\\f")
    } else if code == 10 {
      buf.write_string("\\n")
    } else if code == 13 {
      buf.write_string("\\r")
    } else if code == 9 {
      buf.write_string("\\t")
    } else if code < 32 {
      buf.write_string("\\u00")
      buf.write_char(hex[(code >> 4) & 0xF])
      buf.write_char(hex[code & 0xF])
    } else {
      buf.write_char(code.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
pub fn format_diagnostic_json(diag : Diagnostic) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"ruleId\":\"")
  buf.write_string(json_escape_string(diag.rule_id))
  buf.write_string("\",\"severity\":\"")
  buf.write_string(json_escape_string(diag.severity))
  buf.write_string("\",\"file\":\"")
  buf.write_string(json_escape_string(diag.file_path))
  buf.write_string("\",\"line\":")
  buf.write_string(diag.line.to_string())
  buf.write_string(",\"column\":")
  buf.write_string(diag.column.to_string())
  buf.write_string(",\"message\":\"")
  buf.write_string(json_escape_string(diag.message))
  buf.write_string("\"}")
  buf.to_string()
}
