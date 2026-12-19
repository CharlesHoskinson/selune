///|
/// RFC 8259-safe JSON string escaping and Draft 2020-12 emitters for MARS 1.0
/// (`mars-diagnostic.v1`, `mars-graph.v1`, `status`, and `mars-gate-sidecar.v1`).

///|
fn hex_digit(n : Int32) -> Char {
  match n & 0x0f {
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
/// Escape a string as a valid RFC 8259 JSON string literal (including quotes).
pub fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    if cp == 0x22 {
      sb.write_string("\\\"")
    } else if cp == 0x5c {
      sb.write_string("\\\\")
    } else if cp == 0x08 {
      sb.write_string("\\b")
    } else if cp == 0x0c {
      sb.write_string("\\f")
    } else if cp == 0x0a {
      sb.write_string("\\n")
    } else if cp == 0x0d {
      sb.write_string("\\r")
    } else if cp == 0x09 {
      sb.write_string("\\t")
    } else if cp < 0x20 {
      sb.write_string("\\u00")
      sb.write_char(hex_digit((cp >> 4) & 0x0f))
      sb.write_char(hex_digit(cp & 0x0f))
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let cp = ch.to_int()
    if cp >= 0x41 && cp <= 0x5a {
      sb.write_char((cp + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 0x41 && cp <= 0x5a) || (cp >= 0x61 && cp <= 0x7a)
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  let cp = ch.to_int()
  cp >= 0x30 && cp <= 0x39
}

///|
fn is_hex_lower_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 0x30 && cp <= 0x39) || (cp >= 0x61 && cp <= 0x66)
}

///|
fn is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    if !is_hex_lower_char(ch) {
      return false
    }
  }
  true
}

///|
fn ensure_hex64(s : String, fallback_seed : String) -> String {
  let cleaned = ascii_lower(strip_delims(s))
  if is_hex64(cleaned) {
    cleaned
  } else {
    sha256_utf8_hex(fallback_seed)
  }
}

///|
fn is_valid_mars_id(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ascii_alpha(ch) {
        return false
      }
      first = false
    } else if !(is_ascii_alpha(ch) ||
      is_ascii_digit(ch) ||
      ch == '_' ||
      ch == '.' ||
      ch == '-') {
      return false
    }
  }
  true
}

///|
fn sanitize_mars_id(s : String, fallback : String) -> String {
  let cleaned = strip_delims(s)
  if is_valid_mars_id(cleaned) {
    cleaned
  } else {
    fallback
  }
}

///|
fn is_valid_uuid4(s : String) -> Bool {
  if s.length() != 36 {
    return false
  }
  let mut idx = 0
  for ch in s {
    if idx == 8 || idx == 13 || idx == 18 || idx == 23 {
      if ch != '-' {
        return false
      }
    } else if idx == 14 {
      if ch != '4' {
        return false
      }
    } else if idx == 19 {
      if ch != '8' && ch != '9' && ch != 'a' && ch != 'b' {
        return false
      }
    } else if !is_hex_lower_char(ch) {
      return false
    }
    idx = idx + 1
  }
  true
}

///|
fn is_valid_ears_digest(s : String) -> Bool {
  let prefix = "sha256-ears-utf8-v1:"
  if s.length() != 84 || !s.has_prefix(prefix) {
    return false
  }
  let hex_part = s[20:].to_owned()
  is_hex64(hex_part)
}

///|
fn is_nonneg_int_no_leading_zero(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  if s == "0" {
    return true
  }
  let mut first = true
  for ch in s {
    if first {
      let cp = ch.to_int()
      if cp < 0x31 || cp > 0x39 {
        return false
      }
      first = false
    } else if !is_ascii_digit(ch) {
      return false
    }
  }
  true
}

///|
fn is_valid_semver(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  // Split optional +build and -prerelease from core major.minor.patch
  let core_and_pre = match s.find("+") {
    Some(i) => s[:i].to_owned()
    None => s
  }
  let core = match core_and_pre.find("-") {
    Some(i) => core_and_pre[:i].to_owned()
    None => core_and_pre
  }
  let parts : Array[String] = []
  for p in core.split(".") {
    parts.push(p.to_owned())
  }
  if parts.length() != 3 {
    return false
  }
  is_nonneg_int_no_leading_zero(parts[0]) &&
  is_nonneg_int_no_leading_zero(parts[1]) &&
  is_nonneg_int_no_leading_zero(parts[2])
}

///|
fn strip_quotes(tok : String) -> String {
  if tok.length() >= 2 && tok.has_prefix("\"") && tok.has_suffix("\"") {
    tok[1:tok.length() - 1].to_owned()
  } else {
    tok
  }
}

///|
fn strip_backticks(tok : String) -> String {
  if tok.length() >= 2 && tok.has_prefix("`") && tok.has_suffix("`") {
    tok[1:tok.length() - 1].to_owned()
  } else {
    tok
  }
}

///|
fn strip_delims(tok : String) -> String {
  if tok.length() >= 2 && tok.has_prefix("\"") && tok.has_suffix("\"") {
    tok[1:tok.length() - 1].to_owned()
  } else if tok.length() >= 2 && tok.has_prefix("`") && tok.has_suffix("`") {
    tok[1:tok.length() - 1].to_owned()
  } else {
    tok
  }
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
        (
          chars[lo] == ' ' ||
          chars[lo] == '\t' ||
          chars[lo] == '\n' ||
          chars[lo] == '\r'
        ) {
    lo = lo + 1
  }
  while hi > lo &&
        (
          chars[hi - 1] == ' ' ||
          chars[hi - 1] == '\t' ||
          chars[hi - 1] == '\n' ||
          chars[hi - 1] == '\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn normalize_severity(sev : String) -> String {
  let low = ascii_lower(trim_ascii(sev))
  match low {
    "error" => "error"
    "warning" | "warn" => "warning"
    "info" => "info"
    _ => "error"
  }
}

///|
fn write_json_string_array(sb : StringBuilder, arr : Array[String]) -> Unit {
  sb.write_char('[')
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(arr[i]))
  }
  sb.write_char(']')
}

///|
fn push_unique_str(
  arr : Array[String],
  seen : Map[String, Bool],
  val : String,
) -> Unit {
  if !seen.contains(val) {
    seen[val] = true
    arr.push(val)
  }
}

///|
fn extract_id_tokens(args : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for raw in args {
    for part in raw.split(",") {
      let tok = trim_ascii(strip_delims(part.to_owned()))
      if tok != "" && tok != "," {
        out.push(tok)
      }
    }
  }
  out
}

///|
fn first_field(block : @syntax.Block, key : String) -> @syntax.FieldEntry? {
  for f in block.fields {
    if f.key == key {
      return Some(f)
    }
  }
  None
}

///|
fn all_fields(block : @syntax.Block, key : String) -> Array[@syntax.FieldEntry] {
  let out : Array[@syntax.FieldEntry] = []
  for f in block.fields {
    if f.key == key {
      out.push(f)
    }
  }
  out
}

///|
fn field_scalar(block : @syntax.Block, key : String) -> String? {
  match first_field(block, key) {
    Some(f) =>
      if f.raw_args.length() > 0 {
        Some(strip_delims(f.raw_args[0]))
      } else {
        None
      }
    None => None
  }
}

///|
/// Distinguish `THE ... SHALL <verb> <term>` (`"term"`) from
/// `THE ... SHALL <verb> "<prose>"` (`"prose"`), or `None` (JSON `null`).
fn detect_the_form(block : @syntax.Block) -> String? {
  @syntax.block_the_form(block)
}

///|
fn normalize_block_kind(k : String) -> String {
  match k {
    "requirement"
    | "statement"
    | "assumption"
    | "trust"
    | "policy"
    | "evidence"
    | "quint"
    | "constants" => k
    _ => "requirement"
  }
}

///|
fn normalize_priority(p : String) -> String {
  match p {
    "MUST" | "SHOULD" | "MAY" => p
    _ => "MUST"
  }
}

///|
fn normalize_scope(s : String, block : @syntax.Block) -> String {
  match s {
    "model" | "implementation" => s
    _ =>
      match field_scalar(block, "scope") {
        Some("model") => "model"
        Some("implementation") => "implementation"
        _ =>
          match first_field(block, "proof") {
            Some(pf) =>
              if pf.raw_args.length() > 0 && pf.raw_args[0] == "veil" {
                "model"
              } else {
                "implementation"
              }
            None => "implementation"
          }
      }
  }
}

///|
fn is_graph_status_enum(s : String) -> Bool {
  match s {
    "open"
    | "owed"
    | "blocked"
    | "stale-source"
    | "not-audited"
    | "model-proved"
    | "implementation-proved"
    | "evidence"
    | "assumed"
    | "refuted"
    | "recorded"
    | "proved"
    | "failed" => true
    _ => false
  }
}

///|
fn compute_graph_status(
  block : @syntax.Block,
  rs : @checker.RowStatus?,
  scope : String,
) -> String {
  match rs {
    Some(r) => {
      if is_graph_status_enum(r.closure) {
        return r.closure
      }
      if r.stale_source || r.status == "stale-source" {
        return "stale-source"
      }
      if r.closure == "closed" || r.closure == "proved" {
        return if scope == "model" {
          "model-proved"
        } else {
          "implementation-proved"
        }
      }
      if is_graph_status_enum(r.status) {
        return r.status
      }
      match block.kind {
        "evidence" => "evidence"
        "assumption" => "assumed"
        "trust" | "constants" | "quint" | "policy" => "recorded"
        "statement" =>
          match r.status {
            "assumed" => "assumed"
            "refuted" => "refuted"
            "proved" => "owed"
            _ => "open"
          }
        _ =>
          match r.status {
            "blocked" => "blocked"
            "signature" | "stubbed" => "owed"
            "proved" =>
              if scope == "model" {
                "model-proved"
              } else {
                "implementation-proved"
              }
            _ => "open"
          }
      }
    }
    None =>
      match block.kind {
        "evidence" => "evidence"
        "assumption" => "assumed"
        "trust" | "constants" | "quint" | "policy" => "recorded"
        "statement" =>
          match field_scalar(block, "status") {
            Some("assumed") => "assumed"
            Some("refuted") => "refuted"
            Some("proved") => "owed"
            _ => "open"
          }
        _ =>
          match field_scalar(block, "status") {
            Some("blocked") => "blocked"
            Some("signature") | Some("stubbed") => "owed"
            _ => "open"
          }
      }
  }
}

///|
fn compute_module_sha256(doc : @syntax.MarsDocument) -> String {
  if is_hex64(doc.source_sha256) {
    return doc.source_sha256
  }
  let sb = StringBuilder()
  sb.write_string("mars:")
  sb.write_string(doc.lang_version)
  sb.write_string("\nmodule:")
  sb.write_string(doc.name)
  sb.write_string("\nversion:")
  sb.write_string(doc.version)
  for b in doc.blocks {
    sb.write_string("\nblk:")
    sb.write_string(b.kind)
    sb.write_char('|')
    sb.write_string(b.id)
    sb.write_char('|')
    let rh = if is_hex64(b.row_hash) {
      b.row_hash
    } else {
      @syntax.canonical_row_hash(b)
    }
    sb.write_string(rh)
  }
  sha256_utf8_hex(sb.to_string())
}

///|
fn resolved_blocks_for(
  res : @checker.CheckResult,
) -> Array[@checker.ResolvedBlock] {
  if !res.resolved_blocks.is_empty() {
    return res.resolved_blocks
  }
  let mod_sha = compute_module_sha256(res.doc)
  let out : Array[@checker.ResolvedBlock] = []
  for b in res.doc.blocks {
    out.push({
      qualified_id: b.id,
      local_id: b.id,
      prefix: "",
      module_name: res.doc.name,
      module_sha256: mod_sha,
      block: b,
    })
  }
  out
}

///|
fn extract_inline_refs(text : String, tag : String) -> Array[String] {
  let out : Array[String] = []
  let needle = "@" + tag + "("
  let nlen = needle.length()
  let mut cursor = text
  while true {
    match cursor.find(needle) {
      None => break
      Some(pos) => {
        let rest = cursor[pos + nlen:].to_owned()
        match rest.find(")") {
          None => break
          Some(end_pos) => {
            let ref_id = trim_ascii(rest[:end_pos].to_owned())
            if ref_id != "" {
              out.push(ref_id)
            }
            cursor = rest[end_pos + 1:].to_owned()
          }
        }
      }
    }
  }
  out
}

///|
fn push_unique_edge(
  edges : Array[(String, String, String)],
  seen : Map[String, Bool],
  from_id : String,
  kind : String,
  to_id : String,
) -> Unit {
  if !(is_valid_mars_id(from_id) &&
    is_valid_mars_id(kind) &&
    is_valid_mars_id(to_id)) {
    return
  }
  let key = from_id + "\u0000" + kind + "\u0000" + to_id
  if !seen.contains(key) {
    seen[key] = true
    edges.push((from_id, kind, to_id))
  }
}

///|
/// Emit diagnostics JSON strictly conforming to `mars-diagnostic.v1.schema.json`.
/// Guarantees `allOf` invariant: `ok == true` iff no diagnostic has `severity == "error"`.
pub fn emit_diagnostics_json(
  diags : Array[@syntax.Diagnostic],
  campaigns~ : Map[String, Json] = Map([]),
) -> String {
  let mut has_error = false
  for d in diags {
    if normalize_severity(d.severity) == "error" {
      has_error = true
    }
  }
  let ok = !has_error
  let sb = StringBuilder()
  sb.write_string("{\"ok\":")
  sb.write_string(if ok { "true" } else { "false" })
  sb.write_string(",\"diagnostics\":[")
  for i = 0; i < diags.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let d = diags[i]
    let file_str = if d.span.file.length() > 0 {
      d.span.file
    } else {
      "<input>"
    }
    let line_num = if d.span.line >= 1 { d.span.line } else { 1 }
    let col_num = if d.span.col >= 1 { d.span.col } else { 1 }
    let code_str = if d.code.length() > 0 { d.code } else { "diagnostic" }
    let sev_str = normalize_severity(d.severity)
    let msg_str = if d.message.length() > 0 {
      d.message
    } else {
      "Diagnostic reported."
    }
    let hint_str = if d.hint.length() > 0 {
      d.hint
    } else {
      "Inspect the reported MARS construct and resolve the violation."
    }
    sb.write_string("{\"file\":")
    sb.write_string(json_escape(file_str))
    sb.write_string(",\"line\":")
    sb.write_string(line_num.to_string())
    sb.write_string(",\"col\":")
    sb.write_string(col_num.to_string())
    sb.write_string(",\"code\":")
    sb.write_string(json_escape(code_str))
    sb.write_string(",\"block\":")
    if d.block_id.length() > 0 {
      sb.write_string(json_escape(d.block_id))
    } else {
      sb.write_string("null")
    }
    sb.write_string(",\"severity\":")
    sb.write_string(json_escape(sev_str))
    sb.write_string(",\"message\":")
    sb.write_string(json_escape(msg_str))
    sb.write_string(",\"hint\":")
    sb.write_string(json_escape(hint_str))
    sb.write_char('}')
  }
  sb.write_char(']')
  if !campaigns.is_empty() {
    sb.write_string(",\"diffo\":")
    sb.write_string(Json::object(campaigns).stringify())
  }
  sb.write_char('}')
  sb.to_string()
}

///|
/// Emit resolved module graph JSON strictly conforming to `mars-graph.v1.schema.json`.
pub fn emit_graph_json(res : @checker.CheckResult) -> String {
  let doc = res.doc
  let mod_name = sanitize_mars_id(doc.name, "UnnamedModule")
  let mod_ver = if is_valid_semver(doc.version) { doc.version } else { "0.0.0" }
  let root_mod_sha = compute_module_sha256(doc)
  let rblocks = resolved_blocks_for(res)

  // Map RowStatus by qualified block ID
  let row_status_map : Map[String, @checker.RowStatus] = Map([])
  for r in res.rows {
    row_status_map[r.id] = r
  }

  // Known qualified block IDs & ruling IDs
  let block_ids : Map[String, Bool] = Map([])
  for rb in rblocks {
    block_ids[rb.qualified_id] = true
  }
  let ruling_ids : Map[String, Bool] = Map([])
  let imports_out : Array[(String, String, String, String)] = []
  let rulings_out : Array[(String, String, String)] = []
  let mut drwatt_path = "requirements.json"
  let mut markdown_path = "requirements.md"

  // Sources: (module_prefix, path, label, uid, digest_opt)
  let sources_out : Array[(String, String, String, String, String?)] = []
  let seen_sources : Map[String, Bool] = Map([])

  // M2: Emit imports with real declared module names (not aliases!) from resolved imported_modules.
  if !res.imported_modules.is_empty() {
    for im in res.imported_modules {
      let alias_id = sanitize_mars_id(im.alias_name, "Imported")
      let real_mod = sanitize_mars_id(im.module_name, alias_id)
      let sha_str = ensure_hex64(
        im.sha256,
        "import:" + alias_id + ":" + im.declared_path,
      )
      imports_out.push((alias_id, real_mod, im.declared_path, sha_str))
    }
  } else {
    for d in doc.directives {
      if d.kind == "import" {
        let alias_id = sanitize_mars_id(d.alias_name, "Imported")
        let path_str = if d.target_path.length() > 0 {
          strip_delims(d.target_path)
        } else {
          alias_id + ".mars"
        }
        let sha_str = ensure_hex64(
          d.sha256,
          "import:" + alias_id + ":" + path_str,
        )
        imports_out.push((alias_id, alias_id, path_str, sha_str))
      }
    }
  }

  // Collect rulings across root + imported modules.
  let all_mod_dirs : Array[(String, Array[@syntax.Directive])] = [
    ("", doc.directives),
  ]
  for im in res.imported_modules {
    all_mod_dirs.push((im.prefix, im.doc.directives))
  }
  for md_pair in all_mod_dirs {
    let pref = md_pair.0
    for d in md_pair.1 {
      if d.kind == "ruling" {
        let rid = sanitize_mars_id(pref + d.alias_name, "Ruling")
        let path_str = if d.target_path.length() > 0 {
          strip_delims(d.target_path)
        } else {
          rid + ".md"
        }
        let sha_str = ensure_hex64(d.sha256, "ruling:" + rid + ":" + path_str)
        ruling_ids[rid] = true
        rulings_out.push((rid, path_str, sha_str))
      } else if d.kind == "source-drwatt" ||
        (d.kind == "source" && d.alias_name == "drwatt") {
        if pref == "" && d.target_path.length() > 0 {
          drwatt_path = strip_delims(d.target_path)
        }
      } else if d.kind == "source-markdown" ||
        (d.kind == "source" && d.alias_name == "markdown") {
        if pref == "" && d.target_path.length() > 0 {
          markdown_path = strip_delims(d.target_path)
        }
      }
    }
  }

  // Seed sources from resolved_sources (covers both DrWatt & Markdown across root + imports).
  if !res.resolved_sources.is_empty() {
    for src in res.resolved_sources {
      let skey = src.module_prefix + "\u0000" + src.uid
      if !seen_sources.contains(skey) {
        seen_sources[skey] = true
        sources_out.push(
          (src.module_prefix, src.path, src.label, src.uid, src.digest),
        )
      }
    }
  } else {
    for d in doc.directives {
      if d.kind == "source-markdown" ||
        (d.kind == "source" && d.alias_name == "markdown") {
        let p = if d.target_path.length() > 0 {
          strip_delims(d.target_path)
        } else {
          "requirements.md"
        }
        for raw_sel in d.selectors {
          let sel = trim_ascii(strip_delims(raw_sel))
          if sel == "" || sel == "," {
            continue
          }
          let expanded = @syntax.expand_selector(sel)
          for item in expanded {
            let id_clean = trim_ascii(item)
            let skey = "\u0000" + id_clean
            if is_valid_mars_id(id_clean) && !seen_sources.contains(skey) {
              seen_sources[skey] = true
              sources_out.push(("", p, id_clean, id_clean, None))
            }
          }
        }
      }
    }
  }

  // Build rows and collect edges + covered sources across ALL resolved blocks!
  let edges_out : Array[(String, String, String)] = []
  let seen_edges : Map[String, Bool] = Map([])
  let sb = StringBuilder()
  sb.write_string("{\"schema_version\":1,\"module\":")
  sb.write_string(json_escape(mod_name))
  sb.write_string(",\"version\":")
  sb.write_string(json_escape(mod_ver))

  // imports
  sb.write_string(",\"imports\":[")
  for i = 0; i < imports_out.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let imp = imports_out[i]
    sb.write_string("{\"alias\":")
    sb.write_string(json_escape(imp.0))
    sb.write_string(",\"module\":")
    sb.write_string(json_escape(imp.1))
    sb.write_string(",\"path\":")
    sb.write_string(json_escape(imp.2))
    sb.write_string(",\"sha256\":")
    sb.write_string(json_escape(imp.3))
    sb.write_char('}')
  }
  sb.write_char(']')

  // rows
  sb.write_string(",\"rows\":[")
  for bi = 0; bi < rblocks.length(); bi = bi + 1 {
    if bi > 0 {
      sb.write_char(',')
    }
    let rb = rblocks[bi]
    let b = rb.block
    let pref = rb.prefix
    let row_id = sanitize_mars_id(rb.qualified_id, "Row_" + bi.to_string())
    let local_id = sanitize_mars_id(rb.local_id, row_id)
    let row_mod_sha = if is_hex64(rb.module_sha256) {
      rb.module_sha256
    } else {
      root_mod_sha
    }
    let rs = row_status_map.get(rb.qualified_id)
    let kind_str = normalize_block_kind(b.kind)
    let the_form = detect_the_form(b)
    let hash_str = if is_hex64(b.row_hash) {
      b.row_hash
    } else {
      let computed = @syntax.canonical_row_hash(b)
      ensure_hex64(computed, kind_str + ":" + local_id)
    }
    let priority_str = match rs {
      Some(r) =>
        if r.priority.length() > 0 {
          normalize_priority(r.priority)
        } else {
          match field_scalar(b, "priority") {
            Some(p) => normalize_priority(p)
            None => "MUST"
          }
        }
      None =>
        match field_scalar(b, "priority") {
          Some(p) => normalize_priority(p)
          None => "MUST"
        }
    }
    let scope_str = match rs {
      Some(r) => normalize_scope(r.scope, b)
      None => normalize_scope("", b)
    }
    let status_str = compute_graph_status(b, rs, scope_str)

    // Group block.fields by sorted key using exact canonical lexical tokens (M3!).
    let field_keys : Array[String] = []
    let field_groups : Map[String, Array[Array[String]]] = Map([])
    for f in b.fields {
      let toks = @syntax.field_canonical_tokens(f)
      match field_groups.get(f.key) {
        Some(list) => list.push(toks)
        None => {
          field_keys.push(f.key)
          field_groups[f.key] = [toks]
        }
      }
    }
    field_keys.sort_by(fn(a, b) {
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
    })

    // Extract qualified uses
    let uses_list : Array[String] = []
    let seen_uses : Map[String, Bool] = Map([])
    match rs {
      Some(r) =>
        for u in r.uses {
          let cleaned = trim_ascii(strip_delims(u))
          if is_valid_mars_id(cleaned) {
            push_unique_str(uses_list, seen_uses, cleaned)
          }
        }
      None =>
        for uf in all_fields(b, "USES") {
          for u in extract_id_tokens(uf.raw_args) {
            let qu = pref + u
            if is_valid_mars_id(qu) {
              push_unique_str(uses_list, seen_uses, qu)
            }
          }
        }
    }

    // Extract covers satisfying $defs/cover oneOf
    let covers_list : Array[(String, String?)] = []
    let seen_covers : Map[String, Bool] = Map([])
    let pref_clean = if pref.has_suffix(".") {
      pref[0:pref.length() - 1].to_owned()
    } else {
      pref
    }
    for cf in all_fields(b, "covers") {
      let args = cf.raw_args
      if args.length() >= 3 && args[1] == "digest" {
        let uid = ascii_lower(strip_delims(args[0]))
        let dig = strip_delims(args[2])
        if is_valid_uuid4(uid) && is_valid_ears_digest(dig) {
          if !seen_covers.contains(uid) {
            seen_covers[uid] = true
            covers_list.push((uid, Some(dig)))
          }
          let skey = pref_clean + "\u0000" + uid
          if !seen_sources.contains(skey) {
            seen_sources[skey] = true
            let lbl = "src-" + uid
            sources_out.push((pref_clean, drwatt_path, lbl, uid, Some(dig)))
          }
        }
      } else {
        for tok in extract_id_tokens(args) {
          let expanded = @syntax.expand_selector(tok)
          for id_item in expanded {
            let cid = trim_ascii(id_item)
            if is_valid_mars_id(cid) {
              if !seen_covers.contains(cid) {
                seen_covers[cid] = true
                covers_list.push((cid, None))
              }
              let skey = pref_clean + "\u0000" + cid
              if !seen_sources.contains(skey) {
                seen_sources[skey] = true
                sources_out.push((pref_clean, markdown_path, cid, cid, None))
              }
            }
          }
        }
      }
    }

    // Collect qualified graph edges for this resolved block
    for u in uses_list {
      push_unique_edge(edges_out, seen_edges, row_id, "uses", u)
    }
    for gf in all_fields(b, "GIVEN") {
      for target in extract_id_tokens(gf.raw_args) {
        push_unique_edge(edges_out, seen_edges, row_id, "given", pref + target)
      }
    }
    for tf in all_fields(b, "trust") {
      for target in extract_id_tokens(tf.raw_args) {
        push_unique_edge(edges_out, seen_edges, row_id, "trust", pref + target)
      }
    }
    for wf in all_fields(b, "waiver") {
      for target in extract_id_tokens(wf.raw_args) {
        push_unique_edge(edges_out, seen_edges, row_id, "waiver", pref + target)
      }
    }
    for af in all_fields(b, "admits") {
      for target in extract_id_tokens(af.raw_args) {
        push_unique_edge(edges_out, seen_edges, row_id, "admits", pref + target)
      }
    }
    for inf in all_fields(b, "instantiation") {
      for target in extract_id_tokens(inf.raw_args) {
        push_unique_edge(
          edges_out,
          seen_edges,
          row_id,
          "instantiation",
          pref + target,
        )
      }
    }
    for mf in all_fields(b, "models") {
      if mf.raw_args.length() >= 2 {
        let target = strip_delims(mf.raw_args[1])
        push_unique_edge(edges_out, seen_edges, row_id, "models", pref + target)
      }
    }
    for pf in all_fields(b, "proof") {
      if pf.raw_args.length() >= 5 && pf.raw_args[0] == "veil" {
        for k = 0; k + 1 < pf.raw_args.length(); k = k + 1 {
          if pf.raw_args[k] == "quint" {
            let q_id = strip_delims(pf.raw_args[k + 1])
            push_unique_edge(
              edges_out,
              seen_edges,
              row_id,
              "proof",
              pref + q_id,
            )
            break
          }
        }
      }
    }
    for bf in all_fields(b, "backs") {
      for target in extract_id_tokens(bf.raw_args) {
        push_unique_edge(edges_out, seen_edges, row_id, "backs", pref + target)
      }
    }
    for rf in all_fields(b, "refutes") {
      for target in extract_id_tokens(rf.raw_args) {
        push_unique_edge(
          edges_out,
          seen_edges,
          row_id,
          "refutes",
          pref + target,
        )
      }
    }
    for cnf in all_fields(b, "conforms") {
      if cnf.raw_args.length() >= 1 {
        let target = strip_delims(cnf.raw_args[0])
        push_unique_edge(
          edges_out,
          seen_edges,
          row_id,
          "conforms",
          pref + target,
        )
      }
    }

    // Inline @row(...) and @ruling(...) references in title and prose fields
    let prose_texts : Array[String] = [b.title]
    for f in b.fields {
      if f.key == "note" ||
        f.key == "intent" ||
        f.key == "THE" ||
        f.key == "fidelity" ||
        f.key == "trivial" ||
        f.key == "status" ||
        f.key == "rebinds" ||
        f.key == "trace" {
        for arg in @syntax.field_canonical_tokens(f) {
          prose_texts.push(strip_quotes(arg))
        }
      }
    }
    for txt in prose_texts {
      for rref in extract_inline_refs(txt, "row") {
        let qref = pref + rref
        if block_ids.contains(qref) {
          push_unique_edge(edges_out, seen_edges, row_id, "row", qref)
        }
      }
      for lref in extract_inline_refs(txt, "ruling") {
        let qlref = pref + lref
        if ruling_ids.contains(qlref) {
          push_unique_edge(edges_out, seen_edges, row_id, "ruling", qlref)
        }
      }
    }

    // Serialize this row
    sb.write_string("{\"id\":")
    sb.write_string(json_escape(row_id))
    sb.write_string(",\"local_id\":")
    sb.write_string(json_escape(local_id))
    sb.write_string(",\"module_sha256\":")
    sb.write_string(json_escape(row_mod_sha))
    sb.write_string(",\"kind\":")
    sb.write_string(json_escape(kind_str))
    sb.write_string(",\"title\":")
    sb.write_string(json_escape(b.title))
    sb.write_string(",\"the_form\":")
    match the_form {
      Some(tf) => sb.write_string(json_escape(tf))
      None => sb.write_string("null")
    }
    sb.write_string(",\"hash\":")
    sb.write_string(json_escape(hash_str))
    sb.write_string(",\"priority\":")
    sb.write_string(json_escape(priority_str))
    sb.write_string(",\"scope\":")
    sb.write_string(json_escape(scope_str))
    sb.write_string(",\"status\":")
    sb.write_string(json_escape(status_str))
    sb.write_string(",\"fields\":{")
    for fi = 0; fi < field_keys.length(); fi = fi + 1 {
      if fi > 0 {
        sb.write_char(',')
      }
      let fk = field_keys[fi]
      sb.write_string(json_escape(fk))
      sb.write_char(':')
      sb.write_char('[')
      match field_groups.get(fk) {
        Some(occs) =>
          for oi = 0; oi < occs.length(); oi = oi + 1 {
            if oi > 0 {
              sb.write_char(',')
            }
            write_json_string_array(sb, occs[oi])
          }
        None => ()
      }
      sb.write_char(']')
    }
    sb.write_string("},\"uses\":")
    write_json_string_array(sb, uses_list)
    sb.write_string(",\"covers\":[")
    for ci = 0; ci < covers_list.length(); ci = ci + 1 {
      if ci > 0 {
        sb.write_char(',')
      }
      let cov = covers_list[ci]
      sb.write_string("{\"uid\":")
      sb.write_string(json_escape(cov.0))
      sb.write_string(",\"digest\":")
      match cov.1 {
        Some(dig) => sb.write_string(json_escape(dig))
        None => sb.write_string("null")
      }
      sb.write_char('}')
    }
    sb.write_string("]}")
  }
  sb.write_char(']')

  // Add uncovered non-UUID valid IDs into sources as Markdown-style entries if absent
  for unc in res.uncovered_sources {
    let cid = trim_ascii(strip_delims(unc))
    let skey = "\u0000" + cid
    if is_valid_mars_id(cid) && !seen_sources.contains(skey) {
      seen_sources[skey] = true
      sources_out.push(("", markdown_path, cid, cid, None))
    }
  }

  // edges
  sb.write_string(",\"edges\":[")
  for ei = 0; ei < edges_out.length(); ei = ei + 1 {
    if ei > 0 {
      sb.write_char(',')
    }
    let e = edges_out[ei]
    sb.write_string("{\"from\":")
    sb.write_string(json_escape(e.0))
    sb.write_string(",\"kind\":")
    sb.write_string(json_escape(e.1))
    sb.write_string(",\"to\":")
    sb.write_string(json_escape(e.2))
    sb.write_char('}')
  }
  sb.write_char(']')

  // rulings
  sb.write_string(",\"rulings\":[")
  for ri = 0; ri < rulings_out.length(); ri = ri + 1 {
    if ri > 0 {
      sb.write_char(',')
    }
    let r = rulings_out[ri]
    sb.write_string("{\"id\":")
    sb.write_string(json_escape(r.0))
    sb.write_string(",\"path\":")
    sb.write_string(json_escape(r.1))
    sb.write_string(",\"sha256\":")
    sb.write_string(json_escape(r.2))
    sb.write_char('}')
  }
  sb.write_char(']')

  // sources
  sb.write_string(",\"sources\":[")
  for si = 0; si < sources_out.length(); si = si + 1 {
    if si > 0 {
      sb.write_char(',')
    }
    let src = sources_out[si]
    sb.write_string("{\"module\":")
    sb.write_string(json_escape(src.0))
    sb.write_string(",\"path\":")
    sb.write_string(json_escape(src.1))
    sb.write_string(",\"label\":")
    sb.write_string(json_escape(src.2))
    sb.write_string(",\"uid\":")
    sb.write_string(json_escape(src.3))
    sb.write_string(",\"digest\":")
    match src.4 {
      Some(dig) => sb.write_string(json_escape(dig))
      None => sb.write_string("null")
    }
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
priv struct BucketCounts {
  mut total : Int32
  mut proved : Int32
  mut owed : Int32
  mut open : Int32
  mut blocked : Int32
  mut stale_source : Int32
  mut not_audited : Int32
  mut failed : Int32
}

///|
fn BucketCounts::new() -> BucketCounts {
  {
    total: 0,
    proved: 0,
    owed: 0,
    open: 0,
    blocked: 0,
    stale_source: 0,
    not_audited: 0,
    failed: 0,
  }
}

///|
fn BucketCounts::record(self : BucketCounts, status : String) -> Unit {
  self.total = self.total + 1
  match status {
    "model-proved" | "implementation-proved" => self.proved = self.proved + 1
    "owed" => self.owed = self.owed + 1
    "open" => self.open = self.open + 1
    "blocked" => self.blocked = self.blocked + 1
    "stale-source" => self.stale_source = self.stale_source + 1
    "not-audited" => self.not_audited = self.not_audited + 1
    "failed" => self.failed = self.failed + 1
    _ => self.open = self.open + 1
  }
}

///|
fn write_bucket_json(sb : StringBuilder, b : BucketCounts) -> Unit {
  sb.write_string("{\"total\":")
  sb.write_string(b.total.to_string())
  sb.write_string(",\"proved\":")
  sb.write_string(b.proved.to_string())
  sb.write_string(",\"owed\":")
  sb.write_string(b.owed.to_string())
  sb.write_string(",\"open\":")
  sb.write_string(b.open.to_string())
  sb.write_string(",\"blocked\":")
  sb.write_string(b.blocked.to_string())
  sb.write_string(",\"stale_source\":")
  sb.write_string(b.stale_source.to_string())
  sb.write_string(",\"not_audited\":")
  sb.write_string(b.not_audited.to_string())
  sb.write_string(",\"failed\":")
  sb.write_string(b.failed.to_string())
  sb.write_char('}')
}

///|
/// Emit closure status summary JSON grouped by priority (`MUST`/`SHOULD`/`MAY`)
/// and scope (`model`/`implementation`), aggregating ALL resolved rows (root + imported),
/// publishing evaluated `gates` sidecars with `freshness`, and computing `release_ready`.
pub fn emit_status_json(
  res : @checker.CheckResult,
  campaigns~ : Map[String, Json] = Map([]),
) -> String {
  let doc = res.doc
  let mod_name = sanitize_mars_id(doc.name, "UnnamedModule")
  let mod_ver = if is_valid_semver(doc.version) { doc.version } else { "0.0.0" }
  let rblocks = resolved_blocks_for(res)

  let row_status_map : Map[String, @checker.RowStatus] = Map([])
  for r in res.rows {
    row_status_map[r.id] = r
  }
  let audited_set : Map[String, Bool] = Map([])
  for aid in res.audited_rows {
    audited_set[aid] = true
  }

  let must_model = BucketCounts::new()
  let must_impl = BucketCounts::new()
  let should_model = BucketCounts::new()
  let should_impl = BucketCounts::new()
  let may_model = BucketCounts::new()
  let may_impl = BucketCounts::new()
  let scope_model = BucketCounts::new()
  let scope_impl = BucketCounts::new()

  let blockers : Array[String] = []
  let unconditional : Array[String] = []
  let under_premises : Array[String] = []
  let owed_rows : Array[String] = []
  let open_rows : Array[String] = []
  let blocked_rows : Array[String] = []
  let stale_rows : Array[String] = []
  let not_audited_rows : Array[String] = []
  let failed_rows : Array[String] = []
  let l0_rows : Array[String] = []
  let l1_rows : Array[String] = []
  let l2_rows : Array[String] = []
  let l3_rows : Array[String] = []

  for rb in rblocks {
    let b = rb.block
    let qid = rb.qualified_id
    let rs = row_status_map.get(qid)
    let scope_str = match rs {
      Some(r) => normalize_scope(r.scope, b)
      None => normalize_scope("", b)
    }
    let status_str = compute_graph_status(b, rs, scope_str)
    match status_str {
      "model-proved" | "implementation-proved" => unconditional.push(qid)
      "owed" => owed_rows.push(qid)
      "open" => open_rows.push(qid)
      "blocked" => blocked_rows.push(qid)
      "stale-source" => stale_rows.push(qid)
      "not-audited" => not_audited_rows.push(qid)
      "failed" => failed_rows.push(qid)
      _ => ()
    }
    if b.kind == "requirement" ||
      b.kind == "statement" ||
      b.kind == "assumption" {
      let ev_lvl = match rs {
        Some(r) =>
          if r.evidence_level != "" {
            r.evidence_level
          } else {
            "L0"
          }
        None => "L0"
      }
      match ev_lvl {
        "L3" => l3_rows.push(qid)
        "L2" => l2_rows.push(qid)
        "L1" => l1_rows.push(qid)
        _ => l0_rows.push(qid)
      }
    }
    if b.kind != "requirement" {
      continue
    }
    let is_proved = status_str == "model-proved" ||
      status_str == "implementation-proved"
    if !is_proved && audited_set.contains(qid) {
      under_premises.push(qid)
    }
    let priority_str = match rs {
      Some(r) =>
        if r.priority.length() > 0 {
          normalize_priority(r.priority)
        } else {
          match field_scalar(b, "priority") {
            Some(p) => normalize_priority(p)
            None => "MUST"
          }
        }
      None =>
        match field_scalar(b, "priority") {
          Some(p) => normalize_priority(p)
          None => "MUST"
        }
    }
    if scope_str == "model" {
      scope_model.record(status_str)
      match priority_str {
        "MUST" => must_model.record(status_str)
        "SHOULD" => should_model.record(status_str)
        _ => may_model.record(status_str)
      }
    } else {
      scope_impl.record(status_str)
      match priority_str {
        "MUST" => must_impl.record(status_str)
        "SHOULD" => should_impl.record(status_str)
        _ => may_impl.record(status_str)
      }
    }
    let has_waiver = match rs {
      Some(r) => r.has_waiver || first_field(b, "waiver") is Some(_)
      None => first_field(b, "waiver") is Some(_)
    }
    if !is_proved {
      if priority_str == "MUST" || (priority_str == "SHOULD" && !has_waiver) {
        blockers.push(qid)
      }
    }
  }

  let mut err_cnt = 0
  let mut warn_cnt = 0
  let mut info_cnt = 0
  for d in res.diagnostics {
    match normalize_severity(d.severity) {
      "error" => err_cnt = err_cnt + 1
      "warning" => warn_cnt = warn_cnt + 1
      _ => info_cnt = info_cnt + 1
    }
  }

  let check_ok = res.ok && err_cnt == 0
  let release_ready = check_ok &&
    blockers.length() == 0 &&
    res.stale_sources.length() == 0 &&
    stale_rows.length() == 0

  let sb = StringBuilder()
  sb.write_string("{\"schema_version\":1,\"module\":")
  sb.write_string(json_escape(mod_name))
  sb.write_string(",\"version\":")
  sb.write_string(json_escape(mod_ver))
  sb.write_string(",\"ok\":")
  sb.write_string(if release_ready { "true" } else { "false" })
  sb.write_string(",\"check_ok\":")
  sb.write_string(if check_ok { "true" } else { "false" })
  sb.write_string(",\"release_ready\":")
  sb.write_string(if release_ready { "true" } else { "false" })
  sb.write_string(",\"total_rows\":")
  sb.write_string(rblocks.length().to_string())
  sb.write_string(",\"counts\":{\"MUST\":{\"model\":")
  write_bucket_json(sb, must_model)
  sb.write_string(",\"implementation\":")
  write_bucket_json(sb, must_impl)
  sb.write_string("},\"SHOULD\":{\"model\":")
  write_bucket_json(sb, should_model)
  sb.write_string(",\"implementation\":")
  write_bucket_json(sb, should_impl)
  sb.write_string("},\"MAY\":{\"model\":")
  write_bucket_json(sb, may_model)
  sb.write_string(",\"implementation\":")
  write_bucket_json(sb, may_impl)
  sb.write_string("}},\"by_scope\":{\"model\":")
  write_bucket_json(sb, scope_model)
  sb.write_string(",\"implementation\":")
  write_bucket_json(sb, scope_impl)
  sb.write_string("},\"blockers\":")
  write_json_string_array(sb, blockers)
  sb.write_string(",\"gates\":[")
  for gi = 0; gi < res.gates.length(); gi = gi + 1 {
    if gi > 0 {
      sb.write_char(',')
    }
    let g = res.gates[gi]
    sb.write_string("{\"schema_version\":")
    sb.write_string(g.schema_version.to_string())
    sb.write_string(",\"module\":")
    sb.write_string(json_escape(g.module_name))
    sb.write_string(",\"row\":")
    sb.write_string(json_escape(g.row))
    sb.write_string(",\"row_hash\":")
    sb.write_string(json_escape(g.row_hash))
    sb.write_string(",\"module_sha256\":")
    sb.write_string(json_escape(g.module_sha256))
    sb.write_string(",\"seat\":")
    sb.write_string(json_escape(g.seat))
    sb.write_string(",\"family\":")
    sb.write_string(json_escape(g.family))
    sb.write_string(",\"verdict\":")
    sb.write_string(json_escape(g.verdict))
    sb.write_string(",\"freshness\":")
    sb.write_string(json_escape(g.freshness))
    sb.write_char('}')
  }
  sb.write_string("],\"uncovered_sources\":")
  write_json_string_array(sb, res.uncovered_sources)
  sb.write_string(",\"stale_sources\":")
  write_json_string_array(sb, res.stale_sources)
  sb.write_string(",\"closure\":{\"unconditional\":")
  write_json_string_array(sb, unconditional)
  sb.write_string(",\"under_premises\":")
  write_json_string_array(sb, under_premises)
  sb.write_string(",\"owed\":")
  write_json_string_array(sb, owed_rows)
  sb.write_string(",\"open\":")
  write_json_string_array(sb, open_rows)
  sb.write_string(",\"blocked\":")
  write_json_string_array(sb, blocked_rows)
  sb.write_string(",\"stale_source\":")
  write_json_string_array(sb, stale_rows)
  sb.write_string(",\"not_audited\":")
  write_json_string_array(sb, not_audited_rows)
  sb.write_string(",\"failed\":")
  write_json_string_array(sb, failed_rows)
  sb.write_string(",\"L0\":")
  write_json_string_array(sb, l0_rows)
  sb.write_string(",\"L1\":")
  write_json_string_array(sb, l1_rows)
  sb.write_string(",\"L2\":")
  write_json_string_array(sb, l2_rows)
  sb.write_string(",\"L3\":")
  write_json_string_array(sb, l3_rows)
  sb.write_string("},\"evidence_lattice\":{\"L0\":")
  write_json_string_array(sb, l0_rows)
  sb.write_string(",\"L1\":")
  write_json_string_array(sb, l1_rows)
  sb.write_string(",\"L2\":")
  write_json_string_array(sb, l2_rows)
  sb.write_string(",\"L3\":")
  write_json_string_array(sb, l3_rows)
  sb.write_char('}')
  if !campaigns.is_empty() {
    sb.write_string(",\"diffo\":")
    sb.write_string(Json::object(campaigns).stringify())
  }
  if res.doc.lang_version == "1.1" ||
    res.imported_modules.any(fn(m) { m.doc.lang_version == "1.1" }) {
    let rows : Map[String, Json] = Map([])
    for r in res.rows {
      rows[r.id] = Json::string(r.closure)
    }
    sb.write_string(",\"row_closures\":")
    sb.write_string(Json::object(rows).stringify())
  }
  sb.write_string(",\"diagnostic_counts\":{\"error\":")
  sb.write_string(err_cnt.to_string())
  sb.write_string(",\"warning\":")
  sb.write_string(warn_cnt.to_string())
  sb.write_string(",\"info\":")
  sb.write_string(info_cnt.to_string())
  sb.write_string("}}")
  sb.to_string()
}

///|
/// Emit a review gate sidecar JSON strictly conforming to `mars-gate-sidecar.v1.schema.json`.
pub fn emit_gate_sidecar_json(
  module_name : String,
  row_id : String,
  row_hash : String,
  module_sha256 : String,
  seat : String,
  family : String,
  verdict : String,
) -> String {
  let mod_id = sanitize_mars_id(module_name, "UnnamedModule")
  let row_clean = sanitize_mars_id(row_id, "Row")
  let rhash = ensure_hex64(row_hash, mod_id + ":" + row_clean)
  let mhash = ensure_hex64(module_sha256, "module:" + mod_id)
  let seat_clean = if trim_ascii(seat).length() > 0 { seat } else { "reviewer" }
  let fam_clean = if trim_ascii(family).length() > 0 {
    family
  } else {
    "unspecified"
  }
  let verdict_clean = match verdict {
    "PASS" | "FAIL" | "ABSTAIN" => verdict
    _ => "ABSTAIN"
  }
  let sb = StringBuilder()
  sb.write_string("{\"schema_version\":1,\"module\":")
  sb.write_string(json_escape(mod_id))
  sb.write_string(",\"row\":")
  sb.write_string(json_escape(row_clean))
  sb.write_string(",\"row_hash\":")
  sb.write_string(json_escape(rhash))
  sb.write_string(",\"module_sha256\":")
  sb.write_string(json_escape(mhash))
  sb.write_string(",\"seat\":")
  sb.write_string(json_escape(seat_clean))
  sb.write_string(",\"family\":")
  sb.write_string(json_escape(fam_clean))
  sb.write_string(",\"verdict\":")
  sb.write_string(json_escape(verdict_clean))
  sb.write_char('}')
  sb.to_string()
}
