///|
/// Internal subject binding record `(var_name, normalized_type)`.
priv struct SubjectDecl {
  name : String
  ty : String
}

///|
/// Internal `rebinds Parent.old to local "reason"` entry.
priv struct RebindDecl {
  parent_id : String
  parent_var : String
  local_var : String
  reason : String
  span : @syntax.Span
}

///|
/// Internal parsed `THE` clause metadata.
priv struct TheClause {
  verb : String
  object_text : String
  is_prose : Bool
  has_only : Bool
  span : @syntax.Span
}

///|
/// Internal parsed `quint` block metadata for 3-level Veil/Quint scope checks.
priv struct QuintInfo {
  id : String
  main_mod : String
  checks : Array[String]
  has_ir : Bool
  has_proofs : Bool
  has_witness : Bool
  models : Array[(String, String)]
  conjunctions : Array[(String, Array[String], @syntax.Span)]
}

///|
fn mk_diag(
  severity : String,
  code : String,
  message : String,
  span : @syntax.Span,
  block_id : String,
  hint : String,
) -> @syntax.Diagnostic {
  let safe_span : @syntax.Span = {
    file: if span.file == "" {
      "<input>"
    } else {
      span.file
    },
    line: if span.line < 1 {
      1
    } else {
      span.line
    },
    col: if span.col < 1 {
      1
    } else {
      span.col
    },
  }
  { severity, code, message, span: safe_span, block_id, hint, }
}

///|
fn err_diag(
  code : String,
  message : String,
  span : @syntax.Span,
  block_id : String,
  hint : String,
) -> @syntax.Diagnostic {
  mk_diag("error", code, message, span, block_id, hint)
}

///|
fn warn_diag(
  code : String,
  message : String,
  span : @syntax.Span,
  block_id : String,
  hint : String,
) -> @syntax.Diagnostic {
  mk_diag("warning", code, message, span, block_id, hint)
}

///|
fn strip_delims(s : String) -> String {
  let t = s.trim().to_owned()
  if t.length() >= 2 {
    let chars = t.to_array()
    let first = chars[0]
    let last = chars[chars.length() - 1]
    if (first == '`' && last == '`') || (first == '"' && last == '"') {
      let buf = StringBuilder::StringBuilder()
      for i = 1; i < chars.length() - 1; i = i + 1 {
        buf.write_char(chars[i])
      }
      return buf.to_string().trim().to_owned()
    }
  }
  t
}

///|
fn is_quoted_string_tok(s : String) -> Bool {
  let t = s.trim().to_owned()
  let chars = t.to_array()
  chars.length() >= 2 && chars[0] == '"' && chars[chars.length() - 1] == '"'
}

///|
fn normalize_ws(s : String) -> String {
  let chars = s.to_array()
  let buf = StringBuilder::StringBuilder()
  let mut in_ws = false
  for c in chars {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      if !in_ws && !buf.is_empty() {
        buf.write_char(' ')
        in_ws = true
      }
    } else {
      buf.write_char(c)
      in_ws = false
    }
  }
  buf.to_string().trim().to_owned()
}

///|
fn is_blank(s : String) -> Bool {
  s.trim().to_owned() == ""
}

///|
fn is_lower_hex(s : String, expected_len : Int32) -> Bool {
  let chars = s.to_array()
  if chars.length() != expected_len {
    return false
  }
  for c in chars {
    let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_valid_git_oid(s : String) -> Bool {
  is_lower_hex(s, 40) || is_lower_hex(s, 64)
}

///|
fn is_valid_uuidv4(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() != 36 {
    return false
  }
  for i = 0; i < 36; i = i + 1 {
    let c = chars[i]
    if i == 8 || i == 13 || i == 18 || i == 23 {
      if c != '-' {
        return false
      }
    } else {
      let hex = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
      if !hex {
        return false
      }
    }
  }
  chars[14] == '4' &&
  (chars[19] == '8' || chars[19] == '9' || chars[19] == 'a' || chars[19] == 'b')
}

///|
fn is_valid_ears_digest(s : String) -> Bool {
  if !s.has_prefix("sha256-ears-utf8-v1:") {
    return false
  }
  let hex = s.clamped_view(start=20).to_owned()
  is_lower_hex(hex, 64)
}

///|
fn str_in_arr(arr : Array[String], target : String) -> Bool {
  for x in arr {
    if x == target {
      return true
    }
  }
  false
}

///|
/// Strips punctuation-only tokens (`,` `:` `{` `}` `=`) when extracting ID lists.
fn extract_id_list(args : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for a in args {
    let t = a.trim().to_owned()
    if t == "" || t == "," || t == "{" || t == "}" || t == ":" || t == "=" {
      continue
    }
    // Also split embedded commas if a parser packed comma-separated IDs.
    for part in t.split(",") {
      let p = part.trim().to_owned()
      if p != "" && p != "{" && p != "}" {
        out.push(p)
      }
    }
  }
  out
}

///|
/// Strips commas/colons and returns non-punctuation argument tokens in order.
fn clean_args(args : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for a in args {
    let t = a.trim().to_owned()
    if t != "" && t != "," {
      out.push(t)
    }
  }
  out
}

///|
/// Checks whether a field key is a singleton for a given block kind (MARS-1.0-SPEC.md).
fn is_singleton_key(kind : String, key : String) -> Bool {
  match kind {
    "requirement" =>
      match key {
        "status"
        | "priority"
        | "scope"
        | "role"
        | "owner"
        | "due"
        | "grade"
        | "fidelity"
        | "THE"
        | "conclusion"
        | "intent"
        | "proof"
        | "witness"
        | "trivial"
        | "waiver"
        | "gap-waiver"
        | "pin"
        | "error"
        | "BY"
        | "USING"
        | "GIVEN"
        | "USES"
        | "universes"
        | "trust" => true
        _ => false
      }
    "statement" =>
      match key {
        "status" | "lean" | "proof" | "trust" | "pin" | "error" | "universes" =>
          true
        _ => false
      }
    "assumption" =>
      match key {
        "cites" | "instantiation" | "pin" | "error" => true
        _ => false
      }
    "quint" =>
      match key {
        "file"
        | "main"
        | "version"
        | "checks"
        | "witness"
        | "state-constraint"
        | "mode"
        | "bounds"
        | "ir"
        | "proofs" => true
        _ => false
      }
    "evidence" =>
      match key {
        "kind"
        | "label"
        | "tool"
        | "checks"
        | "witness"
        | "state-constraint"
        | "mode"
        | "bounds"
        | "receipt"
        | "refutes"
        | "itf"
        | "conforms"
        | "pin" => true
        _ => false
      }
    "policy" => key == "THE"
    _ => false
  }
}

///|
/// Extracts `(name, type)` from a `subject name : \`Type\`` field.
fn parse_subject_field(f : @syntax.FieldEntry) -> SubjectDecl? {
  let args = clean_args(f.raw_args)
  if args.length() >= 3 && args[1] == ":" {
    Some({
      name: strip_delims(args[0]),
      ty: normalize_ws(strip_delims(args[2])),
    })
  } else if args.length() >= 2 {
    Some({
      name: strip_delims(args[0]),
      ty: normalize_ws(strip_delims(args[1])),
    })
  } else {
    None
  }
}

///|
/// Extracts `(premise_name, premise_prop)` from a `WHERE name : \`Prop\`` field.
fn parse_where_field(f : @syntax.FieldEntry) -> (String, String)? {
  let args = clean_args(f.raw_args)
  if args.length() >= 3 && args[1] == ":" {
    Some((strip_delims(args[0]), normalize_ws(strip_delims(args[2]))))
  } else if args.length() >= 2 {
    Some((strip_delims(args[0]), normalize_ws(strip_delims(args[1]))))
  } else {
    None
  }
}

///|
/// Extracts `FOR` quantifier binder `(name, type)` when present.
fn parse_for_binder(f : @syntax.FieldEntry) -> (String, String)? {
  let args = clean_args(f.raw_args)
  // Forms: ALL x : `T` | SOME x : `T` ... | EVENTUALLY x : `T` IN `F` | FREQUENTLY x : `T` IN `F`
  if args.length() >= 4 && args[2] == ":" {
    Some((strip_delims(args[1]), normalize_ws(strip_delims(args[3]))))
  } else if args.length() >= 3 {
    Some((strip_delims(args[1]), normalize_ws(strip_delims(args[2]))))
  } else {
    None
  }
}

///|
/// Extracts `rebinds Parent.old to local "reason"`.
/// Accepts both parser-normalized `[src, dst, reason]` and `[src, "to", dst, reason]`.
fn parse_rebinds_field(f : @syntax.FieldEntry) -> RebindDecl? {
  let args = clean_args(f.raw_args)
  let (qual, local_v, reason_v) = if args.length() >= 4 && args[1] == "to" {
    (strip_delims(args[0]), strip_delims(args[2]), strip_delims(args[3]))
  } else if args.length() >= 3 {
    (strip_delims(args[0]), strip_delims(args[1]), strip_delims(args[2]))
  } else {
    return None
  }
  match qual.split_once(".") {
    Some((p_id, p_var)) =>
      Some({
        parent_id: p_id.to_owned(),
        parent_var: p_var.to_owned(),
        local_var: local_v,
        reason: reason_v,
        span: f.span,
      })
    None => None
  }
}

///|
/// Extracts structured `THE` clause from a requirement block.
/// Recognizes `parser.mbt`'s trailing `"form:term"|"form:string"|"form:define"` marker.
fn parse_the_field(f : @syntax.FieldEntry) -> TheClause? {
  let args = clean_args(f.raw_args)
  let mut shall_idx = -1
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == "SHALL" {
      shall_idx = i
      break
    }
  }
  if shall_idx < 1 || shall_idx + 1 >= args.length() {
    return None
  }
  let verb = args[shall_idx + 1]
  let mut explicit_form = ""
  let mut has_only = false
  for a in args {
    if a == "form:term" || a == "form:string" || a == "form:define" {
      explicit_form = a
    } else if a == "ONLY" {
      has_only = true
    }
  }
  if verb == "DEFINE" || explicit_form == "form:define" {
    let rest = if shall_idx + 2 < args.length() {
      strip_delims(args[shall_idx + 2])
    } else {
      ""
    }
    return Some({
      verb: "DEFINE",
      object_text: rest,
      is_prose: false,
      has_only: false,
      span: f.span,
    })
  }
  if shall_idx + 2 >= args.length() {
    return None
  }
  let raw_obj = args[shall_idx + 2]
  let is_prose = if explicit_form == "form:string" {
    true
  } else if explicit_form == "form:term" {
    false
  } else {
    is_quoted_string_tok(raw_obj)
  }
  Some({
    verb,
    object_text: normalize_ws(strip_delims(raw_obj)),
    is_prose,
    has_only,
    span: f.span,
  })
}

///|
/// Checks whether a normalized Lean proposition is a trivially closed proposition
/// (`True`, `1 = 1`, `0 = 0`, `a = a`, or repeats an antecedent verbatim).
pub fn is_closed_proposition(
  prop_raw : String,
  where_props : Array[String],
  is_model_invariant : Bool,
) -> String? {
  let p = normalize_ws(strip_delims(prop_raw))
  if p == "" {
    return Some("proposition is empty")
  }
  if is_model_invariant && p.has_prefix("holds%") {
    return None
  }
  if p == "True" || p == "(True)" || p == "trivial" || p == "Prop" {
    return Some("reducible True / trivial conclusion is forbidden")
  }
  // Check conjunction arms too (`A ∧ True` or `True ∧ B`)
  for part in p.split("∧") {
    let arm = normalize_ws(part.to_owned())
    if arm == "True" || arm == "(True)" {
      return Some("conjunction contains reducible True arm")
    }
  }
  for part in p.split("/\\") {
    let arm = normalize_ws(part.to_owned())
    if arm == "True" || arm == "(True)" {
      return Some("conjunction contains reducible True arm")
    }
  }
  // Check reflexive equality `lhs = rhs` where normalized lhs == rhs (e.g., `1 = 1`, `x = x`)
  match p.split_once("=") {
    Some((lhs_v, rhs_v)) => {
      let lhs = normalize_ws(lhs_v.to_owned())
      let rhs = normalize_ws(rhs_v.to_owned())
      if !lhs.contains("=") &&
        !rhs.contains("=") &&
        !lhs.has_suffix("!") &&
        !lhs.has_suffix("<") &&
        !lhs.has_suffix(">") &&
        !lhs.has_suffix(":") &&
        !rhs.has_prefix(">") &&
        lhs != "" &&
        lhs == rhs {
        return Some(
          "reflexive equality '" + p + "' is a trivially closed proposition",
        )
      }
    }
    None => ()
  }
  // Check if conclusion literally repeats a `WHERE` antecedent verbatim
  for wp in where_props {
    if wp != "" && normalize_ws(wp) == p {
      return Some("conclusion merely repeats a WHERE antecedent verbatim")
    }
  }
  None
}

///|
/// Scans prose text for typed `@row(ID)` and `@ruling(ID)` references.
fn extract_typed_refs(text : String, prefix : String) -> Array[String] {
  let out : Array[String] = []
  let chars = text.to_array()
  let pchars = prefix.to_array()
  let n = chars.length()
  let pn = pchars.length()
  let mut i = 0
  while i + pn < n {
    let mut matched = true
    for j = 0; j < pn; j = j + 1 {
      if chars[i + j] != pchars[j] {
        matched = false
        break
      }
    }
    if matched {
      let start = i + pn
      let mut end = start
      while end < n && chars[end] != ')' {
        end = end + 1
      }
      if end < n && end > start {
        let buf = StringBuilder::StringBuilder()
        for k = start; k < end; k = k + 1 {
          buf.write_char(chars[k])
        }
        out.push(buf.to_string().trim().to_owned())
        i = end + 1
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
fn is_word_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-'
}

///|
fn to_ascii_lower(s : String) -> String {
  let buf = StringBuilder::StringBuilder()
  for c in s.to_array() {
    if c >= 'A' && c <= 'Z' {
      buf.write_char(Int32::unsafe_to_char(c.to_int() + 32))
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Checks if a non-normative note contains forbidden proof over-claim words
/// (`proves`, `closed`, `kernel-proves`) as standalone words.
fn find_note_overclaim(note_text : String) -> String? {
  let lower = to_ascii_lower(note_text)
  let chars = lower.to_array()
  let n = chars.length()
  let words : Array[String] = []
  let mut i = 0
  while i < n {
    if is_word_char(chars[i]) {
      let start = i
      while i < n && is_word_char(chars[i]) {
        i = i + 1
      }
      let buf = StringBuilder::StringBuilder()
      for k = start; k < i; k = k + 1 {
        buf.write_char(chars[k])
      }
      words.push(buf.to_string())
    } else {
      i = i + 1
    }
  }
  for w in words {
    if w == "proves" || w == "closed" || w == "kernel-proves" {
      return Some(w)
    }
  }
  None
}

///|
/// Detects obvious imperative phrasing in a prose `THE` object.
fn has_imperative_prose_verb(prose : String) -> Bool {
  let lower = to_ascii_lower(prose.trim().to_owned())
  lower.has_prefix("bound ") ||
  lower.has_prefix("ensure ") ||
  lower.has_prefix("check ") ||
  lower.has_prefix("verify ") ||
  lower.has_prefix("reject ") ||
  lower.has_prefix("prevent ") ||
  lower.has_prefix("enforce ")
}

///|
/// Parses `{ key = nat, ... }` bounds tokens into `(key, value)` pairs.
/// Handles both `parser.mbt`'s `["max-steps=4", ...]` and split `["max-steps", "=", "4"]`.
fn parse_bounds_map(args : Array[String]) -> Array[(String, Int32)] {
  let out : Array[(String, Int32)] = []
  let toks : Array[String] = []
  for a in args {
    let t = a.trim().to_owned()
    if t == "" || t == "{" || t == "}" || t == "," {
      continue
    }
    match t.split_once("=") {
      Some((kv, vv)) => {
        let k = kv.trim().to_owned()
        let v = vv.trim().to_owned()
        if k != "" && v != "" {
          out.push((k, parse_nat_int(v).unwrap_or(-1)))
        } else {
          toks.push(t)
        }
      }
      None => toks.push(t)
    }
  }
  let mut i = 0
  while i + 2 < toks.length() {
    if toks[i + 1] == "=" {
      let val = parse_nat_int(toks[i + 2]).unwrap_or(-1)
      out.push((toks[i], val))
      i = i + 3
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn parse_nat_int(s : String) -> Int32? {
  let chars = s.trim().to_owned().to_array()
  if chars.is_empty() {
    return None
  }
  let mut acc = 0
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn find_bound_val(bounds : Array[(String, Int32)], key : String) -> Int32? {
  for pair in bounds {
    if pair.0 == key {
      return Some(pair.1)
    }
  }
  None
}

///|
fn lookup_file_digest_prefixed(
  ctx : CheckContext,
  prefix : String,
  path : String,
) -> ExternalFileDigest? {
  if prefix != "" {
    let key = prefix + path
    for fd in ctx.file_digests {
      if fd.path == key {
        return Some(fd)
      }
    }
  }
  for fd in ctx.file_digests {
    if fd.path == path {
      return Some(fd)
    }
  }
  None
}

///|
fn lookup_file_digest(ctx : CheckContext, path : String) -> ExternalFileDigest? {
  lookup_file_digest_prefixed(ctx, "", path)
}

///|
fn lookup_receipt_trees(
  ctx : CheckContext,
  prefix : String,
  path : String,
) -> ReceiptTreeInfo? {
  if prefix != "" {
    let key = prefix + path
    for rt in ctx.receipt_trees {
      if rt.path == key {
        return Some(rt)
      }
    }
  }
  for rt in ctx.receipt_trees {
    if rt.path == path {
      return Some(rt)
    }
  }
  None
}

///|
fn lookup_markdown_file(
  ctx : CheckContext,
  prefix : String,
  path : String,
) -> MarkdownSourceFile? {
  if prefix != "" {
    let key = prefix + path
    for mf in ctx.markdown_files {
      if mf.path == key {
        return Some(mf)
      }
    }
  }
  for mf in ctx.markdown_files {
    if mf.path == path {
      return Some(mf)
    }
  }
  None
}

///|
fn lookup_code_pin_file(
  ctx : CheckContext,
  prefix : String,
  path : String,
) -> CodePinFile? {
  if prefix != "" {
    let key = prefix + path
    for cf in ctx.code_pin_files {
      if cf.path == key {
        return Some(cf)
      }
    }
  }
  for cf in ctx.code_pin_files {
    if cf.path == path {
      return Some(cf)
    }
  }
  None
}

///|
fn is_valid_evidence_vocab(s : String) -> Bool {
  match s {
    "proved"
    | "passed"
    | "failed"
    | "disproved"
    | "counterexample"
    | "timeout"
    | "unknown"
    | "unsupported"
    | "cancelled"
    | "tool-error" => true
    _ => false
  }
}

///|
fn is_md_id_char(c : Int32) -> Bool {
  (c >= 65 && c <= 90) ||
  (c >= 97 && c <= 122) ||
  (c >= 48 && c <= 57) ||
  c == 95 ||
  c == 46 ||
  c == 45
}

///|
/// Exact standalone identifier search matching `(?<![A-Za-z0-9_.-])ID(?![A-Za-z0-9_.-])`.
fn markdown_contains_id(content : String, target : String) -> Bool {
  let clen = content.length()
  let tlen = target.length()
  if tlen == 0 || tlen > clen {
    return false
  }
  for i = 0; i <= clen - tlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < tlen; j = j + 1 {
      if content.code_unit_at(i + j) != target.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      let left_ok = i == 0 ||
        !is_md_id_char(content.code_unit_at(i - 1).to_int())
      let right_ok = i + tlen == clen ||
        !is_md_id_char(content.code_unit_at(i + tlen).to_int())
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn verify_artifact_freshness_prefixed(
  ctx : CheckContext,
  prefix : String,
  path : String,
  declared_sha : String,
  span : @syntax.Span,
  block_id : String,
  diags : Array[@syntax.Diagnostic],
) -> Bool {
  if !is_lower_hex(declared_sha, 64) {
    diags.push(
      err_diag(
        "MARS-E052",
        "artifact pin for '" + path + "' has invalid SHA-256 hex digest",
        span,
        block_id,
        "provide exactly 64 lowercase hexadecimal digits",
      ),
    )
    return false
  }
  match lookup_file_digest_prefixed(ctx, prefix, path) {
    None => {
      if !ctx.check_fresh {
        return true
      }
      diags.push(
        err_diag(
          "MARS-E051",
          "fresh check could not locate artifact '" + path + "'",
          span,
          block_id,
          "ensure artifact exists on disk and supply its digest in CheckContext",
        ),
      )
      false
    }
    Some(fd) =>
      if !fd.exists {
        diags.push(
          err_diag(
            "MARS-E051",
            "missing pinned artifact '" + path + "'",
            span,
            block_id,
            "restore missing artifact or update the pin",
          ),
        )
        false
      } else if fd.actual_sha256 != declared_sha {
        diags.push(
          err_diag(
            "MARS-E052",
            "stale artifact digest for '" +
            path +
            "': declared " +
            declared_sha +
            " != actual " +
            fd.actual_sha256,
            span,
            block_id,
            "review changes to '" + path + "' and update the pinned sha256",
          ),
        )
        false
      } else {
        true
      }
  }
}

///|
/// Strips optional `:line` locator suffix from constants `extract` paths (e.g., `settings.txt:8`).
fn strip_line_locator(path : String) -> String {
  match path.split_once(":") {
    Some((base_v, line_v)) =>
      match parse_nat_int(line_v.to_owned()) {
        Some(_) => base_v.to_owned()
        None => path
      }
    None => path
  }
}

///|
/// Extracts artifact `(path, sha256)` pairs embedded inside a field's raw_args,
/// supporting both `parser.mbt`'s compact forms (`file`/`ir`/`proofs`/`itf`/`receipt`/`mutant`/`extract`)
/// and explicit `sha256` keyword forms (`BY CHECKER ... ON path SHA256 hex`).
fn extract_field_artifacts(
  key : String,
  args : Array[String],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let toks = clean_args(args)
  match key {
    "file" | "ir" | "proofs" | "itf" =>
      if toks.length() >= 2 && toks[1] != "sha256" {
        out.push((strip_delims(toks[0]), strip_delims(toks[1])))
        return out
      }
    "receipt" | "code_pin" =>
      if toks.length() >= 2 && toks[1] != "sha256" {
        out.push((strip_delims(toks[0]), strip_delims(toks[1])))
        return out
      }
    "mutant" =>
      if toks.length() >= 3 && toks[1] != "file" {
        out.push((strip_delims(toks[1]), strip_delims(toks[2])))
        return out
      }
    "extract" =>
      if toks.length() >= 3 && toks[1] != "from" {
        out.push(
          (strip_line_locator(strip_delims(toks[1])), strip_delims(toks[2])),
        )
        return out
      }
    "proof" =>
      if toks.length() >= 6 &&
        is_impl_proof_lane(toks[0]) &&
        toks[2] == "artifact" &&
        toks[4] == "sha256" {
        out.push((strip_delims(toks[3]), strip_delims(toks[5])))
        return out
      }
    _ => ()
  }
  for i = 0; i + 2 < toks.length(); i = i + 1 {
    if toks[i + 1] == "sha256" || toks[i + 1] == "SHA256" {
      out.push((strip_delims(toks[i]), strip_delims(toks[i + 2])))
    }
  }
  out
}

///|
/// Performs complete MARS 1.0 semantic validation, closure computation,
/// non-vacuity checking, Quint/Veil 3-level scope enforcement, DrWatt freshness,
/// Markdown source verification, recursive pinned imports, audit-gated proof credit,
/// and sidecar gate freshness over a parsed `MarsDocument`.
pub fn check_document(
  doc : @syntax.MarsDocument,
  ctx : CheckContext,
) -> CheckResult {
  let diags : Array[@syntax.Diagnostic] = []
  for d in doc.diagnostics {
    diags.push(d)
  }
  for d in ctx.extra_diagnostics {
    diags.push(d)
  }

  // Build unified list of modules: root ("") followed by all recursively loaded imports.
  let all_modules : Array[(String, @syntax.MarsDocument)] = [("", doc)]
  let strict_transfer = doc.lang_version == "1.1" ||
    ctx.imported_modules.any(fn(m) { m.doc.lang_version == "1.1" })
  let docs_by_prefix : Map[String, @syntax.MarsDocument] = Map([("", doc)])
  let imported_prefixes : Map[String, Bool] = Map([])
  for im in ctx.imported_modules {
    docs_by_prefix[im.prefix] = im.doc
    imported_prefixes[im.prefix] = true
    for d in im.doc.diagnostics {
      diags.push(d)
    }
    all_modules.push((im.prefix, im.doc))
  }

  // Index directives across root + imported modules (scoped by prefix).
  let import_aliases : Map[String, Bool] = Map([]) // keyed by prefix + alias_name
  let ruling_ids : Map[String, String] = Map([]) // keyed by prefix + ruling_id -> sha256
  let markdown_set : Map[String, Bool] = Map([]) // keyed by prefix + mid
  let resolved_sources : Array[ResolvedSource] = []
  let seen_source_keys : Map[String, Bool] = Map([]) // prefix + "\u0000" + uid
  let has_drwatt_prefix : Map[String, Bool] = Map([])

  for pair in all_modules {
    let pref = pair.0
    let mdoc = pair.1
    let mod_prefix_clean = if pref.has_suffix(".") {
      pref[0:pref.length() - 1].to_owned()
    } else {
      pref
    }
    let local_block_ids : Map[String, Bool] = Map([])
    for blk in mdoc.blocks {
      local_block_ids[blk.id] = true
    }

    for dir in mdoc.directives {
      let k = dir.kind
      if k == "import" {
        let akey = pref + dir.alias_name
        if import_aliases.contains(akey) {
          diags.push(
            err_diag(
              "MARS-E003",
              "duplicate import alias '" + akey + "'",
              dir.span,
              "",
              "use a unique alias for each imported module",
            ),
          )
        } else {
          import_aliases[akey] = true
        }
        if local_block_ids.contains(dir.alias_name) {
          diags.push(
            err_diag(
              "MARS-E003",
              "import alias '" +
              dir.alias_name +
              "' collides with a local row ID",
              dir.span,
              dir.alias_name,
              "choose an import alias distinct from local block IDs",
            ),
          )
        }
        if dir.target_path != "" && dir.sha256 != "" {
          let _ = verify_artifact_freshness_prefixed(
            ctx,
            pref,
            dir.target_path,
            dir.sha256,
            dir.span,
            "",
            diags,
          )
        }
      } else if k == "lean-import" {
        if dir.target_path != "" && dir.sha256 != "" {
          let _ = verify_artifact_freshness_prefixed(
            ctx,
            pref,
            dir.target_path,
            dir.sha256,
            dir.span,
            "",
            diags,
          )
        }
      } else if k == "ruling" {
        let rkey = pref + dir.alias_name
        if ruling_ids.contains(rkey) {
          diags.push(
            err_diag(
              "MARS-E003",
              "duplicate ruling ID '" + rkey + "'",
              dir.span,
              "",
              "give each ruling directive a unique ID",
            ),
          )
        } else {
          ruling_ids[rkey] = dir.sha256
        }
        if dir.target_path != "" && dir.sha256 != "" {
          let _ = verify_artifact_freshness_prefixed(
            ctx,
            pref,
            dir.target_path,
            dir.sha256,
            dir.span,
            "",
            diags,
          )
        }
      } else if k == "source drwatt" || k == "drwatt" || k == "source-drwatt" {
        has_drwatt_prefix[pref] = true
        if dir.identities_path != "" && dir.identities_sha256 != "" {
          let _ = verify_artifact_freshness_prefixed(
            ctx,
            pref,
            dir.identities_path,
            dir.identities_sha256,
            dir.span,
            "",
            diags,
          )
        }
      } else if k == "source markdown" ||
        k == "markdown" ||
        k == "source-markdown" {
        let md_file_opt = lookup_markdown_file(ctx, pref, dir.target_path)
        match md_file_opt {
          Some(mf) =>
            if !mf.exists {
              diags.push(
                err_diag(
                  "MARS-E055",
                  "markdown source file not found: '" + dir.target_path + "'",
                  dir.span,
                  "",
                  "ensure the declared `source markdown` file exists relative to the module",
                ),
              )
            }
          None => ()
        }
        for sel in dir.selectors {
          let expanded = @syntax.expand_selector(sel)
          if expanded.is_empty() {
            diags.push(
              err_diag(
                "MARS-E055",
                "invalid or empty markdown selector '" + sel + "'",
                dir.span,
                "",
                "check range prefix, decimal width, and increasing order",
              ),
            )
          }
          for mid in expanded {
            let mkey = pref + mid
            if markdown_set.contains(mkey) {
              diags.push(
                err_diag(
                  "MARS-E055",
                  "duplicate markdown source ID '" + mid + "'",
                  dir.span,
                  "",
                  "remove duplicate selector entries",
                ),
              )
            } else {
              // M7: Verify standalone presence of `mid` inside the actual Markdown file!
              match md_file_opt {
                Some(mf) =>
                  if mf.exists && !markdown_contains_id(mf.content, mid) {
                    diags.push(
                      err_diag(
                        "MARS-E055",
                        "unscanned Markdown id '" +
                        mid +
                        "' not found in '" +
                        dir.target_path +
                        "'",
                        dir.span,
                        "",
                        "ensure every selected Markdown label appears as a standalone identifier in the source file",
                      ),
                    )
                  }
                None => ()
              }
              markdown_set[mkey] = true
              let skey = pref + "\u0000" + mid
              if !seen_source_keys.contains(skey) {
                seen_source_keys[skey] = true
                resolved_sources.push({
                  module_prefix: mod_prefix_clean,
                  module_name: mdoc.name,
                  path: dir.target_path,
                  label: mid,
                  uid: mid,
                  digest: None,
                  obsolete: false,
                })
              }
            }
          }
        }
      }
    }
  }

  // Register DrWatt source entries into resolved_sources & lookup map.
  let drwatt_by_key : Map[String, DrWattEntry] = Map([])
  let mod_name_by_prefix : Map[String, String] = Map([])
  for pair in all_modules {
    mod_name_by_prefix[pair.0] = pair.1.name
  }
  for entry in ctx.drwatt_entries {
    let epref = entry.module_prefix
    let key = epref + "\u0000" + entry.uid
    drwatt_by_key[key] = entry
    if epref == "" {
      drwatt_by_key[entry.uid] = entry
    }
    let obsolete = entry.manifest_digest != "" &&
      entry.manifest_digest != entry.statement_digest
    if !seen_source_keys.contains(key) {
      seen_source_keys[key] = true
      let epref_clean = if epref.has_suffix(".") {
        epref[0:epref.length() - 1].to_owned()
      } else {
        epref
      }
      resolved_sources.push({
        module_prefix: epref_clean,
        module_name: mod_name_by_prefix.get(epref).unwrap_or(doc.name),
        path: if entry.source_path != "" {
          entry.source_path
        } else {
          "requirements.json"
        },
        label: if entry.id != "" {
          entry.id
        } else {
          entry.uid
        },
        uid: entry.uid,
        digest: Some(entry.statement_digest),
        obsolete,
      })
    }
  }

  // First pass: index ALL resolved blocks (root + imported) by qualified ID!
  let resolved_blocks : Array[ResolvedBlock] = []
  let block_by_id : Map[String, ResolvedBlock] = Map([])
  let subjects_by_id : Map[String, Array[SubjectDecl]] = Map([])
  let quint_by_id : Map[String, QuintInfo] = Map([])
  let uses_by_id : Map[String, Array[String]] = Map([])
  let given_by_id : Map[String, Array[String]] = Map([])
  let stmt_status_by_id : Map[String, String] = Map([])
  let non_upgradable_ids : Map[String, Bool] = Map([])
  let row_lane_by_id : Map[String, String] = Map([])
  // target qid -> Array[(ev_qid, ev_kind, ev_receipt_paths)]
  let backed_by_ev : Map[String, Array[(String, String, Array[String])]] = Map([])
  let quint_modeled_rows : Map[String, Bool] = Map([])
  // Q10-01..Q10-10: Build validated active domain-pack registry from CheckContext.loaded_packs.
  // Core MARS checker has ZERO hardcoded domain-specific rules (Q10-06).
  let mut pack_reg = DomainPackRegistry::empty()
  for pack in ctx.loaded_packs {
    match pack_reg.load_pack(pack) {
      Ok(next_reg) => pack_reg = next_reg
      Err(e) =>
        diags.push(
          err_diag(
            "MARS-E092",
            e,
            @syntax.Span::new(doc.name, 1, 1),
            pack.pack_name,
            "supply a valid silverfire-domain-pack/1 record conforming to Q10-01..Q10-09",
          ),
        )
    }
  }
  // (module prefix + "\u0000" + rule_id) -> matched assumption qids declared in that module
  let pack_assumptions_by_key : Map[String, Array[String]] = Map([])

  for pair in all_modules {
    let pref = pair.0
    let mdoc = pair.1
    for blk in mdoc.blocks {
      let qid = pref + blk.id
      if block_by_id.contains(qid) {
        diags.push(
          err_diag(
            "MARS-E003",
            "duplicate block ID '" + qid + "'",
            blk.span,
            qid,
            "every resolved block in the module graph must have a unique ID",
          ),
        )
        continue
      }
      let rb : ResolvedBlock = {
        qualified_id: qid,
        local_id: blk.id,
        prefix: pref,
        module_name: mdoc.name,
        module_sha256: mdoc.source_sha256,
        block: blk,
      }
      resolved_blocks.push(rb)
      block_by_id[qid] = rb
      if blk.kind == "assumption" {
        non_upgradable_ids[qid] = true
        // Q10-06: Match assumptions strictly against TrustAssumption rules from loaded domain packs.
        for rule in pack_reg.trust_assumption_rules {
          let mut matched = false
          for p in rule.id_prefixes {
            if blk.id.has_prefix(p) {
              matched = true
              break
            }
          }
          if !matched {
            for sub in rule.id_substrings {
              if blk.id.contains(sub) {
                matched = true
                break
              }
            }
          }
          if !matched && rule.ext_field != "" {
            for f in blk.fields {
              if f.key == rule.ext_field && !f.raw_args.is_empty() {
                if strip_delims(f.raw_args[0]) == rule.ext_value {
                  matched = true
                  break
                }
              }
            }
          }
          if matched {
            let rkey = pref + "\u0000" + rule.rule_id
            let arr = pack_assumptions_by_key.get(rkey).unwrap_or([])
            arr.push(qid)
            pack_assumptions_by_key[rkey] = arr
          }
        }
      } else {
        for f in blk.fields {
          if f.key == "x-evidence.upgradable" &&
            !f.raw_args.is_empty() &&
            strip_delims(f.raw_args[0]) == "false" {
            non_upgradable_ids[qid] = true
          } else if (f.key == "x-evidence.lane" || f.key == "x-lane") &&
            !f.raw_args.is_empty() {
            let lv = strip_delims(f.raw_args[0])
            row_lane_by_id[qid] = lv
            if lv == "NonUpgradableEvidence" {
              non_upgradable_ids[qid] = true
            }
          }
        }
      }
      if blk.kind == "evidence" {
        let mut ekind = ""
        for f in blk.fields {
          if f.key == "kind" && !f.raw_args.is_empty() {
            ekind = strip_delims(f.raw_args[0])
          }
        }
        let rec_paths = extract_evidence_receipt_paths(blk)
        for f in blk.fields {
          if f.key == "backs" {
            for tid in extract_id_list(f.raw_args) {
              let tqid = pref + tid
              let arr = backed_by_ev.get(tqid).unwrap_or([])
              arr.push((qid, ekind, rec_paths))
              backed_by_ev[tqid] = arr
            }
          }
        }
      }

      let subs : Array[SubjectDecl] = []
      let uses_list : Array[String] = []
      let given_list : Array[String] = []
      let q_checks : Array[String] = []
      let mut q_main = ""
      let mut q_has_ir = false
      let mut q_has_proofs = false
      let mut q_has_witness = false
      let q_models : Array[(String, String)] = []
      let q_conjs : Array[(String, Array[String], @syntax.Span)] = []

      for f in blk.fields {
        if f.key == "subject" {
          match parse_subject_field(f) {
            Some(s) => subs.push(s)
            None => ()
          }
        } else if f.key == "USES" || f.key == "USES_ANY" {
          for u in extract_id_list(f.raw_args) {
            uses_list.push(pref + u)
          }
        } else if f.key == "GIVEN" {
          for g in extract_id_list(f.raw_args) {
            given_list.push(pref + g)
          }
        } else if blk.kind == "statement" && f.key == "status" {
          let a = clean_args(f.raw_args)
          if !a.is_empty() {
            stmt_status_by_id[qid] = a[0]
          }
        } else if blk.kind == "quint" {
          if f.key == "main" {
            let a = clean_args(f.raw_args)
            if !a.is_empty() {
              q_main = a[0]
            }
          } else if f.key == "checks" {
            for c in extract_id_list(f.raw_args) {
              q_checks.push(c)
            }
          } else if f.key == "ir" {
            q_has_ir = true
          } else if f.key == "proofs" {
            q_has_proofs = true
          } else if f.key == "witness" {
            q_has_witness = true
          } else if f.key == "models" {
            let a = clean_args(f.raw_args)
            if a.length() >= 2 {
              q_models.push((a[0], pref + a[1]))
              quint_modeled_rows[pref + a[1]] = true
            }
          } else if f.key == "conjunction" {
            let a = clean_args(f.raw_args)
            if a.length() >= 2 {
              let start_k = if a[1] == "=" { 2 } else { 1 }
              let members : Array[String] = []
              for k = start_k; k < a.length(); k = k + 1 {
                for m in extract_id_list([a[k]]) {
                  members.push(m)
                }
              }
              q_conjs.push((a[0], members, f.span))
            }
          }
        }
      }
      subjects_by_id[qid] = subs
      uses_by_id[qid] = uses_list
      given_by_id[qid] = given_list
      if blk.kind == "quint" {
        quint_by_id[qid] = {
          id: qid,
          main_mod: q_main,
          checks: q_checks,
          has_ir: q_has_ir,
          has_proofs: q_has_proofs,
          has_witness: q_has_witness,
          models: q_models,
          conjunctions: q_conjs,
        }
      }
    }
  }

  // Helper to resolve qualified target IDs (with fallback only for unloaded import aliases
  // in synthetic in-memory unit tests where imported_modules was not populated).
  fn ref_exists_in_scope(pref : String, target : String) -> Bool {
    let qtarget = pref + target
    if block_by_id.contains(qtarget) {
      return true
    }
    if ctx.imported_modules.is_empty() {
      match qtarget.split_once(".") {
        Some((alias_v, _)) => import_aliases.contains(alias_v.to_owned())
        None => false
      }
    } else {
      false
    }
  }

  // Cycle detection on USES + GIVEN graph (DFS with 3-color marking).
  let color : Map[String, Int32] = Map([]) // 0=unvisited, 1=visiting, 2=done
  fn dfs_cycle(id : String, origin_span : @syntax.Span) -> Unit {
    let st = color.get(id).unwrap_or(0)
    if st == 2 {
      return
    }
    color[id] = 1
    let deps : Array[String] = []
    match uses_by_id.get(id) {
      Some(xs) =>
        for x in xs {
          deps.push(x)
        }
      None => ()
    }
    match given_by_id.get(id) {
      Some(xs) =>
        for x in xs {
          deps.push(x)
        }
      None => ()
    }
    for dep in deps {
      if dep == id {
        diags.push(
          err_diag(
            "MARS-E022",
            "row '" + id + "' self-references via USES/GIVEN",
            origin_span,
            id,
            "remove self-reference from USES/GIVEN",
          ),
        )
      } else {
        let dst = color.get(dep).unwrap_or(0)
        if dst == 1 {
          diags.push(
            err_diag(
              "MARS-E022",
              "dependency cycle detected in premise graph involving '" +
              id +
              "' -> '" +
              dep +
              "'",
              origin_span,
              id,
              "break the cyclic dependency between rows",
            ),
          )
        } else if dst == 0 && block_by_id.contains(dep) {
          dfs_cycle(dep, block_by_id[dep].block.span)
        }
      }
    }
    color[id] = 2
  }
  for rb in resolved_blocks {
    if color.get(rb.qualified_id).unwrap_or(0) == 0 {
      dfs_cycle(rb.qualified_id, rb.block.span)
    }
  }

  // Build audited set from host audit results (M1: NO unaudited proof credit!).
  let audited_set : Map[String, Bool] = Map([])
  for aid in ctx.audited_rows {
    audited_set[aid] = true
  }
  let failed_set : Map[String, Bool] = Map([])
  for fid in ctx.failed_rows {
    failed_set[fid] = true
  }

  let covered_source_keys : Map[String, Bool] = Map([]) // prefix + "\u0000" + uid
  let stale_sources : Array[String] = []
  let stale_seen : Map[String, Bool] = Map([])

  // Second pass: validate every resolved block's semantic rules and build RowStatus entries.
  let rows : Array[RowStatus] = []
  let row_receipt_path_map : Map[String, String] = Map([])
  let row_has_x_consumer_receipt : Map[String, Bool] = Map([])
  let row_consumer_receipt_pin_err : Map[String, String] = Map([])
  let row_span_map : Map[String, @syntax.Span] = Map([])

  for rb in resolved_blocks {
    let blk = rb.block
    let qid = rb.qualified_id
    let pref = rb.prefix
    let err_count_before = count_errors(diags)
    let diags_len_before = diags.length()
    let seen_singletons : Map[String, Bool] = Map([])
    let seen_subjects : Map[String, String] = Map([])
    let seen_for_binders : Map[String, String] = Map([])
    let seen_wheres : Map[String, String] = Map([])
    let where_props : Array[String] = []
    let seen_drops : Map[String, Bool] = Map([])
    let rebinds : Array[RebindDecl] = []
    let seen_rebind_keys : Map[String, Bool] = Map([])
    let row_covers : Array[String] = []
    let row_uses : Array[String] = []
    let plain_uses : Array[String] = []
    let uses_any_groups : Array[Array[String]] = []
    let row_given : Array[String] = []
    let seen_uses_local : Map[String, Bool] = Map([])
    let mut row_stale_source = false
    let mut row_has_waiver = false
    let mut decl_fidelity = ""

    let mut decl_status = ""
    let mut decl_priority = "MUST"
    let mut decl_scope = ""
    let mut has_role_gap = false
    let mut decl_owner = ""
    let mut decl_due = ""
    let mut decl_intent = ""
    let mut the_clause : TheClause? = None
    let mut decl_conclusion : (String, @syntax.Span)? = None
    let mut proof_kind = ""
    let mut proof_target = ""
    let mut proof_direction = ""
    let mut proof_quint = ""
    let mut proof_inv = ""
    let mut proof_span = blk.span
    let mut has_witness = false
    let mut has_trivial = false
    let mut has_by = false
    let mut has_lean_field = false
    let mut has_cites = false
    let mut has_instantiation = false
    let mut has_ev_kind = false
    let mut ev_kind = ""
    let mut ev_label = ""
    let mut has_receipt = false
    let mut has_itf = false
    let mut has_mode = false
    let mut decl_mode = ""
    let mut decl_bounds : Array[(String, Int32)] = []
    let mut has_bounds = false
    let mut has_q_file = false
    let mut ev_file_blank = false
    let ev_backs_ids : Array[(String, @syntax.Span)] = []
    let mut has_q_main = false
    let mut has_q_version = false
    let mut has_q_checks = false
    let notes : Array[(String, @syntax.Span)] = []
    let code_pins : Array[(String, String, String, String, @syntax.Span)] = []
    let mut x_cp_file = ""
    let mut x_cp_sha = ""
    let mut x_cp_sym = ""
    let mut x_cp_receipt_input_sha = ""
    let mut x_cp_span = blk.span
    let mut x_mp_status = ""
    let mut x_mp_target = ""
    let mut x_mp_span = blk.span
    let mut x_consumer_receipt_path = ""
    let mut x_consumer_receipt_sha256 = ""
    let mut x_consumer_receipt_span = blk.span
    let mut x_consumer_receipt_sha_span = blk.span
    let mut x_consumer_base_receipt_path = ""
    let mut x_consumer_base_receipt_sha256 = ""
    let mut x_consumer_base_receipt_span = blk.span
    let mut x_consumer_base_receipt_sha_span = blk.span
    let mut row_lane = ""
    let mut row_lane_span = blk.span
    let mut row_has_gap_waiver = false
    let mut proof_receipt_path = ""
    let witness_decls : Array[(String, @syntax.Span)] = []
    let drop_decls : Array[(String, String, @syntax.Span)] = []

    for f in blk.fields {
      // 1. Duplicate singleton key check
      if is_singleton_key(blk.kind, f.key) {
        if seen_singletons.contains(f.key) {
          diags.push(
            err_diag(
              "MARS-E001",
              "duplicate singleton field '" +
              f.key +
              "' in " +
              blk.kind +
              " '" +
              qid +
              "'",
              f.span,
              qid,
              "remove the repeated '" + f.key + "' field",
            ),
          )
        } else {
          seen_singletons[f.key] = true
        }
      }

      // 2. Artifact freshness verification on any field carrying artifact pins
      for art in extract_field_artifacts(f.key, f.raw_args) {
        let _ = verify_artifact_freshness_prefixed(
          ctx,
          pref,
          art.0,
          art.1,
          f.span,
          qid,
          diags,
        )
      }

      // 3. Field-specific parsing & checks
      let args = clean_args(f.raw_args)
      match f.key {
        "fidelity" => if !args.is_empty() { decl_fidelity = args[0] }
        "status" =>
          if !args.is_empty() {
            decl_status = args[0]
            if decl_status == "blocked" {
              let msg = if args.length() >= 2 {
                strip_delims(args[1])
              } else {
                ""
              }
              if is_blank(msg) {
                diags.push(
                  err_diag(
                    "MARS-E005",
                    "blocked status requires a non-empty impediment message",
                    f.span,
                    qid,
                    "write `status blocked \"<reason>\"`",
                  ),
                )
              }
            }
          }
        "priority" =>
          if !args.is_empty() {
            let pr = args[0]
            if pr != "MUST" && pr != "SHOULD" && pr != "MAY" {
              diags.push(
                err_diag(
                  "MARS-E002",
                  "invalid priority '" + pr + "'",
                  f.span,
                  qid,
                  "use MUST, SHOULD, or MAY",
                ),
              )
            } else {
              decl_priority = pr
            }
          }
        "scope" =>
          if !args.is_empty() {
            let sc = args[0]
            if sc != "model" && sc != "implementation" {
              diags.push(
                err_diag(
                  "MARS-E002",
                  "invalid scope '" + sc + "'",
                  f.span,
                  qid,
                  "use 'model' or 'implementation'",
                ),
              )
            } else {
              decl_scope = sc
            }
          }
        "role" =>
          if !args.is_empty() && args[0] == "gap" {
            has_role_gap = true
          }
        "owner" => if !args.is_empty() { decl_owner = strip_delims(args[0]) }
        "due" => if !args.is_empty() { decl_due = strip_delims(args[0]) }
        "intent" => if !args.is_empty() { decl_intent = strip_delims(args[0]) }
        "subject" =>
          match parse_subject_field(f) {
            Some(s) =>
              if seen_subjects.contains(s.name) {
                diags.push(
                  err_diag(
                    "MARS-E003",
                    "duplicate subject variable '" + s.name + "'",
                    f.span,
                    qid,
                    "give each subject variable a unique name in this block",
                  ),
                )
              } else {
                seen_subjects[s.name] = s.ty
              }
            None =>
              diags.push(
                err_diag(
                  "MARS-E002",
                  "malformed subject declaration",
                  f.span,
                  qid,
                  "use `subject <name> : `<Type>``",
                ),
              )
          }
        "FOR" =>
          match parse_for_binder(f) {
            Some((bname, bty)) =>
              if seen_for_binders.contains(bname) ||
                seen_subjects.contains(bname) {
                diags.push(
                  err_diag(
                    "MARS-E003",
                    "duplicate quantifier binder '" + bname + "'",
                    f.span,
                    qid,
                    "choose a fresh name for each FOR binder",
                  ),
                )
              } else {
                seen_for_binders[bname] = bty
              }
            None => ()
          }
        "WHERE" =>
          match parse_where_field(f) {
            Some((wname, wprop)) =>
              if seen_wheres.contains(wname) {
                diags.push(
                  err_diag(
                    "MARS-E003",
                    "duplicate WHERE premise '" + wname + "'",
                    f.span,
                    qid,
                    "give each WHERE premise a unique name",
                  ),
                )
              } else {
                seen_wheres[wname] = wprop
                where_props.push(wprop)
              }
            None =>
              diags.push(
                err_diag(
                  "MARS-E002",
                  "malformed WHERE premise",
                  f.span,
                  qid,
                  "use `WHERE <name> : `<Prop>``",
                ),
              )
          }
        "THE" =>
          if blk.kind == "requirement" {
            match parse_the_field(f) {
              Some(tc) => the_clause = Some(tc)
              None =>
                diags.push(
                  err_diag(
                    "MARS-E002",
                    "malformed THE clause in requirement '" + qid + "'",
                    f.span,
                    qid,
                    "use `THE `<decl>` SHALL <VERB> <object>`",
                  ),
                )
            }
          }
        "conclusion" =>
          if !args.is_empty() {
            decl_conclusion = Some(
              (normalize_ws(strip_delims(args[0])), f.span),
            )
          }
        "BY" => has_by = true
        "witness" => {
          let wt = if !args.is_empty() { strip_delims(args[0]) } else { "" }
          if !is_blank(wt) {
            has_witness = true
            witness_decls.push((wt, f.span))
          }
        }
        "trivial" => {
          let reason = if !args.is_empty() { strip_delims(args[0]) } else { "" }
          if is_blank(reason) {
            diags.push(
              err_diag(
                "MARS-E013",
                "trivial exception requires a non-whitespace reason",
                f.span,
                qid,
                "provide an explanation: `trivial \"<reason>\"`",
              ),
            )
          } else {
            has_trivial = true
          }
        }
        "drop" =>
          if args.length() < 2 {
            diags.push(
              err_diag(
                "MARS-E015",
                "drop entry requires premise name and Lean declaration",
                f.span,
                qid,
                "use `drop <premise> `<Decl>``",
              ),
            )
          } else {
            let pname = strip_delims(args[0])
            let dterm = strip_delims(args[1])
            if is_blank(pname) || is_blank(dterm) {
              diags.push(
                err_diag(
                  "MARS-E015",
                  "drop entry requires non-empty premise name and declaration",
                  f.span,
                  qid,
                  "use `drop <premise> `<Decl>``",
                ),
              )
            } else if seen_drops.contains(pname) {
              diags.push(
                err_diag(
                  "MARS-E003",
                  "duplicate drop entry for premise '" + pname + "'",
                  f.span,
                  qid,
                  "keep only one `drop` entry per WHERE premise",
                ),
              )
            } else {
              seen_drops[pname] = true
              drop_decls.push((pname, dterm, f.span))
            }
          }
        "proof" => {
          proof_span = f.span
          if args.length() >= 3 &&
            (args[0] == "PROVE" || args[0] == "REFUTE") &&
            args[1] == "lean" {
            proof_kind = "lean"
            proof_direction = args[0]
            proof_target = strip_delims(args[2])
          } else if args.length() >= 2 && args[0] == "lean" {
            proof_kind = "lean"
            proof_target = strip_delims(args[1])
          } else if args.length() >= 6 &&
            args[0] == "veil" &&
            args[2] == "from" &&
            args[3] == "quint" &&
            args[5] == "invariant" &&
            args.length() >= 7 {
            proof_kind = "veil"
            proof_target = strip_delims(args[1])
            proof_quint = pref + strip_delims(args[4])
            proof_inv = strip_delims(args[6])
          } else if !args.is_empty() && args[0] == "veil" {
            proof_kind = "veil"
            if args.length() >= 2 {
              proof_target = strip_delims(args[1])
            }
            diags.push(
              err_diag(
                "MARS-E043",
                "malformed veil proof binding",
                f.span,
                qid,
                "use `proof veil `<decl>` from quint <Q> invariant <inv>`",
              ),
            )
          } else if !args.is_empty() && is_impl_proof_lane(args[0]) {
            proof_kind = args[0]
            if args.length() >= 6 &&
              args[2] == "artifact" &&
              args[4] == "sha256" &&
              !is_blank(strip_delims(args[1])) &&
              !is_blank(strip_delims(args[3])) &&
              is_lower_hex(strip_delims(args[5]), 64) {
              proof_target = strip_delims(args[1])
              proof_receipt_path = strip_delims(args[3])
            } else {
              if args.length() >= 2 {
                proof_target = strip_delims(args[1])
              }
              diags.push(
                err_diag(
                  "MARS-E058",
                  "malformed implementation proof lane '" +
                  args[0] +
                  "' on '" +
                  qid +
                  "': require non-empty target, non-empty artifact path, and 64-hex sha256",
                  f.span,
                  qid,
                  "use `proof " +
                  args[0] +
                  " `<target>` receipt \"<path>\" sha256 \"<64-hex>\"`",
                ),
              )
            }
          } else if !args.is_empty() {
            proof_kind = args[0]
            diags.push(
              err_diag(
                "MARS-E058",
                "unknown proof lane '" + args[0] + "' on '" + qid + "'",
                f.span,
                qid,
                "use `lean`, `veil`, `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, or `saw`",
              ),
            )
          }
        }
        "USES_ANY" => {
          let members : Array[String] = []
          for u in extract_id_list(f.raw_args) {
            members.push(pref + u)
            if !str_in_arr(row_uses, pref + u) {
              row_uses.push(pref + u)
            }
          }
          uses_any_groups.push(members)
        }
        "USES" =>
          for u in extract_id_list(f.raw_args) {
            let qu = pref + u
            if seen_uses_local.contains(qu) {
              diags.push(
                err_diag(
                  "MARS-E003",
                  "duplicate USES target '" + u + "'",
                  f.span,
                  qid,
                  "list each USES target at most once",
                ),
              )
            } else {
              seen_uses_local[qu] = true
              row_uses.push(qu)
              plain_uses.push(qu)
            }
          }
        "GIVEN" =>
          for g in extract_id_list(f.raw_args) {
            let qg = pref + g
            row_given.push(qg)
            if !ref_exists_in_scope(pref, g) {
              diags.push(
                err_diag(
                  "MARS-E023",
                  "GIVEN target '" + g + "' does not exist",
                  f.span,
                  qid,
                  "declare statement or assumption '" + g + "'",
                ),
              )
            } else {
              match block_by_id.get(qg) {
                Some(grb) => {
                  let gb = grb.block
                  if gb.kind != "statement" && gb.kind != "assumption" {
                    diags.push(
                      err_diag(
                        "MARS-E023",
                        "GIVEN target '" +
                        g +
                        "' has kind '" +
                        gb.kind +
                        "'; expected statement or assumption",
                        f.span,
                        qid,
                        "only statement or assumption blocks may supply GIVEN premises",
                      ),
                    )
                  } else if gb.kind == "statement" &&
                    stmt_status_by_id.get(qg).unwrap_or("") == "refuted" {
                    diags.push(
                      err_diag(
                        "MARS-E023",
                        "GIVEN target '" +
                        g +
                        "' is a refuted statement and cannot be used as a premise",
                        f.span,
                        qid,
                        "remove refuted statement '" + g + "' from GIVEN",
                      ),
                    )
                  }
                }
                None => ()
              }
            }
          }
        "rebinds" =>
          match parse_rebinds_field(f) {
            Some(rb_decl) => {
              let qparent = pref + rb_decl.parent_id
              let rkey = qparent + "." + rb_decl.parent_var
              if seen_rebind_keys.contains(rkey) {
                diags.push(
                  err_diag(
                    "MARS-E025",
                    "duplicate rebinds for '" + rkey + "'",
                    f.span,
                    qid,
                    "provide at most one rebinds clause per parent subject",
                  ),
                )
              } else {
                seen_rebind_keys[rkey] = true
                rebinds.push({ ..rb_decl, parent_id: qparent, })
              }
              if is_blank(rb_decl.reason) {
                diags.push(
                  err_diag(
                    "MARS-E025",
                    "rebinds for '" + rkey + "' requires a non-empty reason",
                    f.span,
                    qid,
                    "add a quoted justification reason to the rebinds clause",
                  ),
                )
              }
            }
            None =>
              diags.push(
                err_diag(
                  "MARS-E025",
                  "malformed rebinds clause",
                  f.span,
                  qid,
                  "use `rebinds Parent.old to local \"reason\"`",
                ),
              )
          }
        "trust" =>
          for tid in extract_id_list(f.raw_args) {
            let qtid = pref + tid
            if !ref_exists_in_scope(pref, tid) {
              diags.push(
                err_diag(
                  "MARS-E028",
                  "unknown trust catalog '" + tid + "'",
                  f.span,
                  qid,
                  "declare `trust " + tid + ":` before referencing it",
                ),
              )
            } else {
              match block_by_id.get(qtid) {
                Some(trb) =>
                  if trb.block.kind != "trust" {
                    diags.push(
                      err_diag(
                        "MARS-E028",
                        "'" +
                        tid +
                        "' is a " +
                        trb.block.kind +
                        ", not a trust catalog",
                        f.span,
                        qid,
                        "reference a declared `trust` block",
                      ),
                    )
                  }
                None => ()
              }
            }
          }
        "waiver" =>
          if !args.is_empty() {
            let wid = strip_delims(args[0])
            let qwid = pref + wid
            row_has_waiver = true
            row_has_gap_waiver = true
            if !ruling_ids.contains(qwid) {
              diags.push(
                err_diag(
                  "MARS-E027",
                  "waiver references unknown ruling '" + wid + "'",
                  f.span,
                  qid,
                  "declare `ruling " + wid + " from \"...\" sha256 \"...\"`",
                ),
              )
            }
          }
        "gap-waiver" | "x-gap-waiver" | "x-evidence.gap-waiver" =>
          if !args.is_empty() && !is_blank(strip_delims(args[0])) {
            row_has_gap_waiver = true
          } else {
            diags.push(
              err_diag(
                "MARS-E063",
                "gap-waiver on '" +
                qid +
                "' requires a non-empty rationale or ruling ID",
                f.span,
                qid,
                "provide `gap-waiver \"<reason>\"`",
              ),
            )
          }
        "note" =>
          if !args.is_empty() {
            let txt = strip_delims(args[0])
            notes.push((txt, f.span))
          }
        "covers" =>
          // Form 1: covers "<uid>" digest "sha256-ears-utf8-v1:<hex>"
          // Form 2: covers ID1, ID2
          if args.length() >= 3 && args[1] == "digest" {
            let uid = strip_delims(args[0])
            let dig = strip_delims(args[2])
            row_covers.push(uid)
            covered_source_keys[pref + "\u0000" + uid] = true
            if !is_valid_uuidv4(uid) {
              diags.push(
                err_diag(
                  "MARS-E054",
                  "DrWatt covers UID '" +
                  uid +
                  "' is not a valid lowercase UUIDv4",
                  f.span,
                  qid,
                  "use the lowercase UUIDv4 `uid` from the DrWatt manifest",
                ),
              )
            }
            if !is_valid_ears_digest(dig) {
              diags.push(
                err_diag(
                  "MARS-E053",
                  "invalid DrWatt statement digest '" + dig + "'",
                  f.span,
                  qid,
                  "use `sha256-ears-utf8-v1:<64 lowercase hex digits>`",
                ),
              )
            }
            if !ctx.drwatt_entries.is_empty() {
              let entry_opt = match drwatt_by_key.get(pref + "\u0000" + uid) {
                Some(e) => Some(e)
                None => drwatt_by_key.get(uid)
              }
              match entry_opt {
                None =>
                  diags.push(
                    err_diag(
                      "MARS-E054",
                      "covers UID '" +
                      uid +
                      "' not found in DrWatt source manifest",
                      f.span,
                      qid,
                      "verify the UID against the declared `source drwatt` manifest",
                    ),
                  )
                Some(entry) => {
                  // M8: Flag stale-source whenever EITHER live computed statement digest
                  // differs from the row pin OR the manifest's recorded statement_digest
                  // disagrees with the live computed digest!
                  let manifest_stale = entry.manifest_digest != "" &&
                    entry.manifest_digest != entry.statement_digest
                  if entry.statement_digest != dig || manifest_stale {
                    row_stale_source = true
                    if !stale_seen.contains(uid) {
                      stale_seen[uid] = true
                      stale_sources.push(uid)
                    }
                    let detail = if manifest_stale &&
                      entry.statement_digest == dig {
                      "stale-source: DrWatt manifest digest for UID '" +
                      uid +
                      "' (" +
                      entry.id +
                      ") disagrees with computed statement digest: manifest has " +
                      entry.manifest_digest +
                      " but live statement hashes to " +
                      entry.statement_digest
                    } else {
                      "stale-source: DrWatt digest mismatch for UID '" +
                      uid +
                      "' (" +
                      entry.id +
                      "): row pins " +
                      dig +
                      " but source has " +
                      entry.statement_digest
                    }
                    diags.push(
                      err_diag(
                        "MARS-E053",
                        detail,
                        f.span,
                        qid,
                        "review the updated EARS sentence and refresh both source manifest and covers digest",
                      ),
                    )
                  }
                }
              }
            }
          } else {
            for cid in extract_id_list(f.raw_args) {
              let clean_id = strip_delims(cid)
              row_covers.push(clean_id)
              covered_source_keys[pref + "\u0000" + clean_id] = true
              if !markdown_set.contains(pref + clean_id) {
                diags.push(
                  err_diag(
                    "MARS-E055",
                    "covers label '" +
                    clean_id +
                    "' is not declared in any source markdown directive",
                    f.span,
                    qid,
                    "add '" + clean_id + "' to `source markdown ... ids ...`",
                  ),
                )
              }
            }
          }
        "lean" => has_lean_field = true
        "cites" => has_cites = true
        "instantiation" => {
          has_instantiation = true
          if !args.is_empty() {
            let tid = strip_delims(args[0])
            if !ref_exists_in_scope(pref, tid) {
              diags.push(
                err_diag(
                  "MARS-E026",
                  "assumption instantiation target '" + tid + "' not found",
                  f.span,
                  qid,
                  "declare requirement '" +
                  tid +
                  "' relating the assumption to project types",
                ),
              )
            }
          }
        }
        "kind" =>
          if !args.is_empty() {
            has_ev_kind = true
            ev_kind = args[0]
          }
        "label" => if !args.is_empty() { ev_label = args[0] }
        "receipt" => {
          has_receipt = true
          // Expected: receipt "<path>" sha256 "<hex64>" tree "<oid>"
          let receipt_path = if !args.is_empty() {
            strip_delims(args[0])
          } else {
            ""
          }
          let mut found_tree = ""
          for i = 0; i + 1 < args.length(); i = i + 1 {
            if args[i] == "tree" {
              found_tree = strip_delims(args[i + 1])
            }
          }
          if !is_valid_git_oid(found_tree) {
            diags.push(
              err_diag(
                "MARS-E050",
                "receipt tree OID '" +
                found_tree +
                "' must be 40 or 64 lowercase hex digits",
                f.span,
                qid,
                "record the full lowercase Git tree object ID in `receipt \"...\" sha256 \"...\" tree \"<oid>\"`",
              ),
            )
          } else {
            // M6: Require hashed receipt file to contain EXACTLY ONE `TREE <oid>` line matching `found_tree`!
            match lookup_receipt_trees(ctx, pref, receipt_path) {
              Some(rt) => {
                let expected_line = "TREE " + found_tree
                if !rt.exists {
                  diags.push(
                    err_diag(
                      "MARS-E050",
                      "evidence: missing receipt file '" + receipt_path + "'",
                      f.span,
                      qid,
                      "restore the pinned receipt file before checking measured evidence",
                    ),
                  )
                } else if rt.tree_lines.length() != 1 ||
                  rt.tree_lines[0] != expected_line {
                  diags.push(
                    err_diag(
                      "MARS-E050",
                      "evidence: Receipt TREE disagrees with the evidence (expected single line '" +
                      expected_line +
                      "', found " +
                      rt.tree_lines.length().to_string() +
                      " TREE line(s))",
                      f.span,
                      qid,
                      "ensure the hashed receipt contains exactly one `TREE <oid>` line matching the evidence `tree` field",
                    ),
                  )
                }
              }
              None => ()
            }
          }
        }
        "itf" => has_itf = true
        "backs" =>
          for bid in extract_id_list(f.raw_args) {
            ev_backs_ids.push((bid, f.span))
            if !ref_exists_in_scope(pref, bid) {
              diags.push(
                err_diag(
                  "MARS-E040",
                  "evidence backs unknown row '" + bid + "'",
                  f.span,
                  qid,
                  "reference a declared requirement ID in `backs`",
                ),
              )
            }
          }
        "refutes" =>
          if !args.is_empty() {
            let rid = strip_delims(args[0])
            if !ref_exists_in_scope(pref, rid) {
              diags.push(
                err_diag(
                  "MARS-E041",
                  "counterexample refutes unknown row '" + rid + "'",
                  f.span,
                  qid,
                  "reference a declared requirement or statement ID",
                ),
              )
            }
          }
        "conforms" =>
          if !args.is_empty() {
            let qref = pref + strip_delims(args[0])
            if !quint_by_id.contains(qref) {
              diags.push(
                err_diag(
                  "MARS-E042",
                  "conformance evidence references unknown quint block '" +
                  strip_delims(args[0]) +
                  "'",
                  f.span,
                  qid,
                  "declare `quint " +
                  strip_delims(args[0]) +
                  ":` before referencing it in `conforms`",
                ),
              )
            }
          }
        "mode" =>
          if !args.is_empty() {
            has_mode = true
            decl_mode = args[0]
          }
        "bounds" => {
          has_bounds = true
          decl_bounds = parse_bounds_map(f.raw_args)
        }
        "file" => {
          has_q_file = true
          if args.is_empty() || is_blank(strip_delims(args[0])) {
            ev_file_blank = true
          }
        }
        "main" => has_q_main = true
        "version" => has_q_version = true
        "checks" => has_q_checks = true
        "code_pin" =>
          if args.length() >= 4 && args[2] == "symbol" {
            let r_in_sha = if args.length() >= 6 &&
              args[4] == "receipt-input-sha256" {
              strip_delims(args[5])
            } else {
              ""
            }
            code_pins.push(
              (
                strip_delims(args[0]),
                strip_delims(args[1]),
                strip_delims(args[3]),
                r_in_sha,
                f.span,
              ),
            )
          } else {
            diags.push(
              err_diag(
                "MARS-E055",
                "malformed code_pin field in '" + qid + "'",
                f.span,
                qid,
                "use `code_pin \"<path>\" sha256 \"<64-hex>\" symbol \"<sym>\"`",
              ),
            )
          }
        "x-code-pin.file" =>
          if !args.is_empty() {
            x_cp_file = strip_delims(args[0])
            x_cp_span = f.span
          }
        "x-code-pin.sha256" =>
          if !args.is_empty() {
            x_cp_sha = strip_delims(args[0])
            x_cp_span = f.span
          }
        "x-code-pin.symbol" =>
          if !args.is_empty() {
            x_cp_sym = strip_delims(args[0])
            x_cp_span = f.span
          }
        "x-code-pin.receipt-input-sha256" =>
          if !args.is_empty() {
            x_cp_receipt_input_sha = strip_delims(args[0])
            x_cp_span = f.span
          }
        "x-evidence.lane" | "x-lane" =>
          if !args.is_empty() {
            row_lane = strip_delims(args[0])
            row_lane_span = f.span
          }
        "x-moonprove.status" =>
          if !args.is_empty() {
            x_mp_status = strip_delims(args[0])
            x_mp_span = f.span
          }
        "x-moonprove.target" =>
          if !args.is_empty() {
            x_mp_target = strip_delims(args[0])
            x_mp_span = f.span
          }
        "x-consumer.receipt" =>
          if !args.is_empty() {
            x_consumer_receipt_path = strip_delims(args[0])
            x_consumer_receipt_span = f.span
          }
        "x-consumer.receipt-sha256" =>
          if !args.is_empty() {
            x_consumer_receipt_sha256 = strip_delims(args[0])
            x_consumer_receipt_sha_span = f.span
          }
        "x-consumer.base-receipt" =>
          if !args.is_empty() {
            x_consumer_base_receipt_path = strip_delims(args[0])
            x_consumer_base_receipt_span = f.span
          }
        "x-consumer.base-receipt-sha256" =>
          if !args.is_empty() {
            x_consumer_base_receipt_sha256 = strip_delims(args[0])
            x_consumer_base_receipt_sha_span = f.span
          }
        _ => ()
      }
      // Q10-08, Q10-09, Q10-10: Every x-* field MUST be defined in the core MARS
      // grammar or registered by a loaded silverfire-domain-pack/1 (fail-closed).
      if f.key.has_prefix("x-") {
        let raw_ext_val = if !args.is_empty() {
          strip_delims(args[0])
        } else {
          ""
        }
        match pack_reg.check_ext_field(f.key, raw_ext_val, blk.kind) {
          AcceptedCore(_, _) | AcceptedPack(_, _) => ()
          RejectedUnregistered(msg) =>
            diags.push(
              err_diag(
                "MARS-E090",
                msg + " (on '" + qid + "')",
                f.span,
                qid,
                "use a core x-* field or load a silverfire-domain-pack/1 registering '" +
                f.key +
                "' with an explicit type and checking_effect",
              ),
            )
          RejectedInvalidValue(msg) =>
            diags.push(
              err_diag(
                "MARS-E091",
                msg + " (on '" + qid + "')",
                f.span,
                qid,
                "provide a value matching the registered type and allowed block kind for '" +
                f.key +
                "'",
              ),
            )
        }
      }
    }

    // 4. Typed prose cross-references `@row(ID)` & `@ruling(ID)` and over-claim lint
    for note_item in notes {
      let ntxt = note_item.0
      let nspan = note_item.1
      for rid in extract_typed_refs(ntxt, "@row(") {
        if !ref_exists_in_scope(pref, rid) {
          diags.push(
            err_diag(
              "MARS-E030",
              "dangling @row(" + rid + ") reference in note",
              nspan,
              qid,
              "reference an existing local or imported row ID",
            ),
          )
        }
      }
      for rul in extract_typed_refs(ntxt, "@ruling(") {
        if !ruling_ids.contains(pref + rul) {
          diags.push(
            err_diag(
              "MARS-E031",
              "dangling @ruling(" + rul + ") reference in note",
              nspan,
              qid,
              "declare `ruling " + rul + " from \"...\" sha256 \"...\"`",
            ),
          )
        }
      }
      // Over-claim lint: diagnose proof-claim wording without a proof binding
      if proof_kind == "" && blk.kind != "policy" {
        match find_note_overclaim(ntxt) {
          Some(word) =>
            diags.push(
              warn_diag(
                "MARS-W002",
                "non-normative note uses proof-claim wording '" +
                word +
                "' without a matching proof binding",
                nspan,
                qid,
                "remove over-claim wording from `note` or attach an audited `proof` binding",
              ),
            )
          None => ()
        }
      }
    }

    // 5. Mode & bounds validation (for quint and evidence blocks)
    if has_mode {
      let has_ms = find_bound_val(decl_bounds, "max-steps") is Some(_)
      let has_samp = find_bound_val(decl_bounds, "max-samples") is Some(_)
      let has_seed = find_bound_val(decl_bounds, "seed") is Some(_)
      if decl_mode == "bounded" {
        if !has_bounds || !has_ms || has_samp || has_seed {
          diags.push(
            err_diag(
              "MARS-E049",
              "bounded mode requires `bounds { max-steps = N, ... }` without seed or max-samples",
              blk.span,
              qid,
              "provide `max-steps` and omit `max-samples`/`seed` for bounded mode",
            ),
          )
        }
      } else if decl_mode == "exhaustive" {
        if has_ms || has_samp || has_seed {
          diags.push(
            err_diag(
              "MARS-E049",
              "exhaustive mode forbids max-steps, max-samples, and seed in bounds",
              blk.span,
              qid,
              "remove search-limit keys from `bounds` or switch to bounded/simulation mode",
            ),
          )
        }
      } else if decl_mode == "simulation" {
        let samp_ok = match find_bound_val(decl_bounds, "max-samples") {
          Some(v) => v >= 1
          None => false
        }
        if !has_bounds || !has_ms || !has_samp || !samp_ok || !has_seed {
          diags.push(
            err_diag(
              "MARS-E049",
              "simulation mode requires bounds with max-steps, max-samples >= 1, and seed",
              blk.span,
              qid,
              "specify `bounds { max-steps = ..., max-samples = ..., seed = ... }`",
            ),
          )
        }
      }
    }

    // 6. Block-kind specific semantic checks
    if blk.kind == "requirement" {
      if decl_status == "" {
        diags.push(
          err_diag(
            "MARS-E002",
            "requirement '" + qid + "' is missing required `status` field",
            blk.span,
            qid,
            "declare `status open|signature|stubbed|blocked \"...\"`",
          ),
        )
      }
      if proof_kind != "" && decl_status != "stubbed" {
        diags.push(
          err_diag(
            "MARS-E019",
            "only a stubbed requirement may bind a proof (found status '" +
            decl_status +
            "')",
            proof_span,
            qid,
            "change status to `stubbed` or remove the `proof` binding",
          ),
        )
      }
      if has_role_gap && (is_blank(decl_owner) || decl_owner == "unset") {
        diags.push(
          err_diag(
            "MARS-E004",
            "requirement '" +
            qid +
            "' has `role gap` without an identifiable `owner`",
            blk.span,
            qid,
            "add `owner \"<team or maintainer>\"` (cannot be `unset`)",
          ),
        )
      }
      if decl_status == "blocked" &&
        (is_blank(decl_owner) || is_blank(decl_due)) {
        diags.push(
          err_diag(
            "MARS-E005",
            "blocked requirement '" + qid + "' must declare `owner` and `due`",
            blk.span,
            qid,
            "add `owner \"...\"` and `due YYYY-MM-DD` (or `unset` where allowed)",
          ),
        )
      }

      // Check THE presence vs status
      match the_clause {
        None =>
          if !((decl_status == "open" || decl_status == "blocked") &&
            !is_blank(decl_intent)) {
            diags.push(
              err_diag(
                "MARS-E002",
                "requirement '" +
                qid +
                "' requires a `THE` clause (or `status open`/`status blocked` with `intent`)",
                blk.span,
                qid,
                "add `THE `<decl>` SHALL PROVE ...` or `intent \"...\"`",
              ),
            )
          }
        Some(tc) => {
          if tc.is_prose {
            if decl_status != "open" {
              diags.push(
                err_diag(
                  "MARS-E012",
                  "requirement '" +
                  qid +
                  "' has status '" +
                  decl_status +
                  "' which forbids a prose THE object",
                  tc.span,
                  qid,
                  "replace the quoted prose object with a backtick-delimited formal Lean term",
                ),
              )
            } else if has_imperative_prose_verb(tc.object_text) {
              diags.push(
                warn_diag(
                  "MARS-W001",
                  "prose THE object appears imperative rather than truth-valued",
                  tc.span,
                  qid,
                  "rephrase the prose object as a truth-valued statement",
                ),
              )
            }
          }
          if tc.verb == "REFUSE" && tc.has_only && seen_wheres.is_empty() {
            diags.push(
              err_diag(
                "MARS-E017",
                "REFUSE ... ONLY requires at least one named WHERE trigger",
                tc.span,
                qid,
                "declare a `WHERE <trigger> : `<Prop>`` premise or remove `ONLY`",
              ),
            )
          }
          if tc.verb == "CERTIFY" && !has_by {
            diags.push(
              err_diag(
                "MARS-E018",
                "CERTIFY requires a `BY KERNEL`, `BY COMPILER`, or `BY CHECKER` clause",
                tc.span,
                qid,
                "add a `BY` binding for this certification requirement",
              ),
            )
          }
          // Non-vacuity closed-prop check for signature & stubbed rows
          let is_model_inv = proof_kind == "veil" ||
            tc.object_text.has_prefix("holds%")
          if (decl_status == "stubbed" || decl_status == "signature") &&
            tc.verb != "DEFINE" &&
            !has_trivial {
            match
              is_closed_proposition(tc.object_text, where_props, is_model_inv) {
              Some(reason) =>
                diags.push(
                  err_diag(
                    "MARS-E011",
                    "closed-prop rejected on '" + qid + "': " + reason,
                    tc.span,
                    qid,
                    "state a non-trivial proposition over declared subjects or add `trivial \"<reason>\"`",
                  ),
                )
              None => ()
            }
          }
        }
      }

      // `status signature` requires typed `conclusion` (non-closed!)
      if decl_status == "signature" {
        match decl_conclusion {
          None =>
            diags.push(
              err_diag(
                "MARS-E010",
                "requirement '" +
                qid +
                "' with `status signature` requires a typed `conclusion`",
                blk.span,
                qid,
                "add `conclusion `<Prop>`` matching the formal THE object",
              ),
            )
          Some((ctext, cspan)) =>
            if !has_trivial {
              match is_closed_proposition(ctext, where_props, false) {
                Some(reason) =>
                  diags.push(
                    err_diag(
                      "MARS-E011",
                      "closed-prop conclusion rejected on signature row '" +
                      qid +
                      "': " +
                      reason,
                      cspan,
                      qid,
                      "replace the trivial conclusion with the actual formal proposition",
                    ),
                  )
                None => ()
              }
            }
        }
      }

      // `status stubbed` non-vacuity checks: witness + drop for every WHERE
      if decl_status == "stubbed" && !has_trivial {
        let is_define = match the_clause {
          Some(tc) => tc.verb == "DEFINE"
          None => false
        }
        if !is_define {
          let veil_has_witness = if proof_kind == "veil" {
            match quint_by_id.get(proof_quint) {
              Some(qi) => qi.has_witness
              None => false
            }
          } else {
            false
          }
          if !has_witness && !veil_has_witness {
            diags.push(
              err_diag(
                "MARS-E014",
                "stubbed requirement '" +
                qid +
                "' is missing non-vacuity `witness`",
                blk.span,
                qid,
                "declare `witness `<Decl>`` (or a Quint reachability witness, or `trivial \"<reason>\"`)",
              ),
            )
          }
          seen_wheres.each(fn(wname, _) {
            if !seen_drops.contains(wname) {
              diags.push(
                err_diag(
                  "MARS-E015",
                  "stubbed requirement '" +
                  qid +
                  "' is missing `drop " +
                  wname +
                  "` non-vacuity counterexample",
                  blk.span,
                  qid,
                  "add `drop " + wname + " `<Decl>`` or `trivial \"<reason>\"`",
                ),
              )
            }
          })
        }
      }

      // Check every `drop p` refers to an existing WHERE premise
      seen_drops.each(fn(pname, _) {
        if !seen_wheres.contains(pname) {
          diags.push(
            err_diag(
              "MARS-E016",
              "drop references undeclared WHERE premise '" + pname + "'",
              blk.span,
              qid,
              "match `drop` names to declared `WHERE` premises",
            ),
          )
        }
      })

      // Typed USES & subject binding check
      for qu in plain_uses {
        let local_u = if pref != "" && qu.has_prefix(pref) {
          qu[pref.length():].to_owned()
        } else {
          qu
        }
        if !ref_exists_in_scope(pref, local_u) {
          diags.push(
            err_diag(
              "MARS-E021",
              "USES target '" + local_u + "' is not declared",
              blk.span,
              qid,
              "declare requirement '" +
              local_u +
              "' before referencing it in USES",
            ),
          )
          continue
        }
        match block_by_id.get(qu) {
          None => ()
          Some(prb) => {
            let parent_blk = prb.block
            if parent_blk.kind == "evidence" {
              diags.push(
                err_diag(
                  "MARS-E020",
                  "requirement '" +
                  qid +
                  "' cannot USE evidence block '" +
                  qu +
                  "' (evidence never discharges or composes as USES)",
                  blk.span,
                  qid,
                  "use `backs` on the evidence block instead of USES",
                ),
              )
            } else if parent_blk.kind != "requirement" {
              diags.push(
                err_diag(
                  "MARS-E021",
                  "USES target '" +
                  qu +
                  "' has kind '" +
                  parent_blk.kind +
                  "'; expected requirement",
                  blk.span,
                  qid,
                  "use GIVEN for statements/assumptions and USES only for requirements",
                ),
              )
            } else {
              // Check GIVEN leak: parent's GIVEN premises must be in child's GIVEN
              match given_by_id.get(qu) {
                Some(pgivens) =>
                  for pg in pgivens {
                    if !str_in_arr(row_given, pg) {
                      diags.push(
                        err_diag(
                          "MARS-E023",
                          "USES '" +
                          qu +
                          "' omits parent GIVEN premise '" +
                          pg +
                          "'",
                          blk.span,
                          qid,
                          "propagate parent GIVEN premises explicitly on the child requirement",
                        ),
                      )
                    }
                  }
                None => ()
              }
              // Match every parent subject by name+type or explicit `rebinds`
              let p_subs = subjects_by_id.get(qu).unwrap_or([])
              for ps in p_subs {
                let mut matched_rebind : RebindDecl? = None
                for rb_item in rebinds {
                  if rb_item.parent_id == qu && rb_item.parent_var == ps.name {
                    matched_rebind = Some(rb_item)
                    break
                  }
                }
                match matched_rebind {
                  Some(rb_item) => {
                    let local_ty_opt = match
                      seen_subjects.get(rb_item.local_var) {
                      Some(t) => Some(t)
                      None => seen_for_binders.get(rb_item.local_var)
                    }
                    match local_ty_opt {
                      None =>
                        diags.push(
                          err_diag(
                            "MARS-E024",
                            "rebinds '" +
                            qu +
                            "." +
                            ps.name +
                            " to " +
                            rb_item.local_var +
                            "' targets undeclared local subject '" +
                            rb_item.local_var +
                            "'",
                            rb_item.span,
                            qid,
                            "declare `subject " +
                            rb_item.local_var +
                            " : `" +
                            ps.ty +
                            "``",
                          ),
                        )
                      Some(lty) =>
                        if lty != ps.ty {
                          diags.push(
                            err_diag(
                              "MARS-E024",
                              "rebinds '" +
                              qu +
                              "." +
                              ps.name +
                              " to " +
                              rb_item.local_var +
                              "' type mismatch: parent expects `" +
                              ps.ty +
                              "`, local has `" +
                              lty +
                              "`",
                              rb_item.span,
                              qid,
                              "align subject types or state an explicit conversion requirement",
                            ),
                          )
                        }
                    }
                  }
                  None =>
                    match seen_subjects.get(ps.name) {
                      None =>
                        diags.push(
                          err_diag(
                            "MARS-E024",
                            "USES '" +
                            qu +
                            "' requires subject '" +
                            ps.name +
                            " : " +
                            ps.ty +
                            "' on child '" +
                            qid +
                            "' (or explicit `rebinds`)",
                            blk.span,
                            qid,
                            "declare `subject " +
                            ps.name +
                            " : `" +
                            ps.ty +
                            "`` or `rebinds " +
                            local_u +
                            "." +
                            ps.name +
                            " to <local> \"<reason>\"`",
                          ),
                        )
                      Some(cty) =>
                        if cty != ps.ty {
                          diags.push(
                            err_diag(
                              "MARS-E024",
                              "USES '" +
                              qu +
                              "' subject '" +
                              ps.name +
                              "' type mismatch: parent has `" +
                              ps.ty +
                              "`, child has `" +
                              cty +
                              "`",
                              blk.span,
                              qid,
                              "align the subject types between parent and child",
                            ),
                          )
                        }
                    }
                }
              }
            }
          }
        }
      }

      // Reject stray rebinds whose parent is not in USES/GIVEN or whose var is not a parent subject
      for rb_item in rebinds {
        if !str_in_arr(row_uses, rb_item.parent_id) &&
          !str_in_arr(row_given, rb_item.parent_id) {
          diags.push(
            err_diag(
              "MARS-E025",
              "rebinds references '" +
              rb_item.parent_id +
              "' which is not in USES or GIVEN",
              rb_item.span,
              qid,
              "add '" +
              rb_item.parent_id +
              "' to USES/GIVEN or remove the stray rebinds",
            ),
          )
        } else {
          let p_subs = subjects_by_id.get(rb_item.parent_id).unwrap_or([])
          let mut found_ps = false
          for ps in p_subs {
            if ps.name == rb_item.parent_var {
              found_ps = true
            }
          }
          if !found_ps {
            diags.push(
              err_diag(
                "MARS-E025",
                "rebinds references unknown subject '" +
                rb_item.parent_var +
                "' on parent '" +
                rb_item.parent_id +
                "'",
                rb_item.span,
                qid,
                "check parent subject variable names",
              ),
            )
          }
        }
      }

      // MARS 1.1: USES ANY groups (disjunction; leak passes when one member passes)
      for grp in uses_any_groups {
        let mut any_leak_ok = false
        let mut fewest_missing = 1073741824
        let mut fewest_member = ""
        let seen_grp : Map[String, Bool] = Map([])
        for m in grp {
          if seen_grp.contains(m) {
            diags.push(
              err_diag(
                "MARS-E075",
                "USES ANY member '" + m + "' is repeated in one group",
                blk.span,
                qid,
                "list each member once per group",
              ),
            )
          }
          seen_grp[m] = true
          if str_in_arr(plain_uses, m) {
            diags.push(
              err_diag(
                "MARS-E075",
                "USES ANY member '" + m + "' also appears in a plain USES",
                blk.span,
                qid,
                "use either plain USES or one USES ANY group per member",
              ),
            )
          }
          match block_by_id.get(m) {
            Some(mrb) =>
              if mrb.block.kind != "requirement" {
                diags.push(
                  err_diag(
                    "MARS-E075",
                    "USES ANY member '" +
                    m +
                    "' has kind '" +
                    mrb.block.kind +
                    "'; expected requirement",
                    blk.span,
                    qid,
                    "USES ANY members must be requirements",
                  ),
                )
              }
            None =>
              diags.push(
                err_diag(
                  "MARS-E075",
                  "USES ANY member '" + m + "' is not declared",
                  blk.span,
                  qid,
                  "declare each USES ANY member as a requirement",
                ),
              )
          }
          let mut missing = 0
          match given_by_id.get(m) {
            Some(pgivens) =>
              for pg in pgivens {
                if !str_in_arr(row_given, pg) {
                  missing = missing + 1
                }
              }
            None => ()
          }
          if missing == 0 {
            any_leak_ok = true
          }
          if missing < fewest_missing {
            fewest_missing = missing
            fewest_member = m
          }
        }
        if !grp.is_empty() && !any_leak_ok {
          diags.push(
            err_diag(
              "MARS-E075",
              "USES ANY group on '" +
              qid +
              "' has no member passing the premise-leak rule; fewest missing premises on '" +
              fewest_member +
              "'",
              blk.span,
              qid,
              "add the GIVEN premises of one member to this row",
            ),
          )
        }
      }
      // MARS 1.1: rebinds to a term (GIVEN parents only)
      for rb_item in rebinds {
        let lv = rb_item.local_var
        let is_term = lv.contains(" ") ||
          lv.contains("+") ||
          lv.contains("-") ||
          lv.contains("*") ||
          lv.contains("(")
        if is_term {
          if !str_in_arr(row_given, rb_item.parent_id) {
            diags.push(
              err_diag(
                "MARS-E074",
                "rebinds '" +
                rb_item.parent_id +
                "." +
                rb_item.parent_var +
                "' to a term is allowed only for a GIVEN parent",
                rb_item.span,
                qid,
                "use a term target only when the parent is GIVEN, not USES",
              ),
            )
          }
          for tok in lv.split(" ") {
            let t = tok.trim().to_owned()
            if t != "" &&
              t != "+" &&
              t != "-" &&
              t != "*" &&
              t != "(" &&
              t != ")" &&
              !seen_subjects.contains(t) &&
              !seen_for_binders.contains(t) {
              let mut all_digits = true
              for ch in t {
                if ch < '0' || ch > '9' {
                  all_digits = false
                }
              }
              if !all_digits && !t.has_prefix("Nat.") {
                diags.push(
                  err_diag(
                    "MARS-E074",
                    "rebinds term mentions '" +
                    t +
                    "' which is not a subject or FOR binder of '" +
                    qid +
                    "'",
                    rb_item.span,
                    qid,
                    "mention only subjects and FOR ALL binders in the term",
                  ),
                )
              }
            }
          }
        }
      }

      // Quint / Veil 3-level scope enforcement on `proof veil`
      if proof_kind == "veil" && proof_quint != "" {
        if decl_scope == "implementation" {
          diags.push(
            err_diag(
              "MARS-E047",
              "proof veil on '" +
              qid +
              "' cannot discharge `scope implementation` (Veil proofs are level-2 model scope only)",
              proof_span,
              qid,
              "set `scope model` on the Veil row and add a separate `scope implementation` row with `USES`",
            ),
          )
        }
        if decl_scope == "" {
          decl_scope = "model"
        }
        match quint_by_id.get(proof_quint) {
          None =>
            diags.push(
              err_diag(
                "MARS-E043",
                "proof veil references unknown quint block '" +
                proof_quint +
                "'",
                proof_span,
                qid,
                "declare `quint " + proof_quint + ":` before referencing it",
              ),
            )
          Some(qi) => {
            if !qi.has_ir || !qi.has_proofs {
              diags.push(
                err_diag(
                  "MARS-E044",
                  "quint block '" +
                  proof_quint +
                  "' referenced by `proof veil` must pin both `ir` and `proofs`",
                  proof_span,
                  qid,
                  "add `ir \"...\" sha256 \"...\"` and `proofs \"...\" sha256 \"...\"` to quint " +
                  proof_quint,
                ),
              )
            }
            if !str_in_arr(qi.checks, proof_inv) {
              diags.push(
                err_diag(
                  "MARS-E045",
                  "invariant '" +
                  proof_inv +
                  "' is not listed in quint '" +
                  proof_quint +
                  "' `checks`",
                  proof_span,
                  qid,
                  "add '" + proof_inv + "' to `checks` in quint " + proof_quint,
                ),
              )
            }
            // A Veil row must state exactly the invariant its proof discharges,
            // and the quint block's `models` map must send that invariant to this row.
            let expected_obj = "holds% " + proof_inv
            match the_clause {
              Some(tc) => {
                let got = normalize_ws(strip_delims(tc.object_text))
                if got != expected_obj {
                  diags.push(
                    err_diag(
                      "MARS-E068",
                      "proof veil on '" +
                      qid +
                      "' discharges `" +
                      expected_obj +
                      "` but THE states `" +
                      got +
                      "`",
                      proof_span,
                      qid,
                      "set THE to `" +
                      expected_obj +
                      "` or bind the proof of the stated invariant",
                    ),
                  )
                }
              }
              None => ()
            }
            let mut inv_mapped = false
            let mut inv_mapped_here = false
            for mp in qi.models {
              if mp.0 == proof_inv {
                inv_mapped = true
                if mp.1 == qid {
                  inv_mapped_here = true
                }
              }
            }
            if inv_mapped && !inv_mapped_here {
              diags.push(
                err_diag(
                  "MARS-E068",
                  "quint '" +
                  proof_quint +
                  "' maps invariant '" +
                  proof_inv +
                  "' to another row, not '" +
                  qid +
                  "'",
                  proof_span,
                  qid,
                  "fix the `models " +
                  proof_inv +
                  " <Row>` line or the `proof veil` invariant",
                ),
              )
            }
            if !ctx.quint_symbols.is_empty() {
              let mut found_sym = false
              for pair in ctx.quint_symbols {
                if (pair.0 == qi.main_mod || pair.0 == qi.id) &&
                  pair.1 == proof_inv {
                  found_sym = true
                  break
                }
              }
              if !found_sym {
                diags.push(
                  err_diag(
                    "MARS-E046",
                    "invariant '" +
                    proof_inv +
                    "' not found in Quint IR symbols for module '" +
                    qi.main_mod +
                    "'",
                    proof_span,
                    qid,
                    "verify the predicate name exists in the compiled Quint IR",
                  ),
                )
              }
            }
          }
        }
      }
      if decl_scope == "" {
        // MARS 1.1 proof transfer: mathematical (Lean/Veil-bound) rows
        // default to model scope; explicit implementation rows stay owed.
        decl_scope = if strict_transfer &&
          (proof_kind == "lean" || proof_kind == "veil") {
          "model"
        } else {
          "implementation"
        }
      }
      // Code-pin enforcement (`code_pin` and `x-code-pin.{file,sha256,symbol,receipt-input-sha256}`) for Level 3 rows
      if x_cp_file != "" || x_cp_sha != "" || x_cp_sym != "" {
        if x_cp_file == "" || x_cp_sha == "" || x_cp_sym == "" {
          diags.push(
            err_diag(
              "MARS-E055",
              "incomplete x-code-pin metadata on '" +
              qid +
              "': require x-code-pin.file, x-code-pin.sha256, and x-code-pin.symbol together",
              x_cp_span,
              qid,
              "provide all three x-code-pin.{file,sha256,symbol} fields or use `code_pin \"<path>\" sha256 \"<64-hex>\" symbol \"<sym>\"`",
            ),
          )
        } else {
          let _ = verify_artifact_freshness_prefixed(
            ctx, pref, x_cp_file, x_cp_sha, x_cp_span, qid, diags,
          )
          code_pins.push(
            (x_cp_file, x_cp_sha, x_cp_sym, x_cp_receipt_input_sha, x_cp_span),
          )
        }
      }
      // Collect receipt paths cited by this row (direct impl proof receipt + backing evidence blocks)
      let cited_receipt_paths : Array[String] = []
      if proof_receipt_path != "" {
        cited_receipt_paths.push(proof_receipt_path)
      }
      match backed_by_ev.get(qid) {
        Some(ev_list) =>
          for ev in ev_list {
            for rp in ev.2 {
              cited_receipt_paths.push(rp)
            }
          }
        None => ()
      }
      for cp in code_pins {
        let cp_path = cp.0
        let cp_sha = cp.1
        let cp_sym = cp.2
        let cp_rec_in_sha = cp.3
        let cp_span = cp.4
        if decl_scope != "implementation" {
          diags.push(
            err_diag(
              "MARS-E055",
              "code_pin on '" +
              qid +
              "' is only allowed on `scope implementation` rows (found `scope " +
              decl_scope +
              "`)",
              cp_span,
              qid,
              "move code_pin to a `scope implementation` Level 3 row",
            ),
          )
        } else if cp_path == "" || cp_sym == "" {
          diags.push(
            err_diag(
              "MARS-E055",
              "code_pin on '" +
              qid +
              "' requires non-empty file path and symbol",
              cp_span,
              qid,
              "specify both a source path and symbol name",
            ),
          )
        } else {
          match lookup_code_pin_file(ctx, pref, cp_path) {
            Some(cf) =>
              if cf.exists {
                match
                  verify_source_symbol_in_file(cp_path, cf.content, cp_sym) {
                  Matched(_) => ()
                  NotFound =>
                    diags.push(
                      err_diag(
                        "MARS-E056",
                        "code_pin symbol '" +
                        cp_sym +
                        "' not found as a declaration in pinned file '" +
                        cp_path +
                        "'",
                        cp_span,
                        qid,
                        "name an actual function, method, struct, enum, type, let/const, theorem, or def declaration (comments and strings are ignored)",
                      ),
                    )
                  Ambiguous(cands) => {
                    let sb = StringBuilder()
                    for ci = 0; ci < cands.length(); ci = ci + 1 {
                      if ci > 0 {
                        sb.write_string(", ")
                      }
                      sb.write_string(cands[ci])
                    }
                    diags.push(
                      err_diag(
                        "MARS-E056",
                        "code_pin symbol '" +
                        cp_sym +
                        "' is ambiguous in pinned file '" +
                        cp_path +
                        "' (matches: " +
                        sb.to_string() +
                        ")",
                        cp_span,
                        qid,
                        "disambiguate using a qualified `Type::method` symbol name",
                      ),
                    )
                  }
                }
              }
            None =>
              if ctx.check_fresh {
                // Only emit missing symbol content error if file digest itself wasn't already missing
                match lookup_file_digest_prefixed(ctx, pref, cp_path) {
                  Some(fd) if fd.exists =>
                    diags.push(
                      err_diag(
                        "MARS-E056",
                        "fresh check could not read code_pin file '" +
                        cp_path +
                        "' to verify symbol '" +
                        cp_sym +
                        "'",
                        cp_span,
                        qid,
                        "supply the pinned file contents in CheckContext.code_pin_files",
                      ),
                    )
                  _ => ()
                }
              }
          }
          // B5 receipt-input-sha256 & cited-receipt source-digest binding
          if cp_rec_in_sha != "" {
            if !is_lower_hex(cp_rec_in_sha, 64) {
              diags.push(
                err_diag(
                  "MARS-E052",
                  "code_pin receipt-input-sha256 for '" +
                  cp_path +
                  "' has invalid SHA-256 hex digest",
                  cp_span,
                  qid,
                  "provide exactly 64 lowercase hexadecimal digits",
                ),
              )
            } else {
              let mut matched_agg = false
              for rpath in cited_receipt_paths {
                match lookup_receipt_info(ctx, pref, rpath) {
                  Some(ri) if ri.exists =>
                    if (
                        ri.source_digest != "" &&
                        cp_rec_in_sha == ri.source_digest
                      ) ||
                      (
                        ri.candidate_digest != "" &&
                        cp_rec_in_sha == ri.candidate_digest
                      ) {
                      matched_agg = true
                    }
                  _ => ()
                }
              }
              if !matched_agg && cp_rec_in_sha != cp_sha {
                diags.push(
                  err_diag(
                    "MARS-E052",
                    "code_pin receipt-input-sha256 (" +
                    cp_rec_in_sha +
                    ") does not match code_pin sha256 (" +
                    cp_sha +
                    ") for '" +
                    cp_path +
                    "'; hash-only re-pinning cannot clear a stale receipt",
                    cp_span,
                    qid,
                    "regenerate the backing receipt against the current source bytes and update both digests",
                  ),
                )
              }
            }
          }
          if ctx.check_fresh {
            for rpath in cited_receipt_paths {
              match lookup_receipt_info(ctx, pref, rpath) {
                Some(ri) if ri.exists => {
                  // 1. Per-file production_sources / files / target_path digest binding
                  for ps in ri.production_sources {
                    if paths_refer_to_same_file(cp_path, ps.0) &&
                      ps.1 != "" &&
                      ps.1 != cp_sha {
                      diags.push(
                        err_diag(
                          "MARS-E052",
                          "code_pin digest for '" +
                          cp_path +
                          "' (" +
                          cp_sha +
                          ") does not match cited receipt '" +
                          rpath +
                          "' recorded source digest (" +
                          ps.1 +
                          "); hash-only re-pinning cannot clear a stale receipt",
                          cp_span,
                          qid,
                          "regenerate '" +
                          rpath +
                          "' against the updated source file",
                        ),
                      )
                    }
                  }
                  // 2. Canonical source_digest manifest binding (e.g. CT receipt covering cp_path)
                  let mut covers_cp = false
                  for csf in ri.canonical_source_files {
                    if paths_refer_to_same_file(cp_path, csf) {
                      covers_cp = true
                      break
                    }
                  }
                  if covers_cp &&
                    ri.source_digest != "" &&
                    ri.computed_source_digest != "" &&
                    ri.computed_source_digest != ri.source_digest {
                    diags.push(
                      err_diag(
                        "MARS-E052",
                        "cited receipt '" +
                        rpath +
                        "' source_digest (" +
                        ri.source_digest +
                        ") does not match live disk sources (" +
                        ri.computed_source_digest +
                        ") covering code_pin '" +
                        cp_path +
                        "'",
                        cp_span,
                        qid,
                        "regenerate '" +
                        rpath +
                        "' instead of hash-only re-pinning",
                      ),
                    )
                  }
                  // 3. ProofReceipt candidate_digest binding when cp_path belongs to that package
                  let mut in_cand_pkg = ri.candidate_files.is_empty()
                  for cf_path in ri.candidate_files {
                    if paths_refer_to_same_file(cp_path, cf_path) {
                      in_cand_pkg = true
                      break
                    }
                  }
                  if in_cand_pkg &&
                    ri.candidate_digest != "" &&
                    ri.computed_candidate_digest != "" &&
                    ri.computed_candidate_digest != ri.candidate_digest {
                    diags.push(
                      err_diag(
                        "MARS-E052",
                        "cited receipt '" +
                        rpath +
                        "' candidate_digest (" +
                        ri.candidate_digest +
                        ") does not match live package sources (" +
                        ri.computed_candidate_digest +
                        ") for code_pin '" +
                        cp_path +
                        "'",
                        cp_span,
                        qid,
                        "regenerate proof receipt '" +
                        rpath +
                        "' with `mars1 prove-receipt`",
                      ),
                    )
                  }
                }
                _ => ()
              }
            }
          }
        }
      }
      // C7 #3: Unwaived implementation MUST row with no backing evidence, proof, or gap-waiver
      if decl_scope == "implementation" &&
        decl_priority == "MUST" &&
        decl_status != "blocked" &&
        proof_kind == "" &&
        !row_has_gap_waiver &&
        !non_upgradable_ids.contains(qid) {
        let ev_list = backed_by_ev.get(qid).unwrap_or([])
        if ev_list.is_empty() && (row_lane != "" || ctx.strict_lattice) {
          diags.push(
            err_diag(
              "MARS-E063",
              "unwaived implementation MUST row '" +
              qid +
              "' has no backing evidence, proof, or gap-waiver",
              blk.span,
              qid,
              "back '" +
              qid +
              "' from an evidence block, add a `proof` binding, mark `status blocked`, or record `gap-waiver \"<reason>\"`",
            ),
          )
        }
      }
      // Q10-06: Enforce domain-specific TrustAssumption rules strictly from loaded domain packs.
      if decl_status != "blocked" &&
        !row_has_gap_waiver &&
        !non_upgradable_ids.contains(qid) {
        for rule in pack_reg.trust_assumption_rules {
          let rkey = pref + "\u0000" + rule.rule_id
          let req_assumptions = pack_assumptions_by_key.get(rkey).unwrap_or([])
          if req_assumptions.is_empty() {
            continue
          }
          let mut target_matches = false
          for tl in rule.target_lanes {
            if row_lane == tl {
              target_matches = true
              break
            }
          }
          if !target_matches {
            for ts in rule.target_id_substrings {
              if blk.id.contains(ts) {
                target_matches = true
                break
              }
            }
          }
          if target_matches {
            let mut has_required = false
            for g in row_given {
              for ra in req_assumptions {
                if g == ra {
                  has_required = true
                  break
                }
              }
              if has_required {
                break
              }
            }
            if !has_required {
              let hint_str = if rule.hint != "" {
                rule.hint
              } else {
                "add `GIVEN " + req_assumptions[0] + "`"
              }
              diags.push(
                err_diag(
                  rule.diagnostic_code,
                  rule.message + " (row '" + qid + "')",
                  blk.span,
                  qid,
                  hint_str,
                ),
              )
            }
          }
        }
      }
      // Structural validation for `x-moonprove.{status,target}` metadata.
      // MARS 1.1: a written verdict is an error; target alone is complete.
      let mod11 = docs_by_prefix[pref].lang_version == "1.1"
      if mod11 && x_mp_status != "" {
        diags.push(
          err_diag(
            "MARS-E081",
            "x-moonprove.status is a computed verdict in mars 1.1 and must not be written on '" +
            qid +
            "'",
            x_mp_span,
            qid,
            "remove `x-moonprove.status`; keep only `x-moonprove.target`",
          ),
        )
      }
      if !mod11 && (x_mp_status != "" || x_mp_target != "") {
        if x_mp_status == "" || x_mp_target == "" {
          diags.push(
            err_diag(
              "MARS-E057",
              "incomplete x-moonprove metadata on '" +
              qid +
              "': require both x-moonprove.status and x-moonprove.target",
              x_mp_span,
              qid,
              "declare both `x-moonprove.status` and `x-moonprove.target`",
            ),
          )
        } else if !is_valid_evidence_vocab(x_mp_status) {
          diags.push(
            err_diag(
              "MARS-E057",
              "invalid x-moonprove.status '" +
              x_mp_status +
              "' on '" +
              qid +
              "'",
              x_mp_span,
              qid,
              "use one of the 10 evidence vocabulary values (proved, passed, failed, disproved, counterexample, timeout, unknown, unsupported, cancelled, tool-error)",
            ),
          )
        }
      }
    } else if blk.kind == "statement" {
      if decl_status == "" || !has_lean_field {
        diags.push(
          err_diag(
            "MARS-E002",
            "statement '" + qid + "' requires both `status` and `lean` fields",
            blk.span,
            qid,
            "add `status open|claimed|assumed|proved|refuted` and `lean `<Prop>``",
          ),
        )
      }
      if (decl_status == "proved" || decl_status == "refuted") &&
        proof_kind == "" {
        diags.push(
          err_diag(
            "MARS-E014",
            "statement '" +
            qid +
            "' with status '" +
            decl_status +
            "' requires a `proof lean` binding",
            blk.span,
            qid,
            "attach `proof lean `<Decl>`` or change status to `open`/`assumed`",
          ),
        )
      }
      if decl_scope == "" {
        decl_scope = if strict_transfer && !is_impl_proof_lane(proof_kind) {
          "model"
        } else {
          "implementation"
        }
      }
    } else if blk.kind == "assumption" {
      if !has_cites || !has_instantiation {
        diags.push(
          err_diag(
            "MARS-E002",
            "assumption '" + qid + "' requires `cites` and `instantiation`",
            blk.span,
            qid,
            "declare publication `cites` and `instantiation <req_id>`",
          ),
        )
      }
      if decl_scope == "" {
        decl_scope = "implementation"
      }
    } else if blk.kind == "quint" {
      if !has_q_file ||
        !has_q_main ||
        !has_q_version ||
        !has_q_checks ||
        !has_mode {
        diags.push(
          err_diag(
            "MARS-E002",
            "quint block '" +
            qid +
            "' requires file, main, version, checks, and mode",
            blk.span,
            qid,
            "supply all five mandatory quint metadata fields",
          ),
        )
      }
      match quint_by_id.get(qid) {
        Some(qi) => {
          for mp in qi.models {
            if !str_in_arr(qi.checks, mp.0) {
              diags.push(
                err_diag(
                  "MARS-E045",
                  "models predicate '" + mp.0 + "' is not in `checks`",
                  blk.span,
                  qid,
                  "add '" + mp.0 + "' to `checks`",
                ),
              )
            }
            let local_m = if pref != "" && mp.1.has_prefix(pref) {
              mp.1[pref.length():].to_owned()
            } else {
              mp.1
            }
            if !ref_exists_in_scope(pref, local_m) {
              diags.push(
                err_diag(
                  "MARS-E043",
                  "models target row '" + local_m + "' is not declared",
                  blk.span,
                  qid,
                  "declare requirement '" + local_m + "'",
                ),
              )
            }
          }
          for conj in qi.conjunctions {
            let agg = conj.0
            let members = conj.1
            let cspan = conj.2
            if !str_in_arr(qi.checks, agg) {
              diags.push(
                err_diag(
                  "MARS-E048",
                  "conjunction aggregate '" + agg + "' must appear in `checks`",
                  cspan,
                  qid,
                  "add '" + agg + "' to `checks`",
                ),
              )
            }
            if members.length() < 2 {
              diags.push(
                err_diag(
                  "MARS-E048",
                  "conjunction '" +
                  agg +
                  "' requires at least two distinct member invariants",
                  cspan,
                  qid,
                  "list at least two member invariants from `checks`",
                ),
              )
            }
            let seen_m : Map[String, Bool] = Map([])
            for m in members {
              if seen_m.contains(m) {
                diags.push(
                  err_diag(
                    "MARS-E048",
                    "duplicate member '" + m + "' in conjunction '" + agg + "'",
                    cspan,
                    qid,
                    "remove duplicate invariant names from conjunction",
                  ),
                )
              } else {
                seen_m[m] = true
              }
              if !str_in_arr(qi.checks, m) {
                diags.push(
                  err_diag(
                    "MARS-E048",
                    "conjunction member '" + m + "' is not in `checks`",
                    cspan,
                    qid,
                    "list '" + m + "' in `checks`",
                  ),
                )
              }
            }
            let mut has_model_row = false
            for mp in qi.models {
              if mp.0 == agg {
                has_model_row = true
              }
            }
            if !has_model_row {
              diags.push(
                err_diag(
                  "MARS-E048",
                  "conjunction '" +
                  agg +
                  "' requires a `models " +
                  agg +
                  " <Row>` mapping",
                  cspan,
                  qid,
                  "add `models " + agg + " <RequirementId>` to quint " + qid,
                ),
              )
            }
          }
        }
        None => ()
      }
      if decl_scope == "" {
        decl_scope = "implementation"
      }
    } else if blk.kind == "evidence" {
      if !has_ev_kind || ev_label == "" {
        diags.push(
          err_diag(
            "MARS-E002",
            "evidence '" + qid + "' requires both `kind` and `label`",
            blk.span,
            qid,
            "declare `kind ...` and `label measured|derived|design|historical`",
          ),
        )
      }
      if ev_label == "measured" && !has_receipt {
        diags.push(
          err_diag(
            "MARS-E050",
            "measured evidence '" +
            qid +
            "' requires a `receipt \"...\" sha256 \"...\" tree \"...\"` field",
            blk.span,
            qid,
            "pin the measured receipt file and Git tree OID, or label as `design`/`historical`",
          ),
        )
      }
      if ev_kind == "counterexample" && !has_itf {
        diags.push(
          err_diag(
            "MARS-E041",
            "counterexample evidence '" +
            qid +
            "' requires an `itf` artifact pin",
            blk.span,
            qid,
            "add `itf \"trace.itf.json\" sha256 \"...\"`",
          ),
        )
      }
      if is_impl_proof_lane(ev_kind) {
        if (!has_receipt && !has_q_file) || ev_file_blank {
          diags.push(
            err_diag(
              "MARS-E058",
              "implementation-proof evidence '" +
              qid +
              "' of kind '" +
              ev_kind +
              "' requires a non-empty pinned `file` or `receipt` artifact",
              blk.span,
              qid,
              "pin `file \"<path>\" sha256 \"<64-hex>\"` or `receipt \"<path>\" sha256 \"<64-hex>\" tree \"<oid>\"`",
            ),
          )
        }
        for pair in ev_backs_ids {
          let target_qid = pref + pair.0
          if non_upgradable_ids.contains(target_qid) {
            diags.push(
              err_diag(
                "MARS-E060",
                "non-upgradable target '" +
                pair.0 +
                "' cannot be backed by implementation-proof evidence '" +
                qid +
                "' (kind '" +
                ev_kind +
                "')",
                pair.1,
                qid,
                "remove non-upgradable row '" + pair.0 + "' from `backs`",
              ),
            )
          }
        }
      }
      // Q10-02, Q10-10: Any non-core `x-*` evidence kind must be registered by a loaded pack.
      if has_ev_kind && ev_kind.has_prefix("x-") {
        let is_core_ev_kind = ev_kind == "x-diffo.campaign" ||
          ev_kind == "x-lean.audit" ||
          ev_kind.has_prefix("x-test.") ||
          ev_kind.has_prefix("x-oracle.")
        if !is_core_ev_kind && pack_reg.lookup_evidence_kind(ev_kind) is None {
          diags.push(
            err_diag(
              "MARS-E090",
              "Q10-02: unregistered domain pack evidence kind '" +
              ev_kind +
              "' on '" +
              qid +
              "'",
              blk.span,
              qid,
              "load a silverfire-domain-pack/1 registering evidence kind '" +
              ev_kind +
              "' mapped to a core Backend",
            ),
          )
        }
      }
      // C7 #2: Evidence kind must be compatible with each backed row's declared lane
      if has_ev_kind {
        let pack_ev_opt = pack_reg.lookup_evidence_kind(ev_kind)
        for pair in ev_backs_ids {
          let target_qid = pref + pair.0
          match row_lane_by_id.get(target_qid) {
            Some(rlane) =>
              if rlane != "" && is_declared_evidence_lane(rlane) {
                if rlane == "NonUpgradableEvidence" {
                  if !is_impl_proof_lane(ev_kind) {
                    diags.push(
                      err_diag(
                        "MARS-E060",
                        "non-upgradable row '" +
                        pair.0 +
                        "' cannot be backed by evidence '" +
                        qid +
                        "' (kind '" +
                        ev_kind +
                        "')",
                        pair.1,
                        qid,
                        "remove non-upgradable row '" +
                        pair.0 +
                        "' from `backs`",
                      ),
                    )
                  }
                } else {
                  let pack_lane_ok = match pack_ev_opt {
                    Some(pek) => pek.compatible_lanes.contains(rlane)
                    None => false
                  }
                  if !pack_lane_ok &&
                    !is_evidence_kind_compatible_with_lane(ev_kind, rlane) {
                    diags.push(
                      err_diag(
                        "MARS-E062",
                        "evidence '" +
                        qid +
                        "' (kind '" +
                        ev_kind +
                        "') is incompatible with row '" +
                        pair.0 +
                        "' declared lane '" +
                        rlane +
                        "'",
                        pair.1,
                        qid,
                        "back '" +
                        pair.0 +
                        "' only from an evidence block whose kind matches lane '" +
                        rlane +
                        "'",
                      ),
                    )
                  }
                }
              }
            None => ()
          }
        }
      }
      if decl_scope == "" {
        decl_scope = "implementation"
      }
    } else if blk.kind == "policy" {
      let mut has_policy_the = false
      for f in blk.fields {
        if f.key == "THE" {
          has_policy_the = true
        }
      }
      if !has_policy_the {
        diags.push(
          err_diag(
            "MARS-E002",
            "policy '" +
            qid +
            "' requires one `THE MODULE SHALL NOT ...` clause",
            blk.span,
            qid,
            "add `THE MODULE SHALL NOT USE ...` or `DECLARE axioms`",
          ),
        )
      }
      decl_scope = "implementation"
    } else if decl_scope == "" {
      decl_scope = "implementation"
    }

    // 6b. Shared implementation-proof lane scope & non-upgradable lattice enforcement
    if is_impl_proof_lane(proof_kind) && decl_scope == "model" {
      diags.push(
        err_diag(
          "MARS-E059",
          "implementation proof lane '" +
          proof_kind +
          "' on '" +
          qid +
          "' cannot discharge `scope model` (implementation-proof lanes are level-3 implementation scope only)",
          proof_span,
          qid,
          "set `scope implementation` on this row or use `proof veil`/`proof lean` for model scope",
        ),
      )
    }
    if proof_kind != "" && non_upgradable_ids.contains(qid) {
      diags.push(
        err_diag(
          "MARS-E060",
          "non-upgradable row '" +
          qid +
          "' cannot be discharged by proof lane '" +
          proof_kind +
          "'",
          proof_span,
          qid,
          "remove `proof` from this NonUpgradableEvidence row (hardness/boundary assumptions remain non-upgradable)",
        ),
      )
    }
    if is_smt_capped_impl_lane(proof_kind) && decl_status == "proved" {
      diags.push(
        err_diag(
          "MARS-E060",
          "non-upgradable lattice violation on '" +
          qid +
          "': SMT/BMC lane '" +
          proof_kind +
          "' is capped at L2 and cannot discharge `status proved`",
          proof_span,
          qid,
          "keep SMT/BMC lane rows at `status stubbed` (L2 evidence) or discharge with a machine-checked Lean proof",
        ),
      )
    }
    if is_impl_proof_lane(proof_kind) && decl_status == "proved" {
      if !has_witness {
        diags.push(
          err_diag(
            "MARS-E014",
            "implementation-proof row '" +
            qid +
            "' with status 'proved' requires a non-empty `witness` control",
            proof_span,
            qid,
            "add `witness `<Decl>`` referencing a verified positive witness",
          ),
        )
      }
      if seen_drops.is_empty() {
        diags.push(
          err_diag(
            "MARS-E015",
            "implementation-proof row '" +
            qid +
            "' with status 'proved' requires at least one non-empty `drop` negative-control",
            proof_span,
            qid,
            "add `drop <premise> `<RefutedControl>`` referencing a verified negative control",
          ),
        )
      }
    }

    // 6c. C7 #1: Declared evidence-lane enum check (`x-evidence.lane` / `x-lane`)
    if row_lane != "" && !is_declared_evidence_lane(row_lane) {
      diags.push(
        err_diag(
          "MARS-E061",
          "undeclared evidence lane '" + row_lane + "' on '" + qid + "'",
          row_lane_span,
          qid,
          "use a declared lane: lean4, moon-prove, quint, llvm-ct-smt, dudect, ct-receipt, oracle-replay, c-asan, c11-asan-canary, native-test, adt-compile-fail, architecture-diagram, cbmc, cryptoline, binsec, saw, lean_bv_decide, NonUpgradableEvidence",
        ),
      )
    }

    // 6d. C7 #4: Verify all `x-*.sha256` / `x-*-sha256` attributes (64-hex + fresh file digest)
    for xpair in extract_x_sha256_pairs(blk) {
      let xkey = xpair.0
      let xpath = xpair.1
      let xsha = xpair.2
      let xspan = xpair.3
      if !is_lower_hex(xsha, 64) {
        diags.push(
          err_diag(
            "MARS-E052",
            "extension digest '" +
            xkey +
            "' on '" +
            qid +
            "' has invalid SHA-256 hex digest",
            xspan,
            qid,
            "provide exactly 64 lowercase hexadecimal digits",
          ),
        )
      } else if xpath != "" {
        let skip_missing_hist = blk.kind == "evidence" &&
          ev_label == "historical" &&
          (match lookup_file_digest_prefixed(ctx, pref, xpath) {
            Some(fd) => !fd.exists
            None => true
          })
        if !skip_missing_hist {
          let _ = verify_artifact_freshness_prefixed(
            ctx, pref, xpath, xsha, xspan, qid, diags,
          )
        }
      }
    }

    // 6d-2. W1-03 (Q02-11): Strictly enforce `x-consumer.receipt-sha256` against
    // actual on-disk SHA-256 of `x-consumer.receipt` (fail closed on missing,
    // malformed, unreadable, or stale digest even without `--fresh`), and enforce
    // `x-consumer.base-receipt-sha256` when `x-consumer.base-receipt` is declared.
    if x_consumer_receipt_path != "" {
      row_has_x_consumer_receipt[qid] = true
      let mut pin_err_msg = ""
      let mut pin_err_span = x_consumer_receipt_span
      if x_consumer_receipt_sha256 == "" {
        pin_err_msg = "x-consumer.receipt '" +
          x_consumer_receipt_path +
          "' requires a matching 64-hex x-consumer.receipt-sha256 pin"
      } else if !is_lower_hex(x_consumer_receipt_sha256, 64) {
        pin_err_msg = "x-consumer.receipt-sha256 for '" +
          x_consumer_receipt_path +
          "' is not a valid 64-char lowercase hex SHA-256 digest"
        pin_err_span = x_consumer_receipt_sha_span
      } else {
        match lookup_file_digest_prefixed(ctx, pref, x_consumer_receipt_path) {
          None => {
            pin_err_msg = "x-consumer.receipt '" +
              x_consumer_receipt_path +
              "' could not be hashed to verify x-consumer.receipt-sha256"
            pin_err_span = x_consumer_receipt_sha_span
          }
          Some(fd) =>
            if !fd.exists {
              pin_err_msg = "pinned x-consumer.receipt '" +
                x_consumer_receipt_path +
                "' is missing on disk"
              pin_err_span = x_consumer_receipt_span
            } else if fd.actual_sha256 != x_consumer_receipt_sha256 {
              pin_err_msg = "x-consumer.receipt-sha256 mismatch for '" +
                x_consumer_receipt_path +
                "': declared " +
                x_consumer_receipt_sha256 +
                " != actual " +
                fd.actual_sha256
              pin_err_span = x_consumer_receipt_sha_span
            }
        }
      }
      if pin_err_msg == "" {
        match lookup_receipt_info(ctx, pref, x_consumer_receipt_path) {
          Some(ri) if ri.exists =>
            if !ri.uses_any_bindings_errors.is_empty() {
              pin_err_msg = "malformed uses_any_bindings in x-consumer.receipt '" +
                x_consumer_receipt_path +
                "': " +
                ri.uses_any_bindings_errors[0]
            } else if ri.consumer_row == "" {
              pin_err_msg = "x-consumer.receipt '" +
                x_consumer_receipt_path +
                "' is missing required non-empty consumer_row binding for '" +
                qid +
                "'"
            } else if ri.consumer_row != qid {
              pin_err_msg = "x-consumer.receipt '" +
                x_consumer_receipt_path +
                "' is bound to consumer_row '" +
                ri.consumer_row +
                "', not '" +
                qid +
                "'"
            } else {
              match ri.q02_receipt {
                Some(qrec) =>
                  if proof_kind == "" {
                    pin_err_msg = "consumer row '" +
                      qid +
                      "' has no declared proof backend for x-consumer.receipt '" +
                      x_consumer_receipt_path +
                      "'"
                  } else if proof_target == "" {
                    pin_err_msg = "consumer row '" +
                      qid +
                      "' has no declared proof target for x-consumer.receipt '" +
                      x_consumer_receipt_path +
                      "'"
                  } else if qrec.read_changed {
                    pin_err_msg = "x-consumer.receipt '" +
                      x_consumer_receipt_path +
                      "' is marked read_changed/stale"
                  } else {
                    let decl_backend = parse_backend_kind(proof_kind)
                    let dir : ProofPolarity = if blk.kind == "statement" &&
                      proof_direction == "REFUTE" {
                      Refute
                    } else {
                      Prove
                    }
                    let (acc_ok, acc_msg) = check_backend_accepts_receipt(
                      decl_backend,
                      dir,
                      qrec,
                      declared_proof_target=proof_target,
                    )
                    if !acc_ok {
                      pin_err_msg = "x-consumer.receipt '" +
                        x_consumer_receipt_path +
                        "' rejected by backend '" +
                        decl_backend.canonical_name() +
                        "': " +
                        acc_msg
                    }
                  }
                None => ()
              }
            }
          _ => ()
        }
      }
      if pin_err_msg != "" {
        row_consumer_receipt_pin_err[qid] = pin_err_msg
        diags.push(
          err_diag(
            "MARS-E087",
            "Q02-11 consumer receipt pin invalid on '" +
            qid +
            "': " +
            pin_err_msg,
            pin_err_span,
            qid,
            "pin x-consumer.receipt with its exact on-disk 64-hex x-consumer.receipt-sha256 digest",
          ),
        )
      }
    } else if x_consumer_receipt_sha256 != "" {
      let msg = "x-consumer.receipt-sha256 declared without companion x-consumer.receipt"
      row_consumer_receipt_pin_err[qid] = msg
      diags.push(
        err_diag(
          "MARS-E087",
          "Q02-11 consumer receipt pin invalid on '" + qid + "': " + msg,
          x_consumer_receipt_sha_span,
          qid,
          "declare x-consumer.receipt alongside x-consumer.receipt-sha256",
        ),
      )
    }
    if x_consumer_base_receipt_path != "" {
      let mut bpin_err = ""
      let mut bpin_span = x_consumer_base_receipt_span
      if x_consumer_base_receipt_sha256 == "" {
        bpin_err = "x-consumer.base-receipt '" +
          x_consumer_base_receipt_path +
          "' requires a matching 64-hex x-consumer.base-receipt-sha256 pin"
      } else if !is_lower_hex(x_consumer_base_receipt_sha256, 64) {
        bpin_err = "x-consumer.base-receipt-sha256 for '" +
          x_consumer_base_receipt_path +
          "' is not a valid 64-char lowercase hex SHA-256 digest"
        bpin_span = x_consumer_base_receipt_sha_span
      } else {
        match
          lookup_file_digest_prefixed(ctx, pref, x_consumer_base_receipt_path) {
          None => {
            bpin_err = "x-consumer.base-receipt '" +
              x_consumer_base_receipt_path +
              "' could not be hashed to verify x-consumer.base-receipt-sha256"
            bpin_span = x_consumer_base_receipt_sha_span
          }
          Some(fd) =>
            if !fd.exists {
              bpin_err = "pinned x-consumer.base-receipt '" +
                x_consumer_base_receipt_path +
                "' is missing on disk"
              bpin_span = x_consumer_base_receipt_span
            } else if fd.actual_sha256 != x_consumer_base_receipt_sha256 {
              bpin_err = "x-consumer.base-receipt-sha256 mismatch for '" +
                x_consumer_base_receipt_path +
                "': declared " +
                x_consumer_base_receipt_sha256 +
                " != actual " +
                fd.actual_sha256
              bpin_span = x_consumer_base_receipt_sha_span
            }
        }
      }
      if bpin_err == "" {
        match lookup_receipt_info(ctx, pref, x_consumer_base_receipt_path) {
          Some(ri) if ri.exists =>
            if ri.consumer_row == "" {
              bpin_err = "x-consumer.base-receipt '" +
                x_consumer_base_receipt_path +
                "' is missing required non-empty consumer_row binding for '" +
                qid +
                "'"
            } else if ri.consumer_row != qid {
              bpin_err = "x-consumer.base-receipt '" +
                x_consumer_base_receipt_path +
                "' is bound to consumer_row '" +
                ri.consumer_row +
                "', not '" +
                qid +
                "'"
            } else {
              match ri.q02_receipt {
                Some(qrec) =>
                  if proof_kind == "" {
                    bpin_err = "row '" +
                      qid +
                      "' has no declared proof backend for x-consumer.base-receipt '" +
                      x_consumer_base_receipt_path +
                      "'"
                  } else if proof_target == "" {
                    bpin_err = "row '" +
                      qid +
                      "' has no declared proof target for x-consumer.base-receipt '" +
                      x_consumer_base_receipt_path +
                      "'"
                  } else if qrec.read_changed {
                    bpin_err = "x-consumer.base-receipt '" +
                      x_consumer_base_receipt_path +
                      "' is marked read_changed/stale"
                  } else {
                    let decl_backend = parse_backend_kind(proof_kind)
                    let dir : ProofPolarity = if blk.kind == "statement" &&
                      proof_direction == "REFUTE" {
                      Refute
                    } else {
                      Prove
                    }
                    let (acc_ok, acc_msg) = check_backend_accepts_receipt(
                      decl_backend,
                      dir,
                      qrec,
                      declared_proof_target=proof_target,
                    )
                    if !acc_ok {
                      bpin_err = "x-consumer.base-receipt '" +
                        x_consumer_base_receipt_path +
                        "' rejected by backend '" +
                        decl_backend.canonical_name() +
                        "': " +
                        acc_msg
                    }
                  }
                None => ()
              }
            }
          _ => ()
        }
      }
      if bpin_err != "" {
        diags.push(
          err_diag(
            "MARS-E087",
            "Q02-11 consumer base receipt pin invalid on '" +
            qid +
            "': " +
            bpin_err,
            bpin_span,
            qid,
            "pin x-consumer.base-receipt with its exact on-disk 64-hex x-consumer.base-receipt-sha256 digest",
          ),
        )
      }
    } else if x_consumer_base_receipt_sha256 != "" {
      diags.push(
        err_diag(
          "MARS-E087",
          "Q02-11 consumer base receipt pin invalid on '" +
          qid +
          "': x-consumer.base-receipt-sha256 declared without companion x-consumer.base-receipt",
          x_consumer_base_receipt_sha_span,
          qid,
          "declare x-consumer.base-receipt alongside x-consumer.base-receipt-sha256",
        ),
      )
    }

    // 6e. C7 #6: Resolve witness & drop control IDs against cited receipt / proof policy / Lean files
    if is_impl_proof_lane(proof_kind) && proof_receipt_path != "" {
      match lookup_receipt_info(ctx, pref, proof_receipt_path) {
        Some(ri) if ri.exists &&
          (!ri.positive_ids.is_empty() || !ri.negative_ids.is_empty()) => {
          if proof_target != "" {
            let mut found_pos = false
            for p in ri.positive_ids {
              if p.0 == proof_target && (p.1 == "proved" || p.1 == "passed") {
                found_pos = true
                break
              }
            }
            if !found_pos {
              diags.push(
                err_diag(
                  "MARS-E064",
                  "proof target ID '" +
                  proof_target +
                  "' on '" +
                  qid +
                  "' not found as a proved positive obligation in receipt '" +
                  proof_receipt_path +
                  "'",
                  proof_span,
                  qid,
                  "cite an existing proved obligation_id from '" +
                  proof_receipt_path +
                  "'",
                ),
              )
            }
          }
          for wd in witness_decls {
            let wid = wd.0
            let wspan = wd.1
            let mut found_w = false
            for p in ri.positive_ids {
              if p.0 == wid && (p.1 == "proved" || p.1 == "passed") {
                found_w = true
                break
              }
            }
            if !found_w {
              diags.push(
                err_diag(
                  "MARS-E064",
                  "witness control ID '" +
                  wid +
                  "' on '" +
                  qid +
                  "' not found as a proved positive obligation in receipt '" +
                  proof_receipt_path +
                  "'",
                  wspan,
                  qid,
                  "cite a real proved obligation_id from '" +
                  proof_receipt_path +
                  "'",
                ),
              )
            }
          }
          for dd in drop_decls {
            let dprem = dd.0
            let did = dd.1
            let dspan = dd.2
            let mut found_d_refuted = false
            let mut found_d_other_status = ""
            for n in ri.negative_ids {
              if n.0 == did {
                if n.1 == "refuted" ||
                  n.1 == "counterexample" ||
                  n.1 == "disproved" {
                  found_d_refuted = true
                  break
                } else {
                  found_d_other_status = n.1
                }
              }
            }
            if !found_d_refuted {
              let msg = if ri.negative_ids.is_empty() {
                "drop control ID '" +
                did +
                "' (premise '" +
                dprem +
                "') on '" +
                qid +
                "' failed: receipt '" +
                proof_receipt_path +
                "' is missing non-empty negative_controls"
              } else if found_d_other_status != "" {
                "drop control ID '" +
                did +
                "' (premise '" +
                dprem +
                "') on '" +
                qid +
                "' is not refuted in receipt '" +
                proof_receipt_path +
                "' (status='" +
                found_d_other_status +
                "')"
              } else {
                "drop control ID '" +
                did +
                "' (premise '" +
                dprem +
                "') on '" +
                qid +
                "' not found as a refuted negative control in receipt '" +
                proof_receipt_path +
                "'"
              }
              diags.push(
                err_diag(
                  "MARS-E064",
                  msg,
                  dspan,
                  qid,
                  "cite a real refuted negative_control obligation_id from '" +
                  proof_receipt_path +
                  "'",
                ),
              )
            }
          }
        }
        _ => ()
      }
    } else if proof_kind == "lean" && !ctx.lean_import_files.is_empty() {
      let mut any_lean_exists = false
      for lf in ctx.lean_import_files {
        if lf.exists {
          any_lean_exists = true
          break
        }
      }
      if any_lean_exists {
        for wd in witness_decls {
          let wid = wd.0
          let wspan = wd.1
          if !wid.contains(" ") && !wid.contains("(") {
            let mut found = false
            for lf in ctx.lean_import_files {
              if lf.exists && lean_file_declares_symbol(lf.content, wid) {
                found = true
                break
              }
            }
            if !found {
              diags.push(
                err_diag(
                  "MARS-E064",
                  "witness declaration '" +
                  wid +
                  "' on '" +
                  qid +
                  "' not found in any pinned lean-import file",
                  wspan,
                  qid,
                  "declare '" + wid + "' in a pinned lean-import Lean file",
                ),
              )
            }
          }
        }
        for dd in drop_decls {
          let dprem = dd.0
          let did = dd.1
          let dspan = dd.2
          if !did.contains(" ") && !did.contains("(") {
            let mut found = false
            for lf in ctx.lean_import_files {
              if lf.exists && lean_file_declares_symbol(lf.content, did) {
                found = true
                break
              }
            }
            if !found {
              diags.push(
                err_diag(
                  "MARS-E064",
                  "drop control declaration '" +
                  did +
                  "' (premise '" +
                  dprem +
                  "') on '" +
                  qid +
                  "' not found in any pinned lean-import file",
                  dspan,
                  qid,
                  "declare '" + did + "' in a pinned lean-import Lean file",
                ),
              )
            }
          }
        }
      }
    }

    // 7. Compute initial row closure label via the ordered 9-test formal classifier
    // (`@proofs.classify_formal_closure_code`, Q02-03/04/05/49/57/58, Erratum E1).
    // M1: NEVER grant proof credit without a current accepted audit receipt!
    let row_had_errors = count_errors(diags) > err_count_before
    let mut row_read_stale = false
    for di = diags_len_before; di < diags.length(); di = di + 1 {
      let d = diags[di]
      if d.code == "MARS-E052" &&
        (d.message.contains("stale") || d.message.contains("does not match")) {
        row_read_stale = true
        break
      }
    }
    let source_or_read_stale = row_stale_source || row_read_stale
    let closure = if blk.kind == "requirement" {
      let is_written_blocked = decl_status == "blocked"
      let is_written_assumed = decl_status == "assumed"
      let has_proof = proof_kind != ""
      let veil_has_witness = proof_kind == "veil" &&
        (match quint_by_id.get(proof_quint) {
          Some(qi) => qi.has_witness
          None => false
        })
      let has_effective_witness = has_witness || veil_has_witness
      let has_any_drop = !seen_drops.is_empty()
      let has_conclusion = decl_conclusion is Some(_)
      let mut has_sanity_binding = false
      let mut missing_sanity_binding = false
      for f in blk.fields {
        if f.key == "sanity" && f.raw_args.length() >= 2 {
          if f.raw_args.length() >= 4 {
            has_sanity_binding = true
          } else {
            missing_sanity_binding = true
          }
        }
      }
      let has_any_binding = has_proof ||
        has_effective_witness ||
        has_any_drop ||
        has_conclusion ||
        has_sanity_binding ||
        decl_status == "signature"
      let is_define = match the_clause {
        Some(tc) => tc.verb == "DEFINE"
        None => false
      }
      let requires_controls = !has_trivial && !is_define
      let missing_witness = requires_controls && !has_effective_witness
      let mut missing_where_drop = false
      if requires_controls {
        seen_wheres.each(fn(wname, _) {
          if !seen_drops.contains(wname) {
            missing_where_drop = true
          }
        })
      }
      let missing_strict_prod = strict_transfer &&
        decl_scope != "model" &&
        (
          decl_scope != "implementation" ||
          proof_kind != "lean" ||
          production_binding(docs_by_prefix[pref], blk) is None
        )
      let missing_required_binding = decl_status != "stubbed" ||
        !has_proof ||
        missing_witness ||
        missing_where_drop ||
        missing_sanity_binding ||
        missing_strict_prod ||
        decl_fidelity == "weakened"
      let has_current_receipt = audited_set.contains(qid) ||
        failed_set.contains(qid)
      let formal_proof_backend = proof_kind == "veil" ||
        proof_kind == "lean" ||
        is_impl_proof_lane(proof_kind)
      let receipt_in_accept_set = audited_set.contains(qid) &&
        !failed_set.contains(qid) &&
        !row_had_errors &&
        formal_proof_backend
      let closed_target_code = if proof_kind == "veil" ||
        decl_scope == "model" {
        2
      } else {
        3
      }
      let code = @proofs.classify_formal_closure_code(
        is_written_blocked,
        is_written_assumed,
        has_any_binding,
        missing_required_binding,
        source_or_read_stale,
        has_current_receipt,
        receipt_in_accept_set,
        false,
        closed_target_code,
      )
      ClosureStatus::from_code(code).to_wire_string()
    } else if blk.kind == "statement" {
      let is_written_blocked = decl_status == "blocked"
      let is_written_assumed = decl_status == "assumed"
      let mod11 = docs_by_prefix[pref].lang_version == "1.1"
      let has_proof = proof_kind != ""
      let has_any_binding = has_proof
      let missing_required_binding = !has_proof ||
        (mod11 && proof_direction == "") ||
        (!mod11 &&
          decl_status == "proved" &&
          strict_transfer &&
          decl_scope != "model")
      let has_current_receipt = audited_set.contains(qid) ||
        failed_set.contains(qid)
      let receipt_in_accept_set = audited_set.contains(qid) &&
        !failed_set.contains(qid) &&
        !row_had_errors
      let closed_target_code = if mod11 || proof_direction != "" {
        if proof_direction == "REFUTE" {
          1
        } else {
          0
        }
      } else if decl_status == "refuted" {
        1
      } else if decl_scope == "model" {
        2
      } else {
        3
      }
      let code = @proofs.classify_formal_closure_code(
        is_written_blocked,
        is_written_assumed,
        has_any_binding,
        missing_required_binding,
        source_or_read_stale,
        has_current_receipt,
        receipt_in_accept_set,
        false,
        closed_target_code,
      )
      ClosureStatus::from_code(code).to_wire_string()
    } else if blk.kind == "assumption" {
      "assumed"
    } else if blk.kind == "evidence" {
      "evidence"
    } else {
      "recorded"
    }

    let backed_ev_kinds : Array[String] = []
    match backed_by_ev.get(qid) {
      Some(ev_list) =>
        for ev in ev_list {
          backed_ev_kinds.push(ev.1)
        }
      None => ()
    }
    let scoring_proof = if strict_transfer &&
      decl_scope == "implementation" &&
      closure != "implementation-proved" {
      ""
    } else {
      proof_kind
    }
    let evidence_level = compute_row_evidence_level(
      blk.kind,
      decl_status,
      closure,
      scoring_proof,
      non_upgradable_ids.contains(qid),
      backed_ev_kinds,
      quint_modeled_rows.contains(qid),
    )

    let eff_hash = if blk.row_hash != "" {
      blk.row_hash
    } else {
      @syntax.canonical_row_hash(blk)
    }

    let consumer_receipt_path = if x_consumer_receipt_path != "" {
      x_consumer_receipt_path
    } else {
      proof_receipt_path
    }
    row_receipt_path_map[qid] = consumer_receipt_path
    row_span_map[qid] = blk.span
    rows.push({
      id: qid,
      local_id: blk.id,
      prefix: pref,
      module_sha256: rb.module_sha256,
      kind: blk.kind,
      status: if decl_status == "" {
        "recorded"
      } else {
        decl_status
      },
      priority: decl_priority,
      scope: decl_scope,
      closure,
      evidence_level,
      row_hash: eff_hash,
      covers: row_covers,
      uses: row_uses,
      uses_any: uses_any_groups,
      selected_uses_any: [],
      given: row_given,
      proof_kind,
      proof_target,
      proof_direction,
      stale_source: row_stale_source,
      has_waiver: row_has_waiver,
    })
  }

  // Build consumer USES ANY receipt bindings lookup from CheckContext (Q02-11).
  let consumer_receipt_bindings_map : Map[String, Array[UsesAnySelection]] = Map(
    [],
  )
  for pair in ctx.consumer_uses_any_receipts {
    consumer_receipt_bindings_map[pair.0] = pair.1
  }
  let reported_uses_any_receipt_err : Map[String, Bool] = Map([])

  // Combined fixed-point loop over:
  // 1) Bottom-up dependency closure propagation (Q02-01, Q02-12, Q02-13, Q02-14)
  // 2) Separate EvidenceLevel USES / USES ANY floor propagation (Q02-06..Q02-10, Q02-15)
  // 3) Q02-11 consumer receipt USES ANY binding validation BEFORE granting credit
  let closure_map : Map[String, String] = Map([])
  let row_by_id : Map[String, RowStatus] = Map([])
  for r in rows {
    closure_map[r.id] = r.closure
    row_by_id[r.id] = r
  }
  let mut outer_changed = true
  let mut outer_guard = 0
  while outer_changed && outer_guard < rows.length() + 2 {
    outer_changed = false
    outer_guard = outer_guard + 1

    let mut changed = true
    let mut iter_guard = 0
    while changed && iter_guard < rows.length() + 2 {
      changed = false
      iter_guard = iter_guard + 1
      for i = 0; i < rows.length(); i = i + 1 {
        let r = rows[i]
        let r_code = match parse_closure_status(r.closure) {
          Some(c) => c.to_code()
          None => 2
        }
        if (r.kind == "requirement" || r.kind == "statement") &&
          @proofs.closure_eligibility_rank(r_code) == 3 {
          let mut dep_unclosed = false
          let any_members : Map[String, Bool] = Map([])
          let consumer_given_set : Map[String, Bool] = Map([])
          for cg in r.given {
            consumer_given_set[cg] = true
          }
          for grp in r.uses_any {
            for m in grp {
              any_members[m] = true
            }
            let mut grp_closed = false
            for m in grp {
              match closure_map.get(m) {
                Some(dc) => {
                  let mcode = match parse_closure_status(dc) {
                    Some(c) => c.to_code()
                    None => 2
                  }
                  let mut all_ext_in_given = true
                  match row_by_id.get(m) {
                    Some(mr) =>
                      for mg in mr.given {
                        if !consumer_given_set.contains(mg) {
                          all_ext_in_given = false
                          break
                        }
                      }
                    None => ()
                  }
                  if @proofs.uses_any_member_qualifies_kernel(
                      mcode, all_ext_in_given,
                    ) {
                    grp_closed = true
                  }
                }
                None => ()
              }
            }
            if !grp_closed {
              dep_unclosed = true
            }
          }
          for u in r.uses {
            if any_members.contains(u) {
              continue
            }
            match closure_map.get(u) {
              Some(dc) => {
                let dcode = match parse_closure_status(dc) {
                  Some(c) => c.to_code()
                  None => 2
                }
                if !@proofs.plain_uses_edge_closed_kernel(dcode) {
                  dep_unclosed = true
                }
              }
              None => ()
            }
          }
          if dep_unclosed {
            let new_closure = ClosureStatus::from_code(
              @proofs.classify_formal_closure_code(
                false, false, true, false, false, true, true, true, 0,
              ),
            ).to_wire_string()
            let new_level = compute_row_evidence_level(
              r.kind,
              r.status,
              new_closure,
              r.proof_kind,
              non_upgradable_ids.contains(r.id),
              [],
              quint_modeled_rows.contains(r.id),
            )
            rows[i] = { ..r, closure: new_closure, evidence_level: new_level }
            closure_map[r.id] = new_closure
            row_by_id[r.id] = rows[i]
            changed = true
          }
        }
      }
    }

    let level_map : Map[String, EvidenceLevel] = Map([])
    let closure_enum_map : Map[String, ClosureStatus] = Map([])
    let ext_prem_map : Map[String, Array[String]] = Map([])
    for r in rows {
      level_map[r.id] = parse_evidence_level(r.evidence_level).unwrap_or(L0)
      closure_enum_map[r.id] = parse_closure_status(r.closure).unwrap_or(Open)
      ext_prem_map[r.id] = r.given
    }
    let mut lvl_changed = true
    let mut lvl_guard = 0
    while lvl_changed && lvl_guard < rows.length() + 2 {
      lvl_changed = false
      lvl_guard = lvl_guard + 1
      for i = 0; i < rows.length(); i = i + 1 {
        let r = rows[i]
        if r.kind != "requirement" && r.kind != "statement" {
          continue
        }
        let any_members : Map[String, Bool] = Map([])
        let selected_groups : Array[UsesAnySelection] = []
        for gi = 0; gi < r.uses_any.length(); gi = gi + 1 {
          let grp = r.uses_any[gi]
          for m in grp {
            any_members[m] = true
          }
          match
            select_uses_any_member(
              gi,
              grp,
              r.given,
              closure_enum_map,
              level_map,
              ext_prem_map,
            ) {
            Some(sel) => selected_groups.push(sel)
            None => ()
          }
        }
        let plain_uses_ids : Array[String] = []
        for u in r.uses {
          if !any_members.contains(u) && level_map.contains(u) {
            plain_uses_ids.push(u)
          }
        }
        let uses_floor = compute_uses_floor(
          plain_uses_ids, selected_groups, level_map,
        )
        let new_lvl_str = compute_row_evidence_level_with_floor(
          r.kind,
          r.status,
          r.closure,
          r.proof_kind,
          non_upgradable_ids.contains(r.id),
          [],
          quint_modeled_rows.contains(r.id),
          uses_floor,
        )
        if new_lvl_str != r.evidence_level ||
          selected_groups != r.selected_uses_any {
          rows[i] = {
            ..r,
            evidence_level: new_lvl_str,
            selected_uses_any: selected_groups,
          }
          level_map[r.id] = parse_evidence_level(new_lvl_str).unwrap_or(L0)
          row_by_id[r.id] = rows[i]
          lvl_changed = true
        }
      }
    }

    // Q02-11: Validate persisted consumer Receipt USES ANY bindings, consumer_row
    // identity, digest pin, and backend verdict BEFORE granting proof credit.
    for i = 0; i < rows.length(); i = i + 1 {
      let r = rows[i]
      if r.kind != "requirement" && r.kind != "statement" {
        continue
      }
      let has_x_cons_rec = row_has_x_consumer_receipt.contains(r.id)
      let has_pin_err = row_consumer_receipt_pin_err.contains(r.id)
      if r.uses_any.is_empty() && !has_x_cons_rec && !has_pin_err {
        continue
      }
      let r_code = match parse_closure_status(r.closure) {
        Some(c) => c.to_code()
        None => 2
      }
      if @proofs.closure_eligibility_rank(r_code) != 3 {
        continue
      }
      let mut receipt_err : String? = match row_consumer_receipt_pin_err.get(r.id) {
        Some(pe) => {
          reported_uses_any_receipt_err[r.id] = true
          Some(pe)
        }
        None => None
      }
      let recorded_bindings : Array[UsesAnySelection] = if receipt_err is Some(_) {
        []
      } else {
        match consumer_receipt_bindings_map.get(r.id) {
          Some(bs) => bs
          None => {
            let rpath = row_receipt_path_map.get(r.id).unwrap_or("")
            if rpath == "" {
              // Q02-11 (strict zero-fallback): the consumer row itself MUST bind its own
              // consumer receipt (`proof ... receipt` or `x-consumer.receipt`); NEVER borrow
              // `uses_any_bindings` from any backing evidence file (even a single one).
              receipt_err = Some(
                "consumer row '" +
                r.id +
                "' declares USES ANY without its own bound consumer receipt (borrowing from backing evidence files is forbidden)",
              )
              []
            } else {
              match lookup_receipt_info(ctx, r.prefix, rpath) {
                Some(ri) if ri.exists =>
                  if !ri.uses_any_bindings_errors.is_empty() {
                    receipt_err = Some(
                      "malformed uses_any_bindings in consumer receipt '" +
                      rpath +
                      "': " +
                      ri.uses_any_bindings_errors[0],
                    )
                    []
                  } else if ri.consumer_row == "" {
                    receipt_err = Some(
                      "consumer receipt '" +
                      rpath +
                      "' is missing required non-empty consumer_row binding for '" +
                      r.id +
                      "'",
                    )
                    []
                  } else if ri.consumer_row != r.id {
                    receipt_err = Some(
                      "consumer receipt '" +
                      rpath +
                      "' is bound to consumer_row '" +
                      ri.consumer_row +
                      "', not '" +
                      r.id +
                      "'",
                    )
                    []
                  } else {
                    match ri.q02_receipt {
                      Some(qrec) => {
                        if r.proof_kind == "" {
                          receipt_err = Some(
                            "consumer row '" +
                            r.id +
                            "' has no declared proof backend for consumer receipt '" +
                            rpath +
                            "'",
                          )
                          []
                        } else if r.proof_target == "" {
                          receipt_err = Some(
                            "consumer row '" +
                            r.id +
                            "' has no declared proof target for consumer receipt '" +
                            rpath +
                            "'",
                          )
                          []
                        } else if qrec.read_changed {
                          receipt_err = Some(
                            "consumer receipt '" +
                            rpath +
                            "' is marked read_changed/stale",
                          )
                          []
                        } else {
                          let decl_backend = parse_backend_kind(r.proof_kind)
                          let dir : ProofPolarity = if r.kind == "statement" &&
                            (r.proof_direction == "REFUTE" ||
                              r.closure == "refuted") {
                            Refute
                          } else {
                            Prove
                          }
                          let (acc_ok, acc_msg) = check_backend_accepts_receipt(
                            decl_backend,
                            dir,
                            qrec,
                            declared_proof_target=r.proof_target,
                          )
                          if !acc_ok {
                            receipt_err = Some(
                              "consumer receipt '" +
                              rpath +
                              "' rejected by backend '" +
                              decl_backend.canonical_name() +
                              "': " +
                              acc_msg,
                            )
                            []
                          } else {
                            ri.uses_any_bindings
                          }
                        }
                      }
                      None => {
                        let mut bad_st = ""
                        for p in ri.positive_ids {
                          if p.1 != "" &&
                            p.1 != "proved" &&
                            p.1 != "passed" &&
                            p.1 != "disproved" {
                            bad_st = p.1
                            break
                          }
                        }
                        if bad_st == "" {
                          for n in ri.negative_ids {
                            if n.1 != "" &&
                              n.1 != "proved" &&
                              n.1 != "passed" &&
                              n.1 != "disproved" {
                              bad_st = n.1
                              break
                            }
                          }
                        }
                        if bad_st != "" {
                          receipt_err = Some(
                            "consumer receipt '" +
                            rpath +
                            "' carries non-passing verdict '" +
                            bad_st +
                            "'",
                          )
                          []
                        } else {
                          ri.uses_any_bindings
                        }
                      }
                    }
                  }
                _ => {
                  receipt_err = Some(
                    "consumer receipt '" + rpath + "' missing or unreadable",
                  )
                  []
                }
              }
            }
          }
        }
      }
      let validation_res : Result[Unit, String] = match receipt_err {
        Some(e) => Err(e)
        None =>
          validate_consumer_uses_any_receipt(
            r.selected_uses_any,
            recorded_bindings,
            closure_enum_map,
          )
      }
      match validation_res {
        Ok(_) => ()
        Err(bind_err) => {
          if !reported_uses_any_receipt_err.contains(r.id) {
            reported_uses_any_receipt_err[r.id] = true
            let sp = row_span_map.get(r.id).unwrap_or(
              @syntax.Span::new(doc.name, 1, 1),
            )
            diags.push(
              err_diag(
                "MARS-E087",
                "Q02-11 consumer receipt USES ANY binding invalid on '" +
                r.id +
                "': " +
                bind_err,
                sp,
                r.id,
                "persist the computed USES ANY group selections (member and premises) on the consumer receipt and verify after JSON round-trip",
              ),
            )
          }
          let failed_closure = ClosureStatus::from_code(
            @proofs.classify_formal_closure_code(
              false, false, true, false, false, true, false, false, 0,
            ),
          ).to_wire_string()
          let failed_level = compute_row_evidence_level(
            r.kind,
            r.status,
            failed_closure,
            r.proof_kind,
            non_upgradable_ids.contains(r.id),
            [],
            quint_modeled_rows.contains(r.id),
          )
          rows[i] = { ..r, closure: failed_closure, evidence_level: failed_level }
          closure_map[r.id] = failed_closure
          closure_enum_map[r.id] = Failed
          level_map[r.id] = L0
          row_by_id[r.id] = rows[i]
          outer_changed = true
        }
      }
    }
  }

  // Trust catalog membership check: every assumed statement/assumption must be
  // explicitly admitted once by a trust block, and any GIVEN assumption must be
  // admitted by one of the consuming row's named trust blocks.
  let allowed_assumed : Map[String, Bool] = Map([])
  let trust_admits_map : Map[String, Array[String]] = Map([])
  for rb in resolved_blocks {
    if rb.block.kind == "trust" {
      let admitted_list : Array[String] = []
      for f in rb.block.fields {
        if f.key == "admits" {
          for aid in extract_id_list(f.raw_args) {
            let qaid = rb.prefix + aid
            admitted_list.push(qaid)
            if allowed_assumed.contains(qaid) {
              diags.push(
                err_diag(
                  "MARS-E029",
                  "trust-catalog: statement or assumption '" +
                  qaid +
                  "' is admitted more than once",
                  f.span,
                  rb.qualified_id,
                  "admit each assumption in at most one trust block",
                ),
              )
            } else {
              allowed_assumed[qaid] = true
            }
          }
        }
      }
      trust_admits_map[rb.qualified_id] = admitted_list
    }
  }
  for rb in resolved_blocks {
    let qid = rb.qualified_id
    let row_admitted : Map[String, Bool] = Map([])
    for f in rb.block.fields {
      if f.key == "trust" {
        for tid in extract_id_list(f.raw_args) {
          let qtid = rb.prefix + tid
          match trust_admits_map.get(qtid) {
            Some(alist) =>
              for a in alist {
                row_admitted[a] = true
              }
            None => ()
          }
        }
      }
    }
    match row_by_id.get(qid) {
      Some(r) => {
        for g in r.given {
          match closure_map.get(g) {
            Some("assumed") =>
              if !row_admitted.contains(g) {
                diags.push(
                  err_diag(
                    "MARS-E029",
                    "trust-catalog: GIVEN assumption '" +
                    g +
                    "' is outside this row's named trust set",
                    rb.block.span,
                    qid,
                    "reference a trust block that `admits " + g + "`",
                  ),
                )
              }
            Some("refuted") =>
              diags.push(
                err_diag(
                  "MARS-E023",
                  "computed refuted statement '" +
                  g +
                  "' cannot serve as a GIVEN premise of '" +
                  qid +
                  "'",
                  rb.block.span,
                  qid,
                  "remove refuted statement '" + g + "' from GIVEN",
                ),
              )
            _ => ()
          }
        }
        if closure_map.get(qid) == Some("assumed") &&
          !allowed_assumed.contains(qid) {
          diags.push(
            err_diag(
              "MARS-E029",
              "trust-catalog: assumption '" +
              qid +
              "' requires an explicit trust catalog entry",
              rb.block.span,
              qid,
              "add a `trust` block with `admits " + rb.local_id + "`",
            ),
          )
        }
      }
      None => ()
    }
  }

  // Q14-19 & Q14-20 (W2-12): Enforce versioned TrustCatalog digest-import & inline-copy rejection
  // BY DEFAULT on Silverfire obligation ledgers (including change-root ledgers and SILVERFIRE.mars),
  // or whenever `strict_trust_catalog` is explicitly requested.
  if trust_catalog_enforcement_required(
      is_silverfire_obligation_ledger(doc),
      ctx.strict_trust_catalog,
      false,
    ) {
    let tc_res = validate_ledger_trust_catalog(doc, ctx)
    if !tc_res.ok {
      for d in tc_res.diagnostics {
        diags.push(d)
      }
    }
  }

  // MARS 1.1 additions (per declaring module; graph toolchain must agree).
  let mut graph_toolchain = ""
  let mut graph_toolchain_span : @syntax.Span? = None
  for pair in all_modules {
    let mpref = pair.0
    let mdoc = pair.1
    let mod11 = mdoc.lang_version == "1.1"
    let lean_aliases : Map[String, Bool] = Map([])
    for dir in mdoc.directives {
      if dir.kind == "lean-import" {
        lean_aliases[dir.alias_name] = true
      }
    }
    let mut tc_count = 0
    for dir in mdoc.directives {
      if dir.kind == "toolchain" {
        tc_count = tc_count + 1
        let v = dir.target_path
        let rest = if v.has_prefix("leanprover/lean4:v") {
          v[18:].to_owned()
        } else {
          ""
        }
        let parts : Array[String] = []
        for pv in rest.split(".") {
          parts.push(pv.to_owned())
        }
        let mut form_ok = rest != "" && parts.length() == 3
        if form_ok {
          for p in parts {
            let pp = match p.split_once("-") {
              Some((a, _)) => a.to_owned()
              None => p
            }
            if pp == "" {
              form_ok = false
            }
            for ch in pp {
              if ch < '0' || ch > '9' {
                form_ok = false
              }
            }
          }
        }
        if !form_ok {
          diags.push(
            err_diag(
              "MARS-E071",
              "toolchain lean '" +
              v +
              "' must have the form leanprover/lean4:vX.Y.Z[-rcN]",
              dir.span,
              "",
              "use `toolchain lean \"leanprover/lean4:v4.36.0\"`",
            ),
          )
        }
        if graph_toolchain == "" {
          graph_toolchain = v
          graph_toolchain_span = Some(dir.span)
        } else if graph_toolchain != v {
          diags.push(
            err_diag(
              "MARS-E071",
              "toolchain lean '" +
              v +
              "' disagrees with the graph toolchain '" +
              graph_toolchain +
              "'",
              dir.span,
              "",
              "declare the same Lean release in every module of the graph",
            ),
          )
        }
      }
    }
    if tc_count > 1 {
      let sp = match graph_toolchain_span {
        Some(s) => s
        None => { file: "", line: 1, col: 1, }
      }
      diags.push(
        err_diag(
          "MARS-E071",
          "module '" + mdoc.name + "' declares `toolchain lean` more than once",
          sp,
          "",
          "keep a single toolchain directive per module",
        ),
      )
    }
    for blk in mdoc.blocks {
      let qid = mpref + blk.id
      // Import-closure clause (check part): listed names are lean-imports.
      if blk.kind == "policy" {
        for f in blk.fields {
          if f.key == "THE" &&
            f.raw_args.length() >= 5 &&
            f.raw_args[2] == "DEPEND" &&
            f.raw_args[3] == "ONLY" {
            let seen_names : Map[String, Bool] = Map([])
            for i = 5; i < f.raw_args.length(); i = i + 1 {
              let nm = f.raw_args[i]
              if nm == "form:policy" {
                continue
              }
              if seen_names.contains(nm) {
                diags.push(
                  err_diag(
                    "MARS-E080",
                    "import-closure clause repeats '" + nm + "'",
                    f.span,
                    qid,
                    "list each lean-import name once",
                  ),
                )
              }
              seen_names[nm] = true
              if !lean_aliases.contains(nm) {
                diags.push(
                  err_diag(
                    "MARS-E080",
                    "import-closure name '" +
                    nm +
                    "' is not a lean-import of this module",
                    f.span,
                    qid,
                    "list only `lean-import` names of the declaring module",
                  ),
                )
              }
            }
          }
        }
      }
      if !mod11 {
        continue
      }
      // Landau scan: informal order notation in any Lean term of the block.
      for f in blk.fields {
        for a in f.raw_args {
          if a.contains("≪") {
            diags.push(
              err_diag(
                "MARS-E076",
                "informal order notation; declare the constant with FOR SOME and state the inequality",
                f.span,
                qid,
                "replace the order glyph with an explicit declared constant",
              ),
            )
          }
          let chars = a.to_array()
          for i = 0; i + 1 < chars.length(); i = i + 1 {
            if chars[i] == 'O' && chars[i + 1] == '(' {
              let prev_ok = if i == 0 {
                false
              } else {
                let p = chars[i - 1]
                (p >= 'a' && p <= 'z') ||
                (p >= 'A' && p <= 'Z') ||
                (p >= '0' && p <= '9') ||
                p == '_' ||
                p == '\'' ||
                p == '.'
              }
              if !prev_ok {
                diags.push(
                  err_diag(
                    "MARS-E076",
                    "informal order notation; declare the constant with FOR SOME and state the inequality",
                    f.span,
                    qid,
                    "replace O(...) with an explicit declared constant",
                  ),
                )
                break
              }
            }
          }
        }
      }
      // Statement status: written proved/refuted and directionless bindings.
      if blk.kind == "statement" {
        let mut st = ""
        let mut has_binding = false
        let mut binding_dir = ""
        for f in blk.fields {
          if f.key == "status" && !f.raw_args.is_empty() {
            st = f.raw_args[0]
          }
          if f.key == "proof" && f.raw_args.length() >= 2 {
            has_binding = true
            if f.raw_args[0] == "PROVE" || f.raw_args[0] == "REFUTE" {
              binding_dir = f.raw_args[0]
            }
          }
        }
        if st == "proved" || st == "refuted" {
          diags.push(
            err_diag(
              "MARS-E077",
              "statement '" +
              qid +
              "' writes status '" +
              st +
              "'; proved and refuted are computed by the audit in mars 1.1",
              blk.span,
              qid,
              "write `status open` with `proof PROVE lean` or `proof REFUTE lean`",
            ),
          )
        }
        if has_binding && binding_dir == "" {
          diags.push(
            err_diag(
              "MARS-E078",
              "statement '" +
              qid +
              "' has a proof binding without an explicit direction in mars 1.1",
              blk.span,
              qid,
              "use `proof PROVE lean `D`` or `proof REFUTE lean `D``",
            ),
          )
        }
        if has_binding &&
          (failed_set.contains(qid) ||
            (!ctx.audited_rows.is_empty() &&
              closure_map.get(qid) == Some("failed"))) {
          diags.push(
            err_diag(
              "MARS-E086",
              "statement '" +
              qid +
              "' has a proof binding that failed the audit; it is failed, not owed",
              blk.span,
              qid,
              "fix the named Lean declaration so its type matches the statement (or its negation for REFUTE)",
            ),
          )
        }
      }
      // Universes: distinct names; each declared name must occur in the row.
      for f in blk.fields {
        if f.key == "universes" {
          let names = extract_id_list(f.raw_args)
          let seen_u : Map[String, Bool] = Map([])
          for nm in names {
            if seen_u.contains(nm) {
              diags.push(
                err_diag(
                  "MARS-E072",
                  "universes on '" + qid + "' repeats level '" + nm + "'",
                  f.span,
                  qid,
                  "declare each universe level once",
                ),
              )
            }
            seen_u[nm] = true
          }
          let mut hay = ""
          for f2 in blk.fields {
            if f2.key != "universes" {
              for a in f2.raw_args {
                hay = hay + " " + a
              }
            }
          }
          let toks : Map[String, Bool] = Map([])
          let mut cur = StringBuilder::StringBuilder()
          for ch in hay {
            if (ch >= 'a' && ch <= 'z') ||
              (ch >= 'A' && ch <= 'Z') ||
              (ch >= '0' && ch <= '9') ||
              ch == '_' ||
              ch == '.' {
              cur.write_char(ch)
            } else if !cur.is_empty() {
              toks[cur.to_string()] = true
              cur = StringBuilder::StringBuilder()
            }
          }
          if !cur.is_empty() {
            toks[cur.to_string()] = true
          }
          for nm in names {
            if !toks.contains(nm) &&
              !toks.contains("Type." + nm) &&
              !hay.contains("." + nm) {
              diags.push(
                err_diag(
                  "MARS-E072",
                  "declared universe level '" +
                  nm +
                  "' does not occur in row '" +
                  qid +
                  "'",
                  f.span,
                  qid,
                  "remove the unused level or use it in the row",
                ),
              )
            }
          }
        }
      }
      // Sanity instances: unique names; proposition is not True.
      if blk.kind == "requirement" {
        let seen_s : Map[String, Bool] = Map([])
        for f in blk.fields {
          if f.key == "sanity" && f.raw_args.length() >= 2 {
            let nm = f.raw_args[0]
            if seen_s.contains(nm) {
              diags.push(
                err_diag(
                  "MARS-E073",
                  "sanity instance '" + nm + "' is repeated on '" + qid + "'",
                  f.span,
                  qid,
                  "give each sanity instance a unique name",
                ),
              )
            }
            seen_s[nm] = true
            let prop = strip_delims(f.raw_args[1])
            if prop == "True" || prop == "⊤" {
              diags.push(
                err_diag(
                  "MARS-E073",
                  "sanity instance '" +
                  nm +
                  "' on '" +
                  qid +
                  "' is definitionally True",
                  f.span,
                  qid,
                  "state a proposition that can fail",
                ),
              )
            }
          }
        }
      }
    }
  }

  // M4: Compute gate sidecar freshness against resolved row hash, defining module hash,
  // and stale-source state!
  let evaluated_gates : Array[GateRecord] = []
  for g in ctx.gates {
    let is_current = match row_by_id.get(g.row) {
      Some(r) =>
        g.module_name == doc.name &&
        g.row_hash == r.row_hash &&
        g.module_sha256 == r.module_sha256 &&
        stale_sources.is_empty()
      None => false
    }
    evaluated_gates.push({
      ..g,
      freshness: if is_current {
        "CURRENT"
      } else {
        "STALE"
      },
    })
  }

  // Compute uncovered sources across BOTH DrWatt & Markdown declarations (root + imported)!
  let uncovered_sources : Array[String] = []
  for src in resolved_sources {
    let spref = if src.module_prefix == "" {
      ""
    } else {
      src.module_prefix + "."
    }
    let skey = spref + "\u0000" + src.uid
    if !covered_source_keys.contains(skey) {
      uncovered_sources.push(src.uid)
    }
  }

  let ok = count_errors(diags) == 0
  {
    doc,
    rows,
    resolved_blocks,
    imported_modules: ctx.imported_modules,
    resolved_sources,
    gates: evaluated_gates,
    audited_rows: ctx.audited_rows,
    diagnostics: diags,
    ok,
    uncovered_sources,
    stale_sources,
  }
}

///|
fn count_errors(diags : Array[@syntax.Diagnostic]) -> Int32 {
  let mut n = 0
  for d in diags {
    if d.severity == "error" {
      n = n + 1
    }
  }
  n
}

///|
/// One exact production declaration from the same pinned input the auditor compiles.
pub fn production_binding(
  doc : @syntax.MarsDocument,
  block : @syntax.Block,
) -> (String, String)? {
  guard block.fields.any(fn(f) {
    f.key == "scope" && f.raw_args == ["implementation"]
  }) else {
    return None
  }
  let pins = block.fields.filter(fn(f) { f.key == "code_pin" })
  guard pins.length() == 1 else { return None }
  let args = pins[0].raw_args
  guard args.length() >= 4 && args[0].has_suffix(".lean") else { return None }
  for d in doc.directives {
    if d.kind == "lean-import" &&
      d.target_path.strip_prefix("./").unwrap_or(d.target_path[:]) ==
      args[0].strip_prefix("./").unwrap_or(args[0][:]) &&
      d.sha256 == args[1] {
      return Some((d.alias_name, args[3]))
    }
  }
  None
}
