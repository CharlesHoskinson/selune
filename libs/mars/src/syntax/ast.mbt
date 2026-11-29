///|
/// Core AST, Diagnostics, Selector Expansion, and Canonical UTF-8 SHA-256 Row Hash
/// for MARS 1.0 (`MARS-MBT-CONTRACT.md`).

///|
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  severity : String
  code : String
  message : String
  span : Span
  block_id : String
  hint : String
}

///|
#derive(Eq, Debug)
pub(all) struct ArtifactRef {
  path : String
  sha256 : String
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct FieldEntry {
  key : String
  raw_args : Array[String]
  raw_tokens : Array[String]
  token_kinds : Array[String]
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct Directive {
  kind : String
  alias_name : String
  target_path : String
  sha256 : String
  identities_path : String
  identities_sha256 : String
  selectors : Array[String]
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct Block {
  kind : String
  id : String
  title : String
  fields : Array[FieldEntry]
  row_hash : String
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct DeltaItem {
  section : String
  block : Block?
  target_id : String
  reason : String
  successor : String
  rename_to : String
  auth_id : String
  auth_sha256 : String
  span : Span
}

///|
#derive(Eq, Debug)
pub(all) struct MarsDocument {
  lang_version : String
  is_delta : Bool
  name : String
  version : String
  source_sha256 : String
  directives : Array[Directive]
  blocks : Array[Block]
  delta_items : Array[DeltaItem]
  diagnostics : Array[Diagnostic]
}

///|
fn json_escape_str(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      '\b' => sb.write_string("\\b")
      '\u000c' => sb.write_string("\\f")
      _ => {
        let code = ch.to_int()
        if code < 0x20 {
          sb.write_string("\\u00")
          sb.write_char(hex_nibble((code >> 4) & 0xF))
          sb.write_char(hex_nibble(code & 0xF))
        } else {
          sb.write_char(ch)
        }
      }
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn hex_nibble(n : Int) -> Char {
  match n {
    0 => '0'
    1 => '1'
    2 => '2'
    3 => '3'
    4 => '4'
    5 => '5'
    6 => '6'
    7 => '7'
    8 => '8'
    9 => '9'
    10 => 'a'
    11 => 'b'
    12 => 'c'
    13 => 'd'
    14 => 'e'
    _ => 'f'
  }
}

///|
///|
/// Return the canonical lexical token array for a field occurrence (matching
/// `mars-graph.v1.schema.json` and the MARS 1.0 canonical row identity).
pub fn field_canonical_tokens(f : FieldEntry) -> Array[String] {
  if !f.raw_tokens.is_empty() {
    return f.raw_tokens
  }
  let out : Array[String] = []
  for a in f.raw_args {
    if !a.has_prefix("form:") {
      out.push(a)
    }
  }
  out
}

///|
/// Determine the canonical `the_form` (`Some("prose")`, `Some("term")`, or `None`)
/// for a MARS 1.0 block per `MARS-1.0-SPEC.md`.
pub fn block_the_form(block : Block) -> String? {
  if block.kind != "requirement" {
    return None
  }
  for f in block.fields {
    if f.key == "THE" {
      if f.token_kinds.length() > 3 {
        if f.token_kinds[3] == "string" {
          return Some("prose")
        } else {
          return Some("term")
        }
      }
      for arg in f.raw_args {
        if arg == "form:string" {
          return Some("prose")
        } else if arg == "form:term" || arg == "form:define" {
          return Some("term")
        }
      }
      if f.raw_args.length() > 3 {
        let obj = f.raw_args[3]
        if obj.length() >= 2 && obj.has_prefix("\"") && obj.has_suffix("\"") {
          return Some("prose")
        }
      }
      return Some("term")
    }
  }
  None
}

///|
fn cmp_lex(a : String, b : String) -> Int {
  let alen = a.length()
  let blen = b.length()
  let min_len = if alen < blen { alen } else { blen }
  for i = 0; i < min_len; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca != cb {
      return ca - cb
    }
  }
  alen - blen
}

///|
/// Canonical UTF-8 SHA-256 row hash (`64 lowercase hex chars`, matching
/// `mars-diagnostic.v1.schema.json`, `mars-graph.v1.schema.json`, and
/// `MARS-1.0-SPEC.md` canonical row identity).
/// Hashes compact UTF-8 JSON with lexicographically sorted keys:
/// `{"fields":{<sorted-field-key>:[[tok,...],...]},"id":...,"kind":...,"the_form":...,"title":...}`.
pub fn canonical_row_hash(block : Block) -> String {
  let groups : Map[String, Array[Array[String]]] = Map([])
  let keys : Array[String] = []
  for f in block.fields {
    let toks = field_canonical_tokens(f)
    match groups.get(f.key) {
      Some(list) => list.push(toks)
      None => {
        keys.push(f.key)
        groups[f.key] = [toks]
      }
    }
  }
  keys.sort_by(cmp_lex)

  let sb = StringBuilder()
  sb.write_string("{\"fields\":{")
  for ki in 0..<keys.length() {
    if ki > 0 {
      sb.write_char(',')
    }
    let k = keys[ki]
    sb.write_string(json_escape_str(k))
    sb.write_char(':')
    sb.write_char('[')
    match groups.get(k) {
      Some(occs) =>
        for oi in 0..<occs.length() {
          if oi > 0 {
            sb.write_char(',')
          }
          let occ = occs[oi]
          sb.write_char('[')
          for ti in 0..<occ.length() {
            if ti > 0 {
              sb.write_char(',')
            }
            sb.write_string(json_escape_str(occ[ti]))
          }
          sb.write_char(']')
        }
      None => ()
    }
    sb.write_char(']')
  }
  sb.write_string("},\"id\":")
  sb.write_string(json_escape_str(block.id))
  sb.write_string(",\"kind\":")
  sb.write_string(json_escape_str(block.kind))
  sb.write_string(",\"the_form\":")
  match block_the_form(block) {
    Some(tf) => sb.write_string(json_escape_str(tf))
    None => sb.write_string("null")
  }
  sb.write_string(",\"title\":")
  sb.write_string(json_escape_str(block.title))
  sb.write_char('}')
  let bytes = @utf8.encode(sb.to_string())
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn find_substring(haystack : String, needle : String) -> Int {
  let h_len = haystack.length()
  let n_len = needle.length()
  if n_len == 0 || n_len > h_len {
    return -1
  }
  for i in 0..<=(h_len - n_len) {
    let mut matched = true
    for j in 0..<n_len {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      return i
    }
  }
  -1
}

///|
fn split_trailing_digits(s : String) -> (String, String) {
  let len = s.length()
  let mut idx = len
  for ;; {
    if idx <= 0 {
      break
    }
    let cu = s.code_unit_at(idx - 1).to_int()
    if cu >= 48 && cu <= 57 {
      idx = idx - 1
    } else {
      break
    }
  }
  (
    s.unsafe_substring(start=0, end=idx),
    s.unsafe_substring(start=idx, end=len),
  )
}

///|
fn parse_decimal_int(digits : String) -> Int? {
  if digits.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in digits {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn format_padded_int(n : Int, width : Int) -> String {
  let raw = n.to_string()
  if raw.length() >= width {
    return raw
  }
  let sb = StringBuilder()
  for _ in 0..<(width - raw.length()) {
    sb.write_char('0')
  }
  sb.write_string(raw)
  sb.to_string()
}

///|
/// Expand a MARS 1.0 source selector per `MARS-1.0-SPEC.md`:
/// - Plain ID (`"R-001"`) -> `["R-001"]`
/// - Inclusive numeric range (`"A-001..A-010"`): requires matching non-digit prefix,
///   matching decimal width, and non-decreasing bounds (`start <= end`); returns `[]` if invalid!
/// - Brace expansion (`"IL-010{A,B}"`): appends each comma-separated suffix verbatim in order.
pub fn expand_selector(sel : String) -> Array[String] {
  let trimmed = sel.trim().to_owned()
  if trimmed.is_empty() {
    return []
  }
  // 1. Brace pattern: prefix{alt1,alt2,...}suffix
  let lbrace = find_substring(trimmed, "{")
  if lbrace >= 0 {
    let rbrace = find_substring(trimmed, "}")
    if rbrace <= lbrace + 1 {
      return []
    }
    let prefix = trimmed.unsafe_substring(start=0, end=lbrace)
    let inner = trimmed.unsafe_substring(start=lbrace + 1, end=rbrace)
    let suffix = trimmed.unsafe_substring(start=rbrace + 1, end=trimmed.length())
    let out : Array[String] = []
    for part_view in inner.split(",") {
      let part = part_view.trim().to_owned()
      if part.is_empty() {
        return []
      }
      let expanded = expand_selector("\{prefix}\{part}\{suffix}")
      for item in expanded {
        out.push(item)
      }
    }
    return out
  }
  // 2. Numeric range: PREFIX<digits>..PREFIX<digits>
  let dotdot = find_substring(trimmed, "..")
  if dotdot >= 0 {
    let lhs = trimmed.unsafe_substring(start=0, end=dotdot)
    let rhs = trimmed.unsafe_substring(start=dotdot + 2, end=trimmed.length())
    if find_substring(rhs, "..") >= 0 {
      return []
    }
    let (l_pref, l_dig) = split_trailing_digits(lhs)
    let (r_pref, r_dig) = split_trailing_digits(rhs)
    if l_pref.is_empty() ||
      l_pref != r_pref ||
      l_dig.is_empty() ||
      l_dig.length() != r_dig.length() {
      return []
    }
    match (parse_decimal_int(l_dig), parse_decimal_int(r_dig)) {
      (Some(start_n), Some(end_n)) => {
        if start_n > end_n || end_n - start_n > 10000 {
          return []
        }
        let width = l_dig.length()
        let out : Array[String] = []
        for n in start_n..<=end_n {
          out.push("\{l_pref}\{format_padded_int(n, width)}")
        }
        return out
      }
      _ => return []
    }
  }
  // 3. Plain identifier
  [trimmed]
}
