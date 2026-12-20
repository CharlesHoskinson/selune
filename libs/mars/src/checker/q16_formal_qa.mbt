///|
/// Silverfire v1.0.0 T16 Cross-Tool 10-Tool Formal QA Gate
/// (`libs/mars/src/checker/q16_formal_qa.mbt`):
/// - Enforces exact coverage of all 10 installed formal tools (`moon-prove`,
///   `quint`, `lean4`, `mars`, `drwatt`, `openspec`, `z3`, `cvc5`, `bitwuzla`,
///   `cbmc`) with BOTH a `GateVerifier`-verified positive-control `ReceiptV2`
///   AND a `GateVerifier`-verified negative-control `ReceiptV2` on the exact
///   live non-zero clean git tree (`dirty_count == 0`) and real toolchain digest,
///   using strictly out-of-band expected envelope SHA-256 digests (ZERO self-hash
///   fallback; ZERO borrowing of expected digests or tool sets from untrusted
///   manifests).
/// - Integrates live execution of `Q11-19` planted-fault matrix (`14/14`),
///   `Q11-20` forged-vs-honest verifier suite, `Q11-21` cached-vs-fresh oracle
///   (using the existing private CI cache double in `q11_ci_suites.mbt`), and
///   `Q11-22` unguarded-fault rejection.
/// - Enforces fail-closed zero-credit policy (`Q16[uninstalled-tool-credit-rejected]`)
///   for uninstalled owner-gated tools under `T-OWN-02` (`jasminc`, `jasmin-ct`,
///   `jasmin2ec`, `easycrypt`), while honestly tracking `NEEDS-RUN` disclosures
///   with `release_credit: false`.
/// - Every gate decision is governed directly by dual-prelude `moon prove`
///   kernels in `hoskinson/agentic_mars/src/checker/proofs` (`q16_kernel.mbt`).

///|
pub const Q16_FORMAL_QA_MANIFEST_SCHEMA : String = "silverfire-formal-qa-manifest/1"

///|
pub const Q16_INSTALLED_TOOL_COUNT : Int = 10

///|
/// Canonical 10 installed formal verification tools on `tyr` (`GAMEPLAN.md:334`).
pub fn q16_required_installed_tools() -> Array[String] {
  [
    "moon-prove", "quint", "lean4", "mars", "drwatt", "openspec", "z3", "cvc5",
    "bitwuzla", "cbmc",
  ]
}

///|
/// Canonical 4 uninstalled owner-gated tools under `T-OWN-02`.
pub fn q16_uninstalled_owner_gated_tools() -> Array[String] {
  ["jasminc", "jasmin-ct", "jasmin2ec", "easycrypt"]
}

///|
/// Canonical registered negative-control fault ID for each installed tool (`W4-08`).
pub fn q16_expected_negative_fault_id(tool_id : String) -> String {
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
/// Canonical expected `row` for a tool control receipt (`W4-08`).
pub fn q16_expected_control_row(tool_id : String, polarity : String) -> String {
  "QA-" + tool_id + "-" + polarity
}

///|
/// Canonical expected `method_name` for a tool control receipt (`W4-08`).
pub fn q16_expected_control_method(
  tool_id : String,
  polarity : String,
) -> String {
  "formal-qa-" + tool_id + "-" + polarity
}

///|
fn q16_allowed_executables(tool_id : String) -> Array[String] {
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
fn q16_path_basename(raw : String) -> String {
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
fn q16_is_nonzero_sha256_hex(raw : String) -> Bool {
  let hex = q16_normalize_sha256(raw)
  if !@ev.is_raw_sha256_hex(hex) {
    return false
  }
  for i in 0..<hex.length() {
    if hex.code_unit_at(i).to_int() != 48 {
      return true
    }
  }
  false
}

///|
fn q16_parse_int_strict(raw : String) -> Int? {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if s.code_unit_at(0).to_int() == 45 {
    neg = true
    idx = 1
    if idx >= s.length() {
      return None
    }
  }
  let mut acc = 0
  while idx < s.length() {
    let d = s.code_unit_at(idx).to_int()
    if d < 48 || d > 57 {
      return None
    }
    acc = acc * 10 + (d - 48)
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn q16_is_generic_or_incidental_diagnostic(raw : String) -> Bool {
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
fn q16_allowed_negative_exit_codes(tool_id : String) -> Array[Int] {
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
fn q16_allowed_negative_verdicts(tool_id : String) -> Array[String] {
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
fn q16_is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn q16_is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn q16_is_ascii_alnum_or_underscore(ch : Char) -> Bool {
  q16_is_ascii_alpha(ch) || q16_is_ascii_digit(ch) || ch == '_'
}

///|
fn q16_is_ident_or_hyphen_token(s : String) -> Bool {
  let chars = s.to_array()
  if chars.is_empty() {
    return false
  }
  for ch in chars {
    if !q16_is_ascii_alnum_or_underscore(ch) && ch != '-' {
      return false
    }
  }
  true
}

///|
fn q16_is_hex64(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() != 64 {
    return false
  }
  for ch in chars {
    let ok = (ch >= '0' && ch <= '9') ||
      (ch >= 'a' && ch <= 'f') ||
      (ch >= 'A' && ch <= 'F')
    if !ok {
      return false
    }
  }
  true
}

///|
fn q16_slice_chars(chars : Array[Char], lo : Int, hi : Int) -> String {
  if lo >= hi || lo < 0 || hi > chars.length() {
    return ""
  }
  let sb = StringBuilder(capacity=hi - lo)
  for i in lo..<hi {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn q16_strip_prefix(s : String, prefix : String) -> String? {
  if !s.has_prefix(prefix) {
    return None
  }
  let sc = s.to_array()
  let pc = prefix.to_array()
  Some(q16_slice_chars(sc, pc.length(), sc.length()))
}

///|
fn q16_strip_suffix(s : String, suffix : String) -> String? {
  if !s.has_suffix(suffix) {
    return None
  }
  let sc = s.to_array()
  let fc = suffix.to_array()
  Some(q16_slice_chars(sc, 0, sc.length() - fc.length()))
}

///|
/// Normalize a single-line diagnostic: reject newlines/CR/NUL, collapse runs of
/// ASCII space/tab into single space, and trim ends.
fn q16_normalize_diag_line(raw : String) -> String? {
  let chars = raw.to_array()
  let sb = StringBuilder(capacity=chars.length())
  let mut in_ws = false
  let mut wrote_any = false
  for ch in chars {
    if ch == '\n' || ch == '\r' || ch == '\u0000' {
      return None
    }
    if ch == ' ' || ch == '\t' {
      if wrote_any {
        in_ws = true
      }
    } else {
      if in_ws {
        sb.write_char(' ')
        in_ws = false
      }
      sb.write_char(ch)
      wrote_any = true
    }
  }
  let out = sb.to_string()
  if out == "" {
    None
  } else {
    Some(out)
  }
}

///|
/// Parse a strict positive decimal integer (`N >= 1`, no leading zeros) at `start`.
fn q16_parse_pos_int_at(chars : Array[Char], start : Int) -> (Int, Int)? {
  let n = chars.length()
  if start >= n || chars[start] < '1' || chars[start] > '9' {
    return None
  }
  let mut i = start
  let mut val = 0
  let mut digits = 0
  while i < n && q16_is_ascii_digit(chars[i]) {
    digits = digits + 1
    if digits > 9 {
      return None
    }
    val = val * 10 + (chars[i].to_int() - 48)
    i = i + 1
  }
  Some((val, i))
}

///|
/// Parse a strict non-negative decimal integer (`0` or `[1-9][0-9]*`, no `00`/`01`).
fn q16_parse_nonneg_int_at(chars : Array[Char], start : Int) -> (Int, Int)? {
  let n = chars.length()
  if start >= n {
    return None
  }
  if chars[start] == '0' {
    if start + 1 < n && q16_is_ascii_digit(chars[start + 1]) {
      return None
    }
    return Some((0, start + 1))
  }
  q16_parse_pos_int_at(chars, start)
}

///|
fn q16_parse_pos_int_exact(s : String) -> Int? {
  let chars = s.to_array()
  match q16_parse_pos_int_at(chars, 0) {
    Some((v, end_idx)) if end_idx == chars.length() => Some(v)
    _ => None
  }
}

///|
fn q16_parse_nonneg_int_exact(s : String) -> Int? {
  let chars = s.to_array()
  match q16_parse_nonneg_int_at(chars, 0) {
    Some((v, end_idx)) if end_idx == chars.length() => Some(v)
    _ => None
  }
}

///|
fn q16_is_decimal_number_exact(s : String) -> Bool {
  let chars = s.to_array()
  match q16_parse_nonneg_int_at(chars, 0) {
    None => false
    Some((_, idx)) =>
      if idx == chars.length() {
        true
      } else if chars[idx] == '.' && idx + 1 < chars.length() {
        for j in (idx + 1)..<chars.length() {
          if !q16_is_ascii_digit(chars[j]) {
            return false
          }
        }
        true
      } else {
        false
      }
  }
}

///|
fn q16_is_safe_diag_path_token(s : String, req_suffix : String) -> Bool {
  if s == "" || s.contains(" ") || s.contains("\"") || s.contains("'") {
    return false
  }
  if req_suffix != "" && !s.has_suffix(req_suffix) {
    return false
  }
  true
}

///|
/// Verify `<file>:<line>:<col>` where `<line> >= 1` and `<col> >= 0`.
fn q16_is_loc_triple(
  loc : String,
  req_file_suffix : String,
  allow_input_tag : Bool,
) -> Bool {
  let chars = loc.to_array()
  let mut last_colon = -1
  let mut prev_colon = -1
  for i in 0..<chars.length() {
    if chars[i] == ':' {
      prev_colon = last_colon
      last_colon = i
    }
  }
  if prev_colon <= 0 || last_colon <= prev_colon + 1 || last_colon + 1 >= chars.length() {
    return false
  }
  let file_part = q16_slice_chars(chars, 0, prev_colon)
  let line_part = q16_slice_chars(chars, prev_colon + 1, last_colon)
  let col_part = q16_slice_chars(chars, last_colon + 1, chars.length())
  let file_ok = (allow_input_tag && file_part == "<input>") ||
    q16_is_safe_diag_path_token(file_part, req_file_suffix)
  file_ok &&
  (q16_parse_pos_int_exact(line_part) is Some(_)) &&
  (q16_parse_nonneg_int_exact(col_part) is Some(_))
}

///|
fn q16_match_moon_prove_neg_diag(s : String) -> Bool {
  let after_colon = match q16_strip_prefix(s, "Failed goals:") {
    Some(r) =>
      match q16_strip_prefix(r, " ") {
        Some(r2) => r2
        None => r
      }
    None => return false
  }
  let chars = after_colon.to_array()
  let (failed_n, idx) = match q16_parse_pos_int_at(chars, 0) {
    Some(p) => p
    None => return false
  }
  let tail = q16_slice_chars(chars, idx, chars.length())
  if tail == "" {
    return true
  }
  match q16_strip_prefix(tail, "/") {
    Some(m_str) =>
      match q16_parse_pos_int_exact(m_str) {
        Some(m) => return m >= failed_n
        None => return false
      }
    None => ()
  }
  match q16_strip_prefix(tail, " (of ") {
    Some(m_rest) =>
      match q16_strip_suffix(m_rest, ")") {
        Some(m_str) =>
          match q16_parse_pos_int_exact(m_str) {
            Some(m) => return m >= failed_n
            None => return false
          }
        None => return false
      }
    None => ()
  }
  match q16_strip_prefix(tail, " (") {
    Some(info_rest) =>
      match q16_strip_suffix(info_rest, ")") {
        Some(info) =>
          return info != "" && !info.contains("(") && !info.contains(")")
        None => return false
      }
    None => false
  }
}

///|
fn q16_match_quint_neg_diag(s : String) -> Bool {
  let tail = match q16_strip_prefix(s, "[violation] Found an issue") {
    Some(r) => r
    None => return false
  }
  if tail == "" || tail == "." {
    return true
  }
  let body = match q16_strip_prefix(tail, " (") {
    Some(after_lp) =>
      match q16_strip_suffix(after_lp, ").") {
        Some(inner) => inner
        None =>
          match q16_strip_suffix(after_lp, ")") {
            Some(inner) => inner
            None => return false
          }
      }
    None => return false
  }
  match body.split_once(" at ") {
    Some((dur_v, rate_v)) => {
      let dur = dur_v.to_owned()
      let rate = rate_v.to_owned()
      let dur_ok = match q16_strip_suffix(dur, "ms") {
        Some(num) => q16_is_decimal_number_exact(num)
        None =>
          match q16_strip_suffix(dur, "s") {
            Some(num) => q16_is_decimal_number_exact(num)
            None => false
          }
      }
      let rate_ok = match q16_strip_suffix(rate, " traces/second") {
        Some(num) => q16_is_decimal_number_exact(num)
        None => false
      }
      dur_ok && rate_ok
    }
    None => false
  }
}

///|
fn q16_match_lean4_neg_diag(s : String) -> Bool {
  // Shape B1: exact MARS_AUDIT sorryAx lines
  if s == "MARS_AUDIT: forbidden sorryAx" ||
    s == "MARS_AUDIT: forbidden axiom 'sorryAx'" ||
    s == "MARS_AUDIT: forbidden axiom sorryAx" {
    return true
  }
  // Shape B2: declaration '<ident>' depends on forbidden axiom 'sorryAx'
  match q16_strip_prefix(s, "declaration ") {
    Some(after_decl) => {
      let (decl_part, ok_tail) = match
        q16_strip_suffix(after_decl, " depends on forbidden axiom 'sorryAx'") {
        Some(d) => (d, true)
        None =>
          match
            q16_strip_suffix(after_decl, " depends on forbidden axiom sorryAx") {
            Some(d) => (d, true)
            None => ("", false)
          }
      }
      if ok_tail {
        let stripped = match q16_strip_prefix(decl_part, "'") {
          Some(r) =>
            match q16_strip_suffix(r, "'") {
              Some(inner) => inner
              None => ""
            }
          None => decl_part
        }
        return stripped != "" &&
          !stripped.contains(" ") &&
          !stripped.contains("'")
      }
      return false
    }
    None => ()
  }
  // Shape A: [<file>.lean:<line>:<col>: ]error: MARS <ROW>: forbidden [axiom ]sorryAx[...]
  let err_tail = match q16_strip_prefix(s, "error: MARS ") {
    Some(r) => r
    None =>
      match s.split_once(": error: MARS ") {
        Some((loc_v, rest_v)) => {
          if !q16_is_loc_triple(loc_v.to_owned(), ".lean", false) {
            return false
          }
          rest_v.to_owned()
        }
        None => return false
      }
  }
  match err_tail.split_once(": ") {
    Some((row_v, msg_v)) => {
      let row = row_v.to_owned()
      let msg = msg_v.to_owned()
      q16_is_ident_or_hyphen_token(row) &&
      (
        msg == "forbidden sorryAx" ||
        msg == "forbidden axiom sorryAx" ||
        msg ==
        "forbidden axiom sorryAx (only [propext, Classical.choice, Quot.sound] permitted)"
      )
    }
    None => false
  }
}

///|
fn q16_match_mars_neg_diag(s : String) -> Bool {
  let err_tail = match q16_strip_prefix(s, "error[MARS-E091]: ") {
    Some(r) => r
    None =>
      match s.split_once(": error[MARS-E091]: ") {
        Some((loc_v, rest_v)) => {
          if !q16_is_loc_triple(loc_v.to_owned(), ".mars", true) {
            return false
          }
          rest_v.to_owned()
        }
        None => return false
      }
  }
  let body = match q16_strip_prefix(err_tail, "Q14-19: ") {
    Some(r) => r
    None => err_tail
  }
  match q16_strip_prefix(body, "obligation ledger '") {
    Some(r) =>
      match
        q16_strip_suffix(
          r,
          "' must import a versioned TrustCatalog by name and sha256 digest",
        ) {
        Some(name) => return q16_is_ident_or_hyphen_token(name)
        None => ()
      }
    None => ()
  }
  match q16_strip_prefix(body, "imported TrustCatalog '") {
    Some(r) =>
      match
        q16_strip_suffix(
          r,
          "' must declare both a non-empty catalog name and version",
        ) {
        Some(name) => return q16_is_ident_or_hyphen_token(name)
        None => ()
      }
    None => ()
  }
  match q16_strip_prefix(body, "TrustCatalog '") {
    Some(r) =>
      match r.split_once("' sha256 digest mismatch (pinned='") {
        Some((name_v, digests_v)) => {
          if !q16_is_ident_or_hyphen_token(name_v.to_owned()) {
            return false
          }
          match q16_strip_suffix(digests_v.to_owned(), "')") {
            Some(inner) =>
              match inner.split_once("', actual='") {
                Some((p_v, a_v)) =>
                  return q16_is_hex64(p_v.to_owned()) &&
                    q16_is_hex64(a_v.to_owned())
                None =>
                  match inner.split_once("', resolved='") {
                    Some((p_v, a_v)) =>
                      return q16_is_hex64(p_v.to_owned()) &&
                        q16_is_hex64(a_v.to_owned())
                    None => ()
                  }
              }
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }
  false
}

///|
fn q16_match_drwatt_neg_diag(s : String) -> Bool {
  let body = match q16_strip_prefix(s, "Reason: ") {
    Some(r) => r
    None => s
  }
  let req_id = match
    q16_strip_suffix(body, ": statement must match a supported EARS sentence") {
    Some(r) => r
    None => return false
  }
  let chars = req_id.to_array()
  if chars.is_empty() || !q16_is_ascii_alpha(chars[0]) {
    return false
  }
  let mut has_digit = false
  for ch in chars {
    if q16_is_ascii_digit(ch) {
      has_digit = true
    } else if !q16_is_ascii_alpha(ch) && ch != '-' && ch != '_' {
      return false
    }
  }
  has_digit
}

///|
fn q16_match_openspec_neg_diag(s : String) -> Bool {
  let after_cross = match q16_strip_prefix(s, "\u2717 ") {
    Some(r) => r
    None => s
  }
  let after_tag = match q16_strip_prefix(after_cross, "[ERROR] ") {
    Some(r) => r
    None => return false
  }
  let mid = match
    q16_strip_suffix(after_tag, " must include at least one scenario") {
    Some(r) => r
    None => return false
  }
  match mid.split_once(": ") {
    Some((spec_path_v, req_v)) => {
      let spec_path = spec_path_v.to_owned()
      let req = req_v.to_owned()
      if !q16_is_safe_diag_path_token(spec_path, ".md") {
        return false
      }
      let after_kind = match q16_strip_prefix(req, "ADDED \"") {
        Some(r) => Some(r)
        None =>
          match q16_strip_prefix(req, "MODIFIED \"") {
            Some(r) => Some(r)
            None =>
              match q16_strip_prefix(req, "RENAMED \"") {
                Some(r) => Some(r)
                None => q16_strip_prefix(req, "Requirement \"")
              }
          }
      }
      match after_kind {
        Some(title_q) =>
          match q16_strip_suffix(title_q, "\"") {
            Some(title) => title != "" && !title.contains("\"")
            None => false
          }
        None => false
      }
    }
    None => false
  }
}

///|
fn q16_match_z3_neg_diag(s : String) -> Bool {
  let mid = match q16_strip_prefix(s, "(error \"line ") {
    Some(r) =>
      match q16_strip_suffix(r, ": check annotation that says unsat\")") {
        Some(m) => m
        None => return false
      }
    None => return false
  }
  match mid.split_once(" column ") {
    Some((line_v, col_v)) =>
      (q16_parse_pos_int_exact(line_v.to_owned()) is Some(_)) &&
      (q16_parse_nonneg_int_exact(col_v.to_owned()) is Some(_))
    None => false
  }
}

///|
fn q16_match_cvc5_neg_diag(s : String) -> Bool {
  s == "(error \"Expected result unsat but got sat\")"
}

///|
fn q16_match_bitwuzla_neg_diag(s : String) -> Bool {
  let after_tag = match q16_strip_prefix(s, "[error] ") {
    Some(r) => r
    None => return false
  }
  let loc = match q16_strip_suffix(after_tag, ": 'sat' but status is 'unsat'") {
    Some(l) => l
    None =>
      match
        q16_strip_suffix(after_tag, ": result is 'sat' but status is 'unsat'") {
        Some(l) => l
        None => return false
      }
  }
  q16_is_loc_triple(loc, ".smt2", false)
}

///|
fn q16_match_cbmc_neg_diag(s : String) -> Bool {
  if s == "VERIFICATION FAILED" {
    return true
  }
  let left = match q16_strip_suffix(s, " | VERIFICATION FAILED") {
    Some(l) => l
    None => return false
  }
  let after_stars = match q16_strip_prefix(left, "** ") {
    Some(r) => r
    None => return false
  }
  let chars = after_stars.to_array()
  let (k_failed, idx1) = match q16_parse_pos_int_at(chars, 0) {
    Some(p) => p
    None => return false
  }
  let rest1 = q16_slice_chars(chars, idx1, chars.length())
  let after_of = match q16_strip_prefix(rest1, " of ") {
    Some(r) => r
    None => return false
  }
  let chars2 = after_of.to_array()
  let (n_total, idx2) = match q16_parse_pos_int_at(chars2, 0) {
    Some(p) => p
    None => return false
  }
  if n_total < k_failed {
    return false
  }
  let rest2 = q16_slice_chars(chars2, idx2, chars2.length())
  let after_failed = match q16_strip_prefix(rest2, " failed") {
    Some(r) => r
    None => return false
  }
  if after_failed == "" {
    return true
  }
  match q16_strip_prefix(after_failed, " (") {
    Some(iter_rest) =>
      match q16_strip_suffix(iter_rest, " iterations)") {
        Some(num) => q16_parse_pos_int_exact(num) is Some(_)
        None =>
          match q16_strip_suffix(iter_rest, " iteration)") {
            Some(num) => q16_parse_pos_int_exact(num) is Some(_)
            None => false
          }
      }
    None => false
  }
}

///|
/// Complete normalized per-fault structural diagnostic validator (`W4-08` fu2).
/// Zero bare substring matching; every installed tool's negative diagnostic
/// must conform to the exact checker-owned grammar with structured counts
/// (`N >= 1`, `K >= 1`, `N >= K`).
fn q16_diagnostic_matches_fault(
  tool_id : String,
  fault_id : String,
  raw_diag : String,
) -> Bool {
  let norm = match q16_normalize_diag_line(raw_diag) {
    Some(s) => s
    None => return false
  }
  match (tool_id, fault_id) {
    ("moon-prove", "Q16-NEG-MOON-PROVE") => q16_match_moon_prove_neg_diag(norm)
    ("quint", "Q16-NEG-QUINT") => q16_match_quint_neg_diag(norm)
    ("lean4", "Q16-NEG-LEAN4") => q16_match_lean4_neg_diag(norm)
    ("mars", "Q16-NEG-MARS") => q16_match_mars_neg_diag(norm)
    ("drwatt", "Q16-NEG-DRWATT") => q16_match_drwatt_neg_diag(norm)
    ("openspec", "Q16-NEG-OPENSPEC") => q16_match_openspec_neg_diag(norm)
    ("z3", "Q16-NEG-Z3") => q16_match_z3_neg_diag(norm)
    ("cvc5", "Q16-NEG-CVC5") => q16_match_cvc5_neg_diag(norm)
    ("bitwuzla", "Q16-NEG-BITWUZLA") => q16_match_bitwuzla_neg_diag(norm)
    ("cbmc", "Q16-NEG-CBMC") => q16_match_cbmc_neg_diag(norm)
    _ => false
  }
}

///|
fn q16_is_version_or_help_arg(raw : String) -> Bool {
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
fn q16_validate_command_for_tool(
  tool_id : String,
  tool_field : String,
  command : Array[String],
  target_path : String,
) -> (Bool, String) {
  if command.length() < 2 {
    return (
      false,
      "Q16[nominal-or-missing-command]: tool '" +
      tool_id +
      "' command must include executable and arguments",
    )
  }
  for arg in command {
    let t = arg.trim().to_owned()
    if t == "" || t == "--qa" || q16_is_version_or_help_arg(t) {
      return (
        false,
        "Q16[nominal-or-missing-command]: tool '" +
        tool_id +
        "' command contains empty, nominal '--qa', or version/help-only argument '" +
        t +
        "'",
      )
    }
  }
  let allowed = q16_allowed_executables(tool_id)
  let exe = q16_path_basename(command[0])
  if !allowed.contains(exe) {
    return (
      false,
      "Q16[swapped-control-case]: tool '" +
      tool_id +
      "' executable '" +
      exe +
      "' is not an allowed executable for '" +
      tool_id +
      "'",
    )
  }
  let prov_tool = q16_path_basename(tool_field)
  if prov_tool != tool_id && !allowed.contains(prov_tool) {
    return (
      false,
      "Q16[swapped-control-case]: tool '" +
      tool_id +
      "' provenance.tool '" +
      tool_field +
      "' does not match '" +
      tool_id +
      "'",
    )
  }
  if tool_id == "moon-prove" && exe == "moon" && command[1].trim().to_owned() != "prove" {
    return (
      false,
      "Q16[nominal-or-missing-command]: tool 'moon-prove' command using 'moon' must invoke 'prove' subcommand",
    )
  }
  let tp = target_path.trim().to_owned()
  if tp != "" {
    let mut mentions_target = false
    for idx in 1..<command.length() {
      let a = command[idx].trim().to_owned()
      if a == tp || tp.has_prefix(a + "/") || a.has_suffix("/" + tp) {
        mentions_target = true
      }
    }
    if !mentions_target {
      return (
        false,
        "Q16[nominal-or-missing-command]: tool '" +
        tool_id +
        "' command does not reference measured target_path '" +
        tp +
        "'",
      )
    }
  }
  (true, "")
}

///|
#derive(Eq, Debug)
pub(all) struct Q16ReceiptSubmission {
  tool_id : String
  control_kind : String
  receipt_bytes : Bytes
  expected_envelope_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct Q16UninstalledToolClaim {
  tool_id : String
  owner_gate : String
  claimed_status : String
  claimed_installed : Bool
  claimed_release_credit : Bool
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct Q16ToolControlOutcome {
  tool_id : String
  positive_ok : Bool
  negative_ok : Bool
  tree_match : Bool
  clean_tree : Bool
  envelope_ok : Bool
  control_code : Int
  positive_verdict : String
  negative_verdict : String
  positive_receipt_sha256 : String
  negative_receipt_sha256 : String
  reasons : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct Q16UninstalledDisclosure {
  tool_id : String
  owner_gate : String
  status : String
  release_credit : Bool
  policy_ok : Bool
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct Q16FormalQaReport {
  ok : Bool
  verdict_code : Int
  verdict : EvidenceVerdict
  expected_tree_oid : String
  expected_dirty_count : Int
  installed_required_count : Int
  installed_verified_count : Int
  missing_tools : Array[String]
  failed_tools : Array[String]
  tool_outcomes : Array[Q16ToolControlOutcome]
  uninstalled_disclosures : Array[Q16UninstalledDisclosure]
  uninstalled_falsely_credited : Int
  ci_oracle_ran : Bool
  ci_planted_faults : CiPlantedFaultReport?
  ci_forged_honest : CiForgedHonestReport?
  ci_cached_vs_fresh : CiCachedVsFreshReport?
  ci_matrix_ok : Bool
  forged_vs_honest_ok : Bool
  cached_vs_fresh_ok : Bool
  reasons : Array[String]
}

///|
fn q16_push_unique(dst : Array[String], item : String) -> Unit {
  if !dst.contains(item) {
    dst.push(item)
  }
}

///|
fn q16_normalize_sha256(raw : String) -> String {
  @ev.extract_sha256_hex(raw.trim().to_owned()).to_lower()
}

///|
fn q16_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtString(s) => return Some(s)
        @ev.ExtBool(b) => return Some(if b { "true" } else { "false" })
        @ev.ExtInt(n) => return Some(n.to_string())
        @ev.ExtStringArray(xs) => return Some(xs.join(","))
      }
    }
  }
  None
}

///|
fn q16_is_required_installed_tool(tool_id : String) -> Bool {
  q16_required_installed_tools().contains(tool_id)
}

///|
fn q16_is_negative_fault_caught_verdict(res : @ev.EvidenceStatus) -> Bool {
  match res {
    @ev.Failed | @ev.Disproved | @ev.Counterexample => true
    _ => false
  }
}

///|
fn q16_is_positive_passing_verdict(res : @ev.EvidenceStatus) -> Bool {
  match res {
    @ev.Passed | @ev.Proved => true
    _ => false
  }
}

///|
/// Parse untrusted QA manifest JSON (`silverfire-formal-qa-manifest/1`) strictly
/// for uninstalled tool disclosures and smuggled non-installed tool entries.
/// NEVER extracts or trusts expected envelope digests, trusted issuers, or
/// authoritative git tree OIDs from the manifest.
pub fn parse_q16_uninstalled_claims_from_manifest_json(
  raw : String,
) -> Result[Array[Q16UninstalledToolClaim], String] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("Q16[invalid-manifest-json]: " + e.to_string())
  }
  let obj = match j {
    Object(m) => m
    _ => return Err("Q16[invalid-manifest-json]: root must be a JSON object")
  }
  match obj.get("schema") {
    Some(String(s)) =>
      if s != Q16_FORMAL_QA_MANIFEST_SCHEMA {
        return Err(
          "Q16[invalid-manifest-schema]: expected '" +
          Q16_FORMAL_QA_MANIFEST_SCHEMA +
          "', got '" +
          s +
          "'",
        )
      }
    _ => return Err("Q16[invalid-manifest-schema]: missing string field 'schema'")
  }
  let out : Array[Q16UninstalledToolClaim] = []
  match obj.get("uninstalled_disclosures") {
    None => ()
    Some(Array(items)) =>
      for item in items {
        let row = match item {
          Object(m) => m
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: uninstalled_disclosures elements must be objects",
            )
        }
        let tool_id = match row.get("tool_id") {
          Some(String(s)) => s.trim().to_owned()
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: uninstalled_disclosures entry missing 'tool_id'",
            )
        }
        let owner_gate = match row.get("owner_gate") {
          Some(String(s)) => s.trim().to_owned()
          _ => "T-OWN-02"
        }
        let claimed_status = match row.get("status") {
          Some(String(s)) => s.trim().to_owned()
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: uninstalled_disclosures entry '" +
              tool_id +
              "' missing 'status'",
            )
        }
        let claimed_release_credit = match row.get("release_credit") {
          Some(True) => true
          Some(False) => false
          None => false
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: uninstalled_disclosures entry '" +
              tool_id +
              "' has non-bool 'release_credit'",
            )
        }
        let claimed_installed = match row.get("claimed_installed") {
          Some(True) => true
          Some(False) => false
          None =>
            match row.get("installed") {
              Some(True) => true
              Some(False) => false
              None => false
              _ =>
                return Err(
                  "Q16[invalid-manifest-json]: entry '" +
                  tool_id +
                  "' has non-bool 'installed'",
                )
            }
          _ =>
            return Err(
              "Q16[invalid-manifest-json]: entry '" +
              tool_id +
              "' has non-bool 'claimed_installed'",
            )
        }
        let reason = match row.get("reason") {
          Some(String(s)) => s.trim().to_owned()
          _ => ""
        }
        out.push({
          tool_id,
          owner_gate,
          claimed_status,
          claimed_installed,
          claimed_release_credit,
          reason,
        })
      }
    Some(_) =>
      return Err(
        "Q16[invalid-manifest-json]: 'uninstalled_disclosures' must be an array",
      )
  }
  // Defense-in-depth: if an untrusted manifest smuggles an uninstalled tool inside
  // `installed_tool_controls`, convert it into a positive uninstalled claim so the
  // kernel policy rejects it fail-closed (`Q16[uninstalled-tool-credit-rejected]`).
  match obj.get("installed_tool_controls") {
    None => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(m) =>
            match m.get("tool_id") {
              Some(String(raw_tool)) => {
                let tid = raw_tool.trim().to_owned()
                if tid != "" && !q16_is_required_installed_tool(tid) {
                  let obs = match m.get("observed_verdict") {
                    Some(String(v)) => v.trim().to_owned()
                    _ => "passed"
                  }
                  out.push({
                    tool_id: tid,
                    owner_gate: "T-OWN-02",
                    claimed_status: obs,
                    claimed_installed: true,
                    claimed_release_credit: true,
                    reason: "smuggled inside installed_tool_controls",
                  })
                }
              }
              _ => ()
            }
          _ => ()
        }
      }
    Some(_) =>
      return Err(
        "Q16[invalid-manifest-json]: 'installed_tool_controls' must be an array",
      )
  }
  Ok(out)
}

///|
priv struct Q16SingleControlEval {
  admissible : Bool
  tree_match : Bool
  clean_tree : Bool
  envelope_ok : Bool
  verdict_str : String
  receipt_sha256 : String
  reasons : Array[String]
}

///|
fn q16_verify_single_control_submission(
  tool_id : String,
  expected_polarity : String,
  sub : Q16ReceiptSubmission,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
  expected_tree_oid : String,
  expected_dirty_count : Int,
  expected_toolchain_digest : String,
  expected_tree_valid : Bool,
  expected_tc_valid : Bool,
) -> Q16SingleControlEval {
  let reasons : Array[String] = []
  let env_sha = q16_normalize_sha256(sub.expected_envelope_sha256)
  if !@ev.is_raw_sha256_hex(env_sha) {
    reasons.push(
      "Q16[missing-expected-envelope]: tool '" +
      tool_id +
      "' " +
      expected_polarity +
      " control missing valid out-of-band 64-hex expected_envelope_sha256",
    )
    return {
      admissible: false,
      tree_match: false,
      clean_tree: false,
      envelope_ok: false,
      verdict_str: "failed",
      receipt_sha256: "",
      reasons,
    }
  }
  if sub.receipt_bytes.length() == 0 {
    reasons.push(
      "Q16[receipt-verification-failed]: tool '" +
      tool_id +
      "' " +
      expected_polarity +
      " control has empty receipt bytes",
    )
    return {
      admissible: false,
      tree_match: false,
      clean_tree: false,
      envelope_ok: false,
      verdict_str: "failed",
      receipt_sha256: "",
      reasons,
    }
  }
  match
    gate_verifier.ingest_receipt_bytes(
      sub.receipt_bytes,
      attachment_store~,
      expected_envelope_sha256=env_sha,
      read_store~,
    ) {
    Err(e) => {
      reasons.push(
        "Q16[receipt-verification-failed]: tool '" +
        tool_id +
        "' " +
        expected_polarity +
        " control rejected by GateVerifier: " +
        @debug.to_string(e),
      )
      {
        admissible: false,
        tree_match: false,
        clean_tree: false,
        envelope_ok: false,
        verdict_str: "failed",
        receipt_sha256: "",
        reasons,
      }
    }
    Ok(vr) => {
      let r = vr.receipt()
      let verified_by_gate = r.kind() != @ev.RunOpen
      if !verified_by_gate {
        reasons.push(
          "Q16[invalid-receipt-kind]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " control cannot use a RunOpen receipt",
        )
      }
      let backend_match = r.backend() == tool_id
      if !backend_match {
        reasons.push(
          "Q16[tool-backend-mismatch]: expected backend '" +
          tool_id +
          "', got '" +
          r.backend() +
          "'",
        )
      }
      let polarity_ext = match q16_ext_string(r, "x-qa.control_kind") {
        Some(s) => s.trim().to_lower().to_owned()
        None => ""
      }
      let polarity_match = polarity_ext == expected_polarity
      if !polarity_match {
        reasons.push(
          "Q16[control-polarity-mismatch]: tool '" +
          tool_id +
          "' expected x-qa.control_kind='" +
          expected_polarity +
          "', got '" +
          polarity_ext +
          "'",
        )
      }
      let tree_match = expected_tree_valid &&
        @ev.is_valid_nonzero_tree_sha(r.tree()) &&
        r.tree() == expected_tree_oid
      if !tree_match {
        reasons.push(
          "Q16[tree-mismatch]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " receipt tree '" +
          r.tree() +
          "' does not match expected live tree '" +
          expected_tree_oid +
          "'",
        )
      }
      let clean_tree = expected_dirty_count == 0 && r.dirty_count() == 0
      if !clean_tree {
        reasons.push(
          "Q16[dirty-tree-rejected]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " receipt dirty_count=" +
          r.dirty_count().to_string() +
          " (expected_dirty_count=" +
          expected_dirty_count.to_string() +
          ", requires 0)",
        )
      }
      let toolchain_match = expected_tc_valid &&
        r.toolchain_digest() == expected_toolchain_digest
      if !toolchain_match {
        reasons.push(
          "Q16[toolchain-digest-mismatch]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " receipt toolchain_digest '" +
          r.toolchain_digest() +
          "' does not match expected '" +
          expected_toolchain_digest +
          "'",
        )
      }
      // W4-08: require non-empty hashed reads bound to x-qa.target_path
      let target_path = match q16_ext_string(r, "x-qa.target_path") {
        Some(s) => s.trim().to_owned()
        None => ""
      }
      let mut reads_ok = r.reads().length() > 0 && target_path != ""
      let mut target_in_reads = false
      for rd in r.reads() {
        let rp = rd.path.trim().to_owned()
        if rp == "" || !q16_is_nonzero_sha256_hex(rd.sha256) {
          reads_ok = false
        } else if rp == target_path {
          target_in_reads = true
        }
      }
      if !reads_ok || !target_in_reads {
        reads_ok = false
        reasons.push(
          "Q16[empty-control-reads]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " control must bind non-empty hashed reads including x-qa.target_path '" +
          target_path +
          "'",
        )
      }
      // W4-08: require valid non-zero 64-hex checker_digest
      let checker_digest_ok = q16_is_nonzero_sha256_hex(r.checker_digest())
      if !checker_digest_ok {
        reasons.push(
          "Q16[missing-checker-digest]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " control missing valid non-zero 64-hex checker_digest",
        )
      }
      // W4-08: require exact row and tool-specific method_name (prevent case swapping)
      let expected_row = q16_expected_control_row(tool_id, expected_polarity)
      let expected_method = q16_expected_control_method(
        tool_id, expected_polarity,
      )
      let mut case_binding_ok = true
      if r.row() != expected_row {
        case_binding_ok = false
        reasons.push(
          "Q16[swapped-control-case]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " control row '" +
          r.row() +
          "' != expected '" +
          expected_row +
          "'",
        )
      }
      if r.method_name() != expected_method {
        case_binding_ok = false
        reasons.push(
          "Q16[swapped-control-case]: tool '" +
          tool_id +
          "' " +
          expected_polarity +
          " control method '" +
          r.method_name() +
          "' != expected '" +
          expected_method +
          "'",
        )
      }
      // W4-08: require real executable and non-nominal command referencing target_path
      let (command_ok, cmd_err) = q16_validate_command_for_tool(
        tool_id,
        r.provenance().tool,
        r.provenance().command,
        target_path,
      )
      if !command_ok {
        reasons.push(cmd_err)
      }
      let verdict_ok = if expected_polarity == "positive" {
        let mut ok_v = q16_is_positive_passing_verdict(r.result()) &&
          r.provenance().exit_code == 0
        if !ok_v {
          reasons.push(
            "Q16[positive-control-not-passing]: tool '" +
            tool_id +
            "' positive control verdict='" +
            r.result().to_wire_string() +
            "' exit_code=" +
            r.provenance().exit_code.to_string(),
          )
        }
        match q16_ext_string(r, "x-qa.fault-id") {
          Some(fid) =>
            if fid.trim().to_owned() != "" {
              ok_v = false
              reasons.push(
                "Q16[swapped-control-case]: tool '" +
                tool_id +
                "' positive control must not carry negative fault-id '" +
                fid +
                "'",
              )
            }
          None => ()
        }
        match q16_ext_string(r, "x-qa.expected-exit-code") {
          Some(raw_ec) =>
            match q16_parse_int_strict(raw_ec) {
              Some(0) => ()
              _ => {
                ok_v = false
                reasons.push(
                  "Q16[positive-control-not-passing]: tool '" +
                  tool_id +
                  "' positive control x-qa.expected-exit-code must be 0",
                )
              }
            }
          None => ()
        }
        ok_v
      } else {
        let allowed_verdicts = q16_allowed_negative_verdicts(tool_id)
        let obs_verdict_str = r.result().to_wire_string()
        let mut ok_v = q16_is_negative_fault_caught_verdict(r.result()) &&
          allowed_verdicts.contains(obs_verdict_str)
        if !ok_v {
          reasons.push(
            "Q16[negative-control-not-caught]: tool '" +
            tool_id +
            "' negative control verdict='" +
            obs_verdict_str +
            "' is not in checker-authorized verdicts [" +
            allowed_verdicts.join(", ") +
            "]",
          )
        }
        // Require registered tool-specific x-qa.fault-id
        let expected_fault_id = q16_expected_negative_fault_id(tool_id)
        let observed_fault_id = match q16_ext_string(r, "x-qa.fault-id") {
          Some(s) => s.trim().to_owned()
          None => ""
        }
        if expected_fault_id == "" || observed_fault_id != expected_fault_id {
          ok_v = false
          reasons.push(
            "Q16[swapped-control-case]: tool '" +
            tool_id +
            "' negative control x-qa.fault-id '" +
            observed_fault_id +
            "' != registered '" +
            expected_fault_id +
            "'",
          )
        }
        // W4-08 r3: Checker-owned non-zero exit code policy (NEVER trust self-supplied exit code alone!)
        let allowed_exits = q16_allowed_negative_exit_codes(tool_id)
        let obs_ec = r.provenance().exit_code
        let expected_exit = match q16_ext_string(r, "x-qa.expected-exit-code") {
          Some(s) => q16_parse_int_strict(s)
          None => None
        }
        if obs_ec == 0 || !allowed_exits.contains(obs_ec) {
          ok_v = false
          reasons.push(
            "Q16[negative-control-exit-mismatch]: tool '" +
            tool_id +
            "' negative control exit_code=" +
            obs_ec.to_string() +
            " is not in checker-authorized exit codes",
          )
        }
        match expected_exit {
          Some(exp_ec) =>
            if exp_ec == 0 ||
              !allowed_exits.contains(exp_ec) ||
              obs_ec != exp_ec {
              ok_v = false
              reasons.push(
                "Q16[negative-control-exit-mismatch]: tool '" +
                tool_id +
                "' negative control exit_code=" +
                obs_ec.to_string() +
                " / x-qa.expected-exit-code=" +
                exp_ec.to_string() +
                " violates checker-authorized exit codes",
              )
            }
          None => {
            ok_v = false
            reasons.push(
              "Q16[negative-control-exit-mismatch]: tool '" +
              tool_id +
              "' negative control missing integer x-qa.expected-exit-code",
            )
          }
        }
        // W4-08 fu3: Complete normalized per-fault diagnostic parsers on BOTH expected
        // and observed with strict normalized equality (zero substring matching).
        let exp_diag = match q16_ext_string(r, "x-qa.expected-diagnostic") {
          Some(s) => s
          None => ""
        }
        let obs_diag = match q16_ext_string(r, "x-qa.observed-diagnostic") {
          Some(s) => s
          None => ""
        }
        let diag_ok = match
          (
            q16_normalize_diag_line(exp_diag),
            q16_normalize_diag_line(obs_diag),
          ) {
          (Some(exp_norm), Some(obs_norm)) =>
            !q16_is_generic_or_incidental_diagnostic(exp_norm) &&
            !q16_is_generic_or_incidental_diagnostic(obs_norm) &&
            q16_diagnostic_matches_fault(tool_id, observed_fault_id, exp_norm) &&
            q16_diagnostic_matches_fault(tool_id, observed_fault_id, obs_norm) &&
            obs_norm == exp_norm
          _ => false
        }
        if !diag_ok {
          ok_v = false
          reasons.push(
            "Q16[negative-control-diagnostic-mismatch]: tool '" +
            tool_id +
            "' negative control observed diagnostic '" +
            obs_diag.trim().to_owned() +
            "' / expected diagnostic '" +
            exp_diag.trim().to_owned() +
            "' does not satisfy complete normalized fault parser for '" +
            tool_id +
            "'",
          )
        }
        match q16_ext_string(r, "x-qa.expected-verdict") {
          Some(ev_str) => {
            let norm = ev_str.trim().to_lower().to_owned()
            if norm != obs_verdict_str || !allowed_verdicts.contains(norm) {
              ok_v = false
              reasons.push(
                "Q16[negative-control-diagnostic-mismatch]: tool '" +
                tool_id +
                "' negative control verdict '" +
                obs_verdict_str +
                "' / x-qa.expected-verdict '" +
                norm +
                "' is not checker-authorized",
              )
            }
          }
          None => ()
        }
        ok_v
      }
      let semantic_ok = verdict_ok &&
        reads_ok &&
        checker_digest_ok &&
        case_binding_ok &&
        command_ok
      let admissible = @proofs.q16_control_receipt_admissible(
        verified_by_gate, backend_match, polarity_match, tree_match, clean_tree,
        toolchain_match, semantic_ok,
      )
      {
        admissible,
        tree_match,
        clean_tree,
        envelope_ok: true,
        verdict_str: r.result().to_wire_string(),
        receipt_sha256: r.receipt_sha256(),
        reasons,
      }
    }
  }
}

///|
/// Evaluate the complete Silverfire v1.0.0 T16 Cross-Tool 10-Tool Formal QA Suite.
/// Directly governed by `@proofs.q16_control_receipt_admissible`,
/// `@proofs.q16_tool_control_ok`, `@proofs.q16_uninstalled_tool_policy`,
/// `@proofs.q16_installed_coverage_complete`, and `@proofs.q16_suite_verdict_code`.
pub fn evaluate_q16_formal_qa_suite(
  submissions : Array[Q16ReceiptSubmission],
  uninstalled_claims : Array[Q16UninstalledToolClaim],
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  expected_tree_oid~ : String,
  expected_dirty_count~ : Int,
  expected_toolchain_digest~ : String,
  read_store? : @ev.ReadStore? = None,
  run_ci_oracle? : Bool = true,
) -> Q16FormalQaReport {
  let reasons : Array[String] = []
  let required_tools = q16_required_installed_tools()
  let expected_tree_valid = @ev.is_valid_nonzero_tree_sha(expected_tree_oid)
  let expected_tc_valid = t08_is_valid_toolchain_digest(
    expected_toolchain_digest,
  )
  let mut structural_violations = 0
  let mut uninstalled_falsely_credited = 0

  if !expected_tree_valid {
    structural_violations = structural_violations + 1
    q16_push_unique(
      reasons,
      "Q16[invalid-expected-tree]: out-of-band expected_tree_oid '" +
      expected_tree_oid +
      "' is malformed or all-zero",
    )
  }
  if expected_dirty_count != 0 {
    structural_violations = structural_violations + 1
    q16_push_unique(
      reasons,
      "Q16[dirty-tree-rejected]: live workspace expected_dirty_count=" +
      expected_dirty_count.to_string() +
      " (requires 0)",
    )
  }
  if !expected_tc_valid {
    structural_violations = structural_violations + 1
    q16_push_unique(
      reasons,
      "Q16[invalid-toolchain-digest]: out-of-band expected_toolchain_digest '" +
      expected_toolchain_digest +
      "' is malformed",
    )
  }

  // Index submitted receipts by (tool_id, control_kind), rejecting duplicates
  // and any submission targeting an uninstalled tool.
  let pos_map : Map[String, Q16ReceiptSubmission] = Map([])
  let neg_map : Map[String, Q16ReceiptSubmission] = Map([])
  for sub in submissions {
    let tid = sub.tool_id.trim().to_owned()
    let kind = sub.control_kind.trim().to_lower().to_owned()
    if !q16_is_required_installed_tool(tid) {
      let policy_ok = @proofs.q16_uninstalled_tool_policy(false, true)
      if !policy_ok {
        uninstalled_falsely_credited = uninstalled_falsely_credited + 1
        q16_push_unique(
          reasons,
          "Q16[uninstalled-tool-credit-rejected]: receipt submitted for uninstalled or non-installed tool '" +
          tid +
          "' (zero credit allowed)",
        )
      }
      continue
    }
    if kind == "positive" {
      if pos_map.contains(tid) {
        structural_violations = structural_violations + 1
        q16_push_unique(
          reasons,
          "Q16[duplicate-control-submission]: duplicate positive control for tool '" +
          tid +
          "'",
        )
      } else {
        pos_map[tid] = sub
      }
    } else if kind == "negative" {
      if neg_map.contains(tid) {
        structural_violations = structural_violations + 1
        q16_push_unique(
          reasons,
          "Q16[duplicate-control-submission]: duplicate negative control for tool '" +
          tid +
          "'",
        )
      } else {
        neg_map[tid] = sub
      }
    } else {
      structural_violations = structural_violations + 1
      q16_push_unique(
        reasons,
        "Q16[invalid-control-kind]: tool '" +
        tid +
        "' has invalid control_kind '" +
        sub.control_kind +
        "'",
      )
    }
  }

  let tool_outcomes : Array[Q16ToolControlOutcome] = []
  let missing_tools : Array[String] = []
  let failed_tools : Array[String] = []
  let mut installed_verified_count = 0

  for tool in required_tools {
    let tool_reasons : Array[String] = []
    let pos_eval = match pos_map.get(tool) {
      None => {
        let msg = "Q16[missing-positive-control]: required installed tool '" +
          tool +
          "' missing positive control ReceiptV2"
        tool_reasons.push(msg)
        q16_push_unique(reasons, msg)
        q16_push_unique(missing_tools, tool)
        None
      }
      Some(sub) => {
        let ev = q16_verify_single_control_submission(
          tool, "positive", sub, gate_verifier, attachment_store, read_store, expected_tree_oid,
          expected_dirty_count, expected_toolchain_digest, expected_tree_valid, expected_tc_valid,
        )
        for r in ev.reasons {
          tool_reasons.push(r)
          q16_push_unique(reasons, r)
        }
        Some(ev)
      }
    }
    let neg_eval = match neg_map.get(tool) {
      None => {
        let msg = "Q16[missing-negative-control]: required installed tool '" +
          tool +
          "' missing negative control ReceiptV2"
        tool_reasons.push(msg)
        q16_push_unique(reasons, msg)
        q16_push_unique(missing_tools, tool)
        None
      }
      Some(sub) => {
        let ev = q16_verify_single_control_submission(
          tool, "negative", sub, gate_verifier, attachment_store, read_store, expected_tree_oid,
          expected_dirty_count, expected_toolchain_digest, expected_tree_valid, expected_tc_valid,
        )
        for r in ev.reasons {
          tool_reasons.push(r)
          q16_push_unique(reasons, r)
        }
        Some(ev)
      }
    }
    let pos_passed = match pos_eval {
      Some(e) => e.admissible
      None => false
    }
    let mut neg_caught = match neg_eval {
      Some(e) => e.admissible
      None => false
    }
    let pos_sha = match pos_eval {
      Some(e) => e.receipt_sha256
      None => ""
    }
    let neg_sha = match neg_eval {
      Some(e) => e.receipt_sha256
      None => ""
    }
    if pos_sha != "" && pos_sha == neg_sha {
      neg_caught = false
      let msg = "Q16[duplicate-pos-neg-receipt]: tool '" +
        tool +
        "' replayed identical receipt for positive and negative controls"
      tool_reasons.push(msg)
      q16_push_unique(reasons, msg)
    }
    let tree_match = match (pos_eval, neg_eval) {
      (Some(p), Some(n)) => p.tree_match && n.tree_match
      _ => false
    }
    let clean_tree = match (pos_eval, neg_eval) {
      (Some(p), Some(n)) => p.clean_tree && n.clean_tree
      _ => false
    }
    let envelope_ok = match (pos_eval, neg_eval) {
      (Some(p), Some(n)) => p.envelope_ok && n.envelope_ok
      _ => false
    }
    let control_code = @proofs.q16_tool_control_ok(
      pos_passed, neg_caught, tree_match, clean_tree, envelope_ok,
    )
    if control_code == 1 {
      installed_verified_count = installed_verified_count + 1
    } else if !missing_tools.contains(tool) {
      q16_push_unique(failed_tools, tool)
    }
    tool_outcomes.push({
      tool_id: tool,
      positive_ok: pos_passed,
      negative_ok: neg_caught,
      tree_match,
      clean_tree,
      envelope_ok,
      control_code,
      positive_verdict: match pos_eval {
        Some(e) => e.verdict_str
        None => "missing"
      },
      negative_verdict: match neg_eval {
        Some(e) => e.verdict_str
        None => "missing"
      },
      positive_receipt_sha256: pos_sha,
      negative_receipt_sha256: neg_sha,
      reasons: tool_reasons,
    })
  }

  // Evaluate uninstalled owner-gated tool claims (`T-OWN-02`).
  let uninstalled_disclosures : Array[Q16UninstalledDisclosure] = []
  let seen_uninstalled : Map[String, Bool] = Map([])
  for claim in uninstalled_claims {
    let tid = claim.tool_id.trim().to_owned()
    if tid == "" {
      structural_violations = structural_violations + 1
      q16_push_unique(
        reasons, "Q16[invalid-uninstalled-claim]: empty tool_id in uninstalled claim",
      )
      continue
    }
    if q16_is_required_installed_tool(tid) {
      structural_violations = structural_violations + 1
      q16_push_unique(
        reasons,
        "Q16[installed-tool-marked-uninstalled]: installed required tool '" +
        tid +
        "' cannot be moved into uninstalled_disclosures",
      )
      continue
    }
    let low_status = claim.claimed_status.trim().to_lower().to_owned()
    let claimed_positive = low_status == "passed" ||
      low_status == "proved" ||
      claim.claimed_release_credit ||
      claim.claimed_installed
    let policy_ok = @proofs.q16_uninstalled_tool_policy(false, claimed_positive)
    if !policy_ok {
      uninstalled_falsely_credited = uninstalled_falsely_credited + 1
      q16_push_unique(
        reasons,
        "Q16[uninstalled-tool-credit-rejected]: uninstalled tool '" +
        tid +
        "' (" +
        claim.owner_gate +
        ") claimed status='" +
        claim.claimed_status +
        "' installed=" +
        claim.claimed_installed.to_string() +
        " release_credit=" +
        claim.claimed_release_credit.to_string(),
      )
      seen_uninstalled[tid] = true
      uninstalled_disclosures.push({
        tool_id: tid,
        owner_gate: if claim.owner_gate == "" {
          "T-OWN-02"
        } else {
          claim.owner_gate
        },
        status: "rejected",
        release_credit: false,
        policy_ok: false,
        reason: claim.reason,
      })
      continue
    }
    if seen_uninstalled.contains(tid) {
      structural_violations = structural_violations + 1
      q16_push_unique(
        reasons,
        "Q16[duplicate-uninstalled-claim]: duplicate uninstalled disclosure for '" +
        tid +
        "'",
      )
      continue
    }
    seen_uninstalled[tid] = true
    let canonical_status = if low_status == "needs-run" {
      "NEEDS-RUN"
    } else if low_status == "unknown" {
      "unknown"
    } else if low_status == "unsupported" {
      "unsupported"
    } else {
      structural_violations = structural_violations + 1
      q16_push_unique(
        reasons,
        "Q16[invalid-uninstalled-status]: uninstalled tool '" +
        tid +
        "' has invalid status '" +
        claim.claimed_status +
        "' (expected NEEDS-RUN, unknown, or unsupported)",
      )
      "rejected"
    }
    uninstalled_disclosures.push({
      tool_id: tid,
      owner_gate: if claim.owner_gate == "" {
        "T-OWN-02"
      } else {
        claim.owner_gate
      },
      status: canonical_status,
      release_credit: false,
      policy_ok: canonical_status != "rejected",
      reason: claim.reason,
    })
  }
  for gated in q16_uninstalled_owner_gated_tools() {
    if !seen_uninstalled.contains(gated) {
      let policy_ok = @proofs.q16_uninstalled_tool_policy(false, false)
      uninstalled_disclosures.push({
        tool_id: gated,
        owner_gate: "T-OWN-02",
        status: "NEEDS-RUN",
        release_credit: false,
        policy_ok,
        reason: "Uninstalled owner-gated tool under T-OWN-02; zero release credit",
      })
    }
  }

  // Live integration of Q11-19 (planted-fault matrix), Q11-20 (forged-vs-honest),
  // Q11-21 (cached-vs-fresh oracle), and Q11-22 (unguarded-fault rejection).
  let mut ci_planted_faults : CiPlantedFaultReport? = None
  let mut ci_forged_honest : CiForgedHonestReport? = None
  let mut ci_cached_vs_fresh : CiCachedVsFreshReport? = None
  let mut ci_matrix_ok = false
  let mut forged_vs_honest_ok = false
  let mut cached_vs_fresh_ok = false

  if run_ci_oracle {
    let pf_rep = run_planted_fault_matrix(
      default_q11_planted_fault_matrix(),
      default_q11_expected_tsv(),
      expected_tree_oid,
    )
    ci_planted_faults = Some(pf_rep)
    ci_matrix_ok = pf_rep.ok &&
      pf_rep.fault_count >= 14 &&
      pf_rep.unguarded_count == 0 &&
      pf_rep.escaped_fault_count == 0
    if !ci_matrix_ok {
      for v in pf_rep.violations {
        q16_push_unique(reasons, "Q16[ci-planted-fault-matrix]: " + v)
      }
      if pf_rep.violations.is_empty() {
        q16_push_unique(
          reasons, "Q16[ci-planted-fault-matrix]: Q11-19/Q11-22 matrix failed",
        )
      }
    }

    let fh_rep = run_forged_and_honest_verifier_suite(expected_tree_oid)
    ci_forged_honest = Some(fh_rep)
    forged_vs_honest_ok = fh_rep.ok &&
      fh_rep.honest_count > 0 &&
      fh_rep.forged_count > 0 &&
      fh_rep.honest_rejected_count == 0 &&
      fh_rep.forged_accepted_count == 0
    if !forged_vs_honest_ok {
      for v in fh_rep.violations {
        q16_push_unique(reasons, "Q16[ci-forged-vs-honest]: " + v)
      }
      if fh_rep.violations.is_empty() {
        q16_push_unique(
          reasons, "Q16[ci-forged-vs-honest]: Q11-20 verifier suite failed",
        )
      }
    }

    let cf_rep = run_cached_against_fresh_oracle(expected_tree_oid)
    ci_cached_vs_fresh = Some(cf_rep)
    cached_vs_fresh_ok = cf_rep.ok &&
      cf_rep.divergence_count == 0 &&
      cf_rep.cache_hits > 0 &&
      cf_rep.cache_invalidations > 0
    if !cached_vs_fresh_ok {
      for v in cf_rep.violations {
        q16_push_unique(reasons, "Q16[ci-cached-vs-fresh]: " + v)
      }
      if cf_rep.violations.is_empty() {
        q16_push_unique(
          reasons, "Q16[ci-cached-vs-fresh]: Q11-21 cached-vs-fresh oracle failed",
        )
      }
    }
  } else {
    q16_push_unique(
      reasons,
      "Q16[ci-oracle-not-run]: live Q11-19..22 CI oracle suites must be executed (--run-ci-oracle)",
    )
  }

  let coverage_complete = @proofs.q16_installed_coverage_complete(
    required_tools.length(),
    installed_verified_count,
    missing_tools.length(),
    failed_tools.length(),
  )
  let all_10_installed_ok = coverage_complete &&
    expected_tree_valid &&
    expected_dirty_count == 0 &&
    expected_tc_valid &&
    structural_violations == 0
  let verdict_code = @proofs.q16_suite_verdict_code(
    all_10_installed_ok, ci_matrix_ok, forged_vs_honest_ok, cached_vs_fresh_ok,
    uninstalled_falsely_credited,
  )
  let ok = verdict_code == 0
  {
    ok,
    verdict_code,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    expected_tree_oid,
    expected_dirty_count,
    installed_required_count: required_tools.length(),
    installed_verified_count,
    missing_tools,
    failed_tools,
    tool_outcomes,
    uninstalled_disclosures,
    uninstalled_falsely_credited,
    ci_oracle_ran: run_ci_oracle,
    ci_planted_faults,
    ci_forged_honest,
    ci_cached_vs_fresh,
    ci_matrix_ok,
    forged_vs_honest_ok,
    cached_vs_fresh_ok,
    reasons,
  }
}
