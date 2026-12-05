///|
/// Native MoonBit 1.0 RC1 project-agnostic 10-step acceptance checklist verifier
/// (`mars1 verify-checklist <checklist.toml>`).
///
/// Zero Python dependency and zero project-specific hardcodings:
/// validates DrWatt manifest + strict EARS natively, exercises Quint + Veil + mutants,
/// audits inductive proofs, tests all negative mutations in isolated scratch copies,
/// validates emitted JSON against Draft 2020-12 MARS schemas, and verifies Step 10
/// renamed-project portability with zero Python glue.

///|
priv struct MutationSpec {
  file : String
  before : String
  after : String
  lean_failure : String
  name : String
  row : String
}

///|
priv struct ChecklistConfig {
  manifest : String
  module_file : String
  changed_requirement : String
  new_statement : String
  owed : Array[String]
  remove_premise : MutationSpec
  drop_certificate : MutationSpec
  closed_prop : MutationSpec
  weaken_where : MutationSpec
}

///|
priv struct DrWattReq {
  uid : String
  statement_digest : String
}

///|
fn sha256_bytes_hex(b : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(b))
}

///|
fn sha256_file_hex(path : String) -> Result[String, String] {
  let b = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read file for sha256: " + path)
  }
  Ok(sha256_bytes_hex(b))
}

///|
fn to_lower_ascii(s : String) -> String {
  let sb = StringBuilder()
  for i in 0..<s.length() {
    let c = s.code_unit_at(i).to_int()
    if c >= 65 && c <= 90 {
      sb.write_char((c + 32).unsafe_to_char())
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn contains_ci(haystack : String, needle : String) -> Bool {
  to_lower_ascii(haystack).contains(to_lower_ascii(needle))
}

///|
fn str_find_from(s : String, needle : String, start_at : Int) -> Int {
  let slen = s.length()
  let nlen = needle.length()
  if nlen == 0 {
    return start_at
  }
  if start_at < 0 || nlen > slen {
    return -1
  }
  let limit = slen - nlen
  for i = start_at; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if s.code_unit_at(i + j) != needle.code_unit_at(j) {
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
fn replace_once_str(
  data : String,
  old : String,
  replacement : String,
  label : String,
) -> Result[String, String] {
  if old.is_empty() {
    return Err(label + ": empty search pattern")
  }
  let idx1 = str_find_from(data, old, 0)
  if idx1 < 0 {
    return Err(label + ": expected one occurrence of '" + old + "', found 0")
  }
  let idx2 = str_find_from(data, old, idx1 + 1)
  if idx2 >= 0 {
    return Err(label + ": expected one occurrence of '" + old + "', found >=2")
  }
  let head = data.unsafe_substring(start=0, end=idx1)
  let tail = data.unsafe_substring(start=idx1 + old.length(), end=data.length())
  Ok(head + replacement + tail)
}

///|
fn replace_once_file(
  path : String,
  old : String,
  replacement : String,
) -> Result[Unit, String] {
  let data = @fs.read_file_to_string(path) catch {
    _ => return Err("cannot read file: " + path)
  }
  let updated = match replace_once_str(data, old, replacement, path) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  @fs.write_string_to_file(path, updated) catch {
    _ => return Err("cannot write file: " + path)
  }
  Ok(())
}

///|
fn copy_dir_recursive(src : String, dst : String) -> Result[Unit, String] {
  if !host_mkdir_p(dst) {
    return Err("failed to create directory: " + dst)
  }
  let entries = @fs.read_dir(src) catch {
    _ => return Err("failed to read directory: " + src)
  }
  for name in entries {
    if name == "." ||
       name == ".." ||
       name == ".git" ||
       name == "__pycache__" ||
       name == "_build" {
      continue
    }
    let sp = src + "/" + name
    let dp = dst + "/" + name
    let is_d = @fs.is_dir(sp) catch { _ => false }
    if is_d {
      match copy_dir_recursive(sp, dp) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else {
      let bytes = @fs.read_file_to_bytes(sp) catch {
        _ => return Err("failed to read file: " + sp)
      }
      @fs.write_bytes_to_file(dp, bytes) catch {
        _ => return Err("failed to write file: " + dp)
      }
    }
  }
  Ok(())
}

///|
fn find_py_files_recursive(
  dir : String,
  rel_prefix : String,
  out : Array[String],
) -> Unit {
  let entries = @fs.read_dir(dir) catch { _ => return }
  for name in entries {
    if name == "." || name == ".." {
      continue
    }
    let full = dir + "/" + name
    let rel = if rel_prefix.is_empty() { name } else { rel_prefix + "/" + name }
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      find_py_files_recursive(full, rel, out)
    } else if name.has_suffix(".py") {
      out.push(rel)
    }
  }
}

///|
fn is_uuid_v4_lower(s : String) -> Bool {
  if s.length() != 36 {
    return false
  }
  for i in 0..<36 {
    let c = s.code_unit_at(i).to_int()
    if i == 8 || i == 13 || i == 18 || i == 23 {
      if c != 45 {
        return false
      }
    } else if i == 14 {
      if c != 52 {
        return false
      }
    } else if i == 19 {
      if c != 56 && c != 57 && c != 97 && c != 98 {
        return false
      }
    } else if !((c >= 48 && c <= 57) || (c >= 97 && c <= 102)) {
      return false
    }
  }
  true
}

///|
fn slugify_md_heading(text : String) -> String {
  let sb = StringBuilder()
  let mut prev_dash = false
  for i in 0..<text.length() {
    let c = text.code_unit_at(i).to_int()
    if c >= 65 && c <= 90 {
      sb.write_char((c + 32).unsafe_to_char())
      prev_dash = false
    } else if (c >= 97 && c <= 122) || (c >= 48 && c <= 57) {
      sb.write_char(c.unsafe_to_char())
      prev_dash = false
    } else if c == 45 || c == 32 || c == 95 {
      if !prev_dash && sb.to_string().length() > 0 {
        sb.write_char('-')
        prev_dash = true
      }
    }
  }
  let res = sb.to_string()
  if res.has_suffix("-") && res.length() > 1 {
    res.unsafe_substring(start=0, end=res.length() - 1)
  } else {
    res
  }
}

///|
fn md_has_anchor(md_text : String, anchor : String) -> Bool {
  let target = to_lower_ascii(anchor)
  for raw_line in split_lines_lf(md_text) {
    let line = trim_str(raw_line)
    if line.has_prefix("#") {
      let mut p = 0
      while p < line.length() && line.code_unit_at(p).to_int() == 35 {
        p = p + 1
      }
      let heading = trim_str(line.unsafe_substring(start=p, end=line.length()))
      if slugify_md_heading(heading) == target {
        return true
      }
    }
  }
  false
}

///|
/// Strict EARS sentence classifier and defect checker (pure MoonBit).
fn classify_ears_strict(stmt : String) -> Result[String, String] {
  let s = trim_str(stmt)
  if s.is_empty() {
    return Err("empty requirement statement")
  }
  if !s.has_suffix(".") {
    return Err("statement must end with a period: '" + s + "'")
  }
  // Reject multi-sentence statements
  let body = s.unsafe_substring(start=0, end=s.length() - 1)
  if body.contains(". ") {
    return Err("statement must be a single sentence: '" + s + "'")
  }
  // Reject ambiguous modals and placeholder terms
  let lower = to_lower_ascii(" " + body + " ")
  for bad in [
    " should ", " may ", " might ", " could ", " etc.", " and/or ", " tbd ", " tba ",
  ] {
    if lower.contains(bad) {
      return Err("ambiguous EARS wording '" + trim_str(bad) + "' in: " + s)
    }
  }
  // Must contain exactly one " shall "
  let sh1 = str_find_from(s, " shall ", 0)
  if sh1 < 0 {
    return Err("missing required 'shall' modal in: " + s)
  }
  let sh2 = str_find_from(s, " shall ", sh1 + 7)
  if sh2 >= 0 {
    return Err("multiple 'shall' modals in single statement: " + s)
  }
  let before_shall = trim_str(s.unsafe_substring(start=0, end=sh1))
  let after_shall = trim_str(
    s.unsafe_substring(start=sh1 + 7, end=s.length() - 1),
  )
  if before_shall.is_empty() || after_shall.is_empty() {
    return Err("empty subject or system response around 'shall' in: " + s)
  }
  // Classify by EARS template prefix
  let has_when = s.has_prefix("When ")
  let has_while = s.has_prefix("While ")
  let has_where = s.has_prefix("Where ")
  let has_if = s.has_prefix("If ")
  if has_if {
    if !before_shall.contains(", then ") {
      return Err("unwanted-behavior EARS statement requires ', then ' clause: " + s)
    }
    Ok("unwanted")
  } else if has_when {
    if !before_shall.contains(", ") {
      return Err("event-driven EARS statement requires comma after trigger: " + s)
    }
    Ok("event-driven")
  } else if has_while {
    if !before_shall.contains(", ") {
      return Err("state-driven EARS statement requires comma after precondition: " + s)
    }
    if before_shall.contains(", when ") || before_shall.contains(" when ") {
      Ok("complex")
    } else {
      Ok("state-driven")
    }
  } else if has_where {
    if !before_shall.contains(", ") {
      return Err("optional-feature EARS statement requires comma after feature: " + s)
    }
    Ok("optional")
  } else if s.has_prefix("The ") || s.has_prefix("A ") || s.has_prefix("An ") {
    Ok("ubiquitous")
  } else {
    Err("statement does not match any EARS template: " + s)
  }
}

///|
/// Native pure MoonBit DrWatt manifest + specification anchor + strict EARS validator.
fn validate_drwatt_manifest_native(
  project_dir : String,
  manifest_rel : String,
  strict_ears : Bool,
) -> Result[(Array[DrWattReq], Array[String]), String] {
  let mpath = resolve_rel_path(project_dir, manifest_rel)
  let raw = @fs.read_file_to_string(mpath) catch {
    _ => return Err("cannot read manifest: " + mpath)
  }
  let parsed = @json.parse(raw) catch {
    _ => return Err("malformed JSON in manifest: " + mpath)
  }
  let req_items = match parsed {
    Object(root) => {
      match root.get("version") {
        Some(Number(v, ..)) if v == 1.0 => ()
        _ => return Err("manifest version must be 1 in " + mpath)
      }
      match root.get("requirements") {
        Some(Array(xs)) => xs
        _ => return Err("manifest missing requirements array in " + mpath)
      }
    }
    _ => return Err("manifest root must be a JSON object in " + mpath)
  }
  if req_items.is_empty() {
    return Err("manifest contains 0 requirements: " + mpath)
  }
  let seen_ids : Map[String, Bool] = Map([])
  let seen_uids : Map[String, Bool] = Map([])
  let md_cache : Map[String, String] = Map([])
  let reqs : Array[DrWattReq] = []
  let lines : Array[String] = []
  for item in req_items {
    let m = match item {
      Object(o) => o
      _ => return Err("manifest requirement entry must be an object")
    }
    let id = json_str_field(m, "id")
    let uid = json_str_field(m, "uid")
    let stmt = json_str_field(m, "statement")
    let digest = json_str_field(m, "statement_digest")
    if id.is_empty() {
      return Err("requirement missing non-empty id")
    }
    if seen_ids.contains(id) {
      return Err("duplicate requirement id: " + id)
    }
    seen_ids[id] = true
    if !is_uuid_v4_lower(uid) {
      return Err("requirement " + id + " has invalid lowercase UUIDv4: " + uid)
    }
    if seen_uids.contains(uid) {
      return Err("duplicate requirement uid: " + uid)
    }
    seen_uids[uid] = true
    let expected_digest = compute_drwatt_statement_digest(stmt)
    if digest != expected_digest {
      return Err(
        "incorrect DrWatt statement_digest for " +
        id +
        ": got " +
        digest +
        ", expected " +
        expected_digest,
      )
    }
    // Check specification anchor if declared
    let spec = json_str_field(m, "specification")
    if spec.length() > 0 {
      let hash_pos = str_find_from(spec, "#", 0)
      let (spec_file, anchor) = if hash_pos >= 0 {
        (
          spec.unsafe_substring(start=0, end=hash_pos),
          spec.unsafe_substring(start=hash_pos + 1, end=spec.length()),
        )
      } else {
        (spec, "")
      }
      let full_spec = resolve_rel_path(project_dir, spec_file)
      let md_text = match md_cache.get(full_spec) {
        Some(t) => t
        None => {
          let t = @fs.read_file_to_string(full_spec) catch {
            _ =>
              return Err(
                "requirement " + id + " references missing specification: " + spec,
              )
          }
          md_cache[full_spec] = t
          t
        }
      }
      if anchor.length() > 0 && !md_has_anchor(md_text, anchor) {
        return Err(
          "requirement " + id + " missing specification anchor: " + spec,
        )
      }
    }
    // Check `check` command array if present
    match m.get("check") {
      Some(Array(cmd_arr)) =>
        if cmd_arr.is_empty() {
          return Err("requirement " + id + " has empty check array")
        } else {
          for tok in cmd_arr {
            match tok {
              String(ts) if ts.length() > 0 => ()
              _ => return Err("requirement " + id + " check entry must be non-empty string")
            }
          }
        }
      Some(_) => return Err("requirement " + id + " check field must be an array")
      None => ()
    }
    if strict_ears {
      let kind = match classify_ears_strict(stmt) {
        Ok(k) => k
        Err(e) => return Err("EARS strict check failed for " + id + ": " + e)
      }
      lines.push(id + ": " + kind)
    }
    reqs.push({ uid, statement_digest: digest })
  }
  lines.push(
    "Validated " +
    reqs.length().to_string() +
    " requirements (0 defects, 0 warnings).",
  )
  Ok((reqs, lines))
}

///|
fn write_indent(sb : StringBuilder, n : Int) -> Unit {
  for _ in 0..<n {
    sb.write_char(' ')
  }
}

///|
fn format_json_pretty_into(v : Json, indent : Int, sb : StringBuilder) -> Unit {
  match v {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    Number(n, ..) => {
      let iv = n.to_int64()
      if iv.to_double() == n {
        sb.write_string(iv.to_string())
      } else {
        sb.write_string(n.to_string())
      }
    }
    String(s) => write_json_str(sb, s)
    Array(xs) =>
      if xs.is_empty() {
        sb.write_string("[]")
      } else {
        sb.write_string("[\n")
        for i = 0; i < xs.length(); i = i + 1 {
          if i > 0 {
            sb.write_string(",\n")
          }
          write_indent(sb, indent + 2)
          format_json_pretty_into(xs[i], indent + 2, sb)
        }
        sb.write_char('\n')
        write_indent(sb, indent)
        sb.write_char(']')
      }
    Object(m) =>
      if m.is_empty() {
        sb.write_string("{}")
      } else {
        sb.write_string("{\n")
        let mut first = true
        for k, fv in m {
          if !first {
            sb.write_string(",\n")
          }
          first = false
          write_indent(sb, indent + 2)
          write_json_str(sb, k)
          sb.write_string(": ")
          format_json_pretty_into(fv, indent + 2, sb)
        }
        sb.write_char('\n')
        write_indent(sb, indent)
        sb.write_char('}')
      }
  }
}

///|
fn format_json_pretty(v : Json) -> String {
  let sb = StringBuilder()
  format_json_pretty_into(v, 0, sb)
  sb.write_char('\n')
  sb.to_string()
}

///|
/// Parse a minimal TOML subset (sections, strings, triple-quoted strings, string arrays, comments)
/// sufficient for any `checklist.toml` fixture.
fn parse_toml_string_lit(src : String, start : Int) -> Result[(String, Int), String] {
  let n = src.length()
  if start >= n || src.code_unit_at(start).to_int() != 34 {
    return Err("expected '\"' in TOML string")
  }
  // Check for triple-quoted multiline string `"""`
  if start + 2 < n &&
     src.code_unit_at(start + 1).to_int() == 34 &&
     src.code_unit_at(start + 2).to_int() == 34 {
    let mut i = start + 3
    // Per TOML spec, trim immediate newline right after opening """
    if i < n && src.code_unit_at(i).to_int() == 13 {
      i = i + 1
    }
    if i < n && src.code_unit_at(i).to_int() == 10 {
      i = i + 1
    }
    let sb = StringBuilder()
    while i < n {
      if i + 2 < n &&
         src.code_unit_at(i).to_int() == 34 &&
         src.code_unit_at(i + 1).to_int() == 34 &&
         src.code_unit_at(i + 2).to_int() == 34 {
        return Ok((sb.to_string(), i + 3))
      }
      let c = src.code_unit_at(i).to_int()
      if c == 92 && i + 1 < n {
        let nx = src.code_unit_at(i + 1).to_int()
        if nx == 110 {
          sb.write_char('\n')
          i = i + 2
        } else if nx == 116 {
          sb.write_char('\t')
          i = i + 2
        } else if nx == 114 {
          sb.write_char('\r')
          i = i + 2
        } else if nx == 34 || nx == 92 {
          sb.write_char(nx.unsafe_to_char())
          i = i + 2
        } else {
          sb.write_char(c.unsafe_to_char())
          i = i + 1
        }
      } else {
        sb.write_char(c.unsafe_to_char())
        i = i + 1
      }
    }
    return Err("unterminated multiline TOML string")
  }
  // Single-line double-quoted string
  let mut i = start + 1
  let sb = StringBuilder()
  while i < n {
    let c = src.code_unit_at(i).to_int()
    if c == 34 {
      return Ok((sb.to_string(), i + 1))
    }
    if c == 10 {
      return Err("unterminated single-line TOML string")
    }
    if c == 92 && i + 1 < n {
      let nx = src.code_unit_at(i + 1).to_int()
      if nx == 110 {
        sb.write_char('\n')
      } else if nx == 116 {
        sb.write_char('\t')
      } else if nx == 114 {
        sb.write_char('\r')
      } else {
        sb.write_char(nx.unsafe_to_char())
      }
      i = i + 2
    } else {
      sb.write_char(c.unsafe_to_char())
      i = i + 1
    }
  }
  Err("unterminated TOML string")
}

///|
fn skip_toml_ws_and_comments(src : String, pos : Int) -> Int {
  let n = src.length()
  let mut i = pos
  while i < n {
    let c = src.code_unit_at(i).to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      i = i + 1
    } else if c == 35 { // '#'
      while i < n && src.code_unit_at(i).to_int() != 10 {
        i = i + 1
      }
    } else {
      break
    }
  }
  i
}

///|
fn parse_checklist_toml(src : String) -> Result[ChecklistConfig, String] {
  let scalars : Map[String, String] = Map([])
  let arrays : Map[String, Array[String]] = Map([])
  let mut section = ""
  let n = src.length()
  let mut i = skip_toml_ws_and_comments(src, 0)
  while i < n {
    let c = src.code_unit_at(i).to_int()
    if c == 91 { // '[' section header
      let end_b = str_find_from(src, "]", i + 1)
      if end_b < 0 {
        return Err("unterminated TOML section header")
      }
      section = trim_str(src.unsafe_substring(start=i + 1, end=end_b))
      i = skip_toml_ws_and_comments(src, end_b + 1)
      continue
    }
    // key = value
    let eq = str_find_from(src, "=", i)
    if eq < 0 {
      return Err("expected '=' in TOML assignment")
    }
    let key = trim_str(src.unsafe_substring(start=i, end=eq))
    let full_key = if section.is_empty() { key } else { section + "." + key }
    let mut vi = eq + 1
    while vi < n &&
          (src.code_unit_at(vi).to_int() == 32 ||
          src.code_unit_at(vi).to_int() == 9) {
      vi = vi + 1
    }
    if vi >= n {
      return Err("missing TOML value for " + full_key)
    }
    let vc = src.code_unit_at(vi).to_int()
    if vc == 34 {
      match parse_toml_string_lit(src, vi) {
        Ok((val, next_i)) => {
          scalars[full_key] = val
          i = skip_toml_ws_and_comments(src, next_i)
        }
        Err(e) => return Err(full_key + ": " + e)
      }
    } else if vc == 91 { // array of strings
      let items : Array[String] = []
      let mut ai = skip_toml_ws_and_comments(src, vi + 1)
      while ai < n && src.code_unit_at(ai).to_int() != 93 {
        match parse_toml_string_lit(src, ai) {
          Ok((s, next_ai)) => {
            items.push(s)
            ai = skip_toml_ws_and_comments(src, next_ai)
            if ai < n && src.code_unit_at(ai).to_int() == 44 {
              ai = skip_toml_ws_and_comments(src, ai + 1)
            }
          }
          Err(e) => return Err(full_key + ": " + e)
        }
      }
      if ai >= n || src.code_unit_at(ai).to_int() != 93 {
        return Err("unterminated TOML array for " + full_key)
      }
      arrays[full_key] = items
      i = skip_toml_ws_and_comments(src, ai + 1)
    } else {
      return Err("unsupported TOML value for " + full_key)
    }
  }
  fn req_scalar(k : String) -> Result[String, String] {
    match scalars.get(k) {
      Some(v) if v.length() > 0 => Ok(v)
      _ => Err("checklist.toml missing required key: " + k)
    }
  }
  fn opt_scalar(k : String) -> String {
    match scalars.get(k) {
      Some(v) => v
      None => ""
    }
  }
  fn read_mut(sec : String) -> Result[MutationSpec, String] {
    let file = match req_scalar(sec + ".file") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let before = match req_scalar(sec + ".before") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let after = match req_scalar(sec + ".after") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    Ok({
      file,
      before,
      after,
      lean_failure: opt_scalar(sec + ".lean_failure"),
      name: opt_scalar(sec + ".name"),
      row: opt_scalar(sec + ".row"),
    })
  }
  let manifest = match req_scalar("manifest") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let module_file = match req_scalar("module") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let changed_requirement = match req_scalar("changed_requirement") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let new_statement = match req_scalar("new_statement") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let owed = match arrays.get("owed") {
    Some(xs) => xs
    None => return Err("checklist.toml missing required array: owed")
  }
  let remove_premise = match read_mut("remove_premise") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let drop_certificate = match read_mut("drop_certificate") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let closed_prop = match read_mut("closed_prop") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let weaken_where = match read_mut("weaken_where") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  Ok({
    manifest,
    module_file,
    changed_requirement,
    new_statement,
    owed,
    remove_premise,
    drop_certificate,
    closed_prop,
    weaken_where,
  })
}

///|
fn run_mars_tool(
  compiler_exe : String?,
  base_dir : String,
  sub_args : Array[String],
) -> (Int, String, String) {
  match compiler_exe {
    Some(exe) => {
      let argv : Array[String] = [exe]
      for a in sub_args {
        argv.push(a)
      }
      let (rc, out_b, err_s) = run_capture(argv, base_dir, [])
      (rc, bytes_to_string_lossy(out_b), err_s)
    }
    None => {
      // In-process dispatch (used by `moon test --target native`)
      let argv : Array[String] = ["mars1"]
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if i == 1 && !a.has_prefix("-") {
          argv.push(resolve_rel_path(base_dir, a))
        } else if (a == "-o" || a == "--output" || a == "--gates") &&
          i + 1 < sub_args.length() {
          argv.push(a)
          argv.push(resolve_rel_path(base_dir, sub_args[i + 1]))
          i = i + 2
          continue
        } else {
          argv.push(a)
        }
        i = i + 1
      }
      let (rc, out_s) = exec_mars_inproc(argv)
      (rc, out_s, "")
    }
  }
}

///|
fn extract_field_entries(
  row_obj : Map[String, Json],
  key : String,
) -> Array[Array[String]] {
  let out : Array[Array[String]] = []
  match row_obj.get("fields") {
    Some(Object(fm)) =>
      match fm.get(key) {
        Some(Array(entries)) =>
          for e in entries {
            match e {
              Array(toks) => {
                let row : Array[String] = []
                for t in toks {
                  match t {
                    String(s) => row.push(s)
                    _ => ()
                  }
                }
                out.push(row)
              }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
fn str_set_contains(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn str_sets_equal(a : Array[String], b : Array[String]) -> Bool {
  let ma : Map[String, Bool] = Map([])
  for x in a {
    ma[x] = true
  }
  let mb : Map[String, Bool] = Map([])
  for x in b {
    mb[x] = true
  }
  if ma.length() != mb.length() {
    return false
  }
  for k, _ in ma {
    if !mb.contains(k) {
      return false
    }
  }
  true
}

///|
fn json_int_field(m : Map[String, Json], key : String) -> Int? {
  match m.get(key) {
    Some(Number(n, ..)) => {
      let iv = n.to_int()
      if iv.to_double() == n {
        Some(iv)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn check_diag_json(
  out : String,
  expected_codes : Array[String],
  expected_msg_sub : String,
  module_name : String,
  row : String?,
  label : String,
) -> Result[Unit, String] {
  let schema_errs = @emit.validate_diagnostic_schema(out)
  if !schema_errs.is_empty() {
    return Err(
      label + ": diagnostic JSON schema failed: " + join_sep(schema_errs, "; "),
    )
  }
  let parsed = @json.parse(out) catch {
    _ => return Err(label + ": invalid diagnostic JSON")
  }
  match parsed {
    Object(root) => {
      if root.get("ok") != Some(Json::boolean(false)) {
        return Err(label + ": expected ok == false")
      }
      match root.get("diagnostics") {
        Some(Array(ds)) => {
          for d in ds {
            match d {
              Object(dm) => {
                let code = json_str_field(dm, "code")
                let sev = json_str_field(dm, "severity")
                let msg = json_str_field(dm, "message")
                let blk = match dm.get("block") {
                  Some(String(b)) => b
                  _ => ""
                }
                let code_ok = str_set_contains(expected_codes, code) ||
                  (expected_msg_sub.length() > 0 && contains_ci(msg, expected_msg_sub))
                let blk_ok = match row {
                  None => true
                  Some(r) => blk == r || blk == module_name + "." + r
                }
                if sev == "error" && code_ok && blk_ok {
                  return Ok(())
                }
              }
              _ => ()
            }
          }
          Err(label + ": missing expected error diagnostic for " + expected_msg_sub)
        }
        _ => Err(label + ": missing diagnostics array")
      }
    }
    _ => Err(label + ": diagnostic payload not an object")
  }
}

///|
/// Execute all 10 steps of the project-agnostic MARS 1.0 acceptance checklist.
/// Returns `Ok((10, markdown_report))` on full pass, or `Err(failure_reason)`.
fn run_verify_checklist(
  checklist_path : String,
  report_path : String?,
  drwatt_override : String?,
  compiler_exe : String?,
  verbose : Bool,
) -> Result[(Int, String), String] {
  if !host_is_native() {
    return Err("verify-checklist requires the native MoonBit target")
  }
  let abs_cfg = host_realpath(checklist_path)
  let cfg_ok = @fs.is_file(abs_cfg) catch { _ => false }
  if !cfg_ok {
    return Err("missing checklist config: " + checklist_path)
  }
  let project_dir = path_dirname(abs_cfg)
  let cfg_text = @fs.read_file_to_string(abs_cfg) catch {
    _ => return Err("cannot read checklist config: " + abs_cfg)
  }
  let cfg = match parse_checklist_toml(cfg_text) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let scratch = match host_mkdtemp("mars-checklist-") {
    Some(d) => d
    None => return Err("failed to create scratch directory")
  }

  let report : Array[String] = []
  let mut passed_steps = 0

  fn finish_fail(msg : String) -> Result[(Int, String), String] {
    host_rm_rf(scratch)
    report.push("\nFailed: " + msg)
    match report_path {
      Some(rp) => {
        let md = "# MARS project checklist verification\n\n" +
          passed_steps.to_string() +
          "/10 checklist steps passed.\n" +
          join_sep(report, "\n") +
          "\n"
        ignore(@fs.write_string_to_file(rp, md) catch { _ => () })
      }
      None => ()
    }
    Err(msg)
  }

  fn log_step(n : Int, title : String) -> Unit {
    if verbose {
      println("[" + n.to_string() + "/10] " + title)
      host_flush_stdout()
    }
    report.push("\n## " + n.to_string() + ". " + title + "\n")
  }

  fn apply_mutation_copy(
    key : String,
    spec : MutationSpec,
  ) -> Result[String, String] {
    let temp = scratch + "/" + key
    match copy_dir_recursive(project_dir, temp) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let target = resolve_rel_path(temp, spec.file)
    let old_hash = match sha256_file_hex(target) {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    match replace_once_file(target, spec.before, spec.after) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    report.push(
      "\nIn `" +
      spec.file +
      "`, replaced `" +
      spec.before +
      "` with `" +
      spec.after +
      "`.",
    )
    let mod_full = resolve_rel_path(temp, cfg.module_file)
    if target != mod_full {
      let new_hash = match sha256_file_hex(target) {
        Ok(h) => h
        Err(e) => return Err(e)
      }
      match replace_once_file(mod_full, old_hash, new_hash) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      report.push("\nUpdated input pin to `" + new_hash + "`.")
    }
    Ok(temp)
  }

  // [1/10] Validate DrWatt identities & strict EARS
  log_step(1, "Validate DrWatt identities and strict EARS")
  let (reqs, ears_lines) = match
    validate_drwatt_manifest_native(project_dir, cfg.manifest, true) {
    Ok(x) => x
    Err(e) => return finish_fail("Step 1: " + e)
  }
  for l in ears_lines {
    report.push("- " + l)
  }
  match drwatt_override {
    Some(drw) if drw.length() > 0 => {
      let (rc1, out1, err1) = run_capture(
        [drw, "--root", ".", "validate"],
        project_dir,
        [],
      )
      if rc1 != 0 {
        return finish_fail(
          "Step 1: external drwatt validate failed: " +
          bytes_to_string_lossy(out1) +
          err1,
        )
      }
      let (rc2, out2, err2) = run_capture(
        [drw, "--root", ".", "ears", "--strict"],
        project_dir,
        [],
      )
      if rc2 != 0 {
        return finish_fail(
          "Step 1: external drwatt ears --strict failed: " +
          bytes_to_string_lossy(out2) +
          err2,
        )
      }
    }
    _ => ()
  }
  passed_steps = 1

  // [2/10] Explore the model, witness and mutants
  log_step(2, "Explore the model, witness and mutants")
  let (g_rc, g_out, g_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["emit-graph", cfg.module_file],
  )
  if g_rc != 0 {
    return finish_fail("Step 2: emit-graph failed: " + g_out + g_err)
  }
  let g_schema_errs = @emit.validate_graph_schema(g_out)
  if !g_schema_errs.is_empty() {
    return finish_fail(
      "Step 2: emit-graph schema failed: " + join_sep(g_schema_errs, "; "),
    )
  }
  let graph_sha = sha256_bytes_hex(@utf8.encode(g_out))
  report.push("\nResolved graph SHA-256: `" + graph_sha + "`.")
  let graph_json = @json.parse(g_out) catch {
    _ => return finish_fail("Step 2: cannot parse emit-graph JSON")
  }
  let graph_obj = match graph_json {
    Object(o) => o
    _ => return finish_fail("Step 2: graph root not an object")
  }
  let graph_module = json_str_field(graph_obj, "module")
  let graph_rows : Array[Map[String, Json]] = []
  match graph_obj.get("rows") {
    Some(Array(rs)) =>
      for r in rs {
        match r {
          Object(rm) => graph_rows.push(rm)
          _ => ()
        }
      }
    _ => return finish_fail("Step 2: graph missing rows array")
  }
  let quint_rows : Array[Map[String, Json]] = []
  for r in graph_rows {
    if json_str_field(r, "kind") == "quint" {
      quint_rows.push(r)
    }
  }
  if quint_rows.length() != 1 {
    return finish_fail(
      "Step 2: expected exactly 1 quint row, got " +
      quint_rows.length().to_string(),
    )
  }
  let qrow = quint_rows[0]
  let main_entries = extract_field_entries(qrow, "main")
  let file_entries = extract_field_entries(qrow, "file")
  let ir_entries = extract_field_entries(qrow, "ir")
  let proofs_entries = extract_field_entries(qrow, "proofs")
  let checks_entries = extract_field_entries(qrow, "checks")
  let conj_entries = extract_field_entries(qrow, "conjunction")
  let witness_entries = extract_field_entries(qrow, "witness")
  let mutant_entries = extract_field_entries(qrow, "mutant")
  let models_entries = extract_field_entries(qrow, "models")
  if main_entries.is_empty() ||
     file_entries.is_empty() ||
     checks_entries.is_empty() ||
     conj_entries.is_empty() ||
     witness_entries.is_empty() ||
     proofs_entries.is_empty() ||
     ir_entries.is_empty() {
    return finish_fail("Step 2: quint row missing required metadata fields")
  }
  let q_main = main_entries[0][0]
  let q_source = file_entries[0][0]
  let q_witness = witness_entries[0][0]
  let q_checks : Array[String] = []
  for tok in checks_entries[0] {
    if tok != "," {
      q_checks.push(tok)
    }
  }
  let conj_toks = conj_entries[0]
  if conj_toks.length() < 3 {
    return finish_fail("Step 2: malformed conjunction field")
  }
  let q_aggregate = conj_toks[0]
  let q_components : Array[String] = []
  for ci = 2; ci < conj_toks.length(); ci = ci + 1 {
    if conj_toks[ci] != "," {
      q_components.push(conj_toks[ci])
    }
  }
  let comp_plus_agg = q_components.copy()
  comp_plus_agg.push(q_aggregate)
  if q_components.length() < 2 || !str_sets_equal(comp_plus_agg, q_checks) {
    return finish_fail(
      "Step 2: conjunction components + aggregate do not match checks",
    )
  }
  if mutant_entries.is_empty() {
    return finish_fail("Step 2: expected at least one mutant")
  }
  // quint typecheck
  let (tc_rc, tc_out, tc_err) = run_capture(
    ["quint", "typecheck", q_source],
    project_dir,
    [],
  )
  if tc_rc != 0 {
    return finish_fail(
      "Step 2: quint typecheck failed: " + bytes_to_string_lossy(tc_out) + tc_err,
    )
  }
  // quint verify main model on all invariants
  let v_argv : Array[String] = [
    "quint", "verify", q_source, "--backend", "veil", "--main", q_main, "--invariants",
  ]
  for inv in q_checks {
    v_argv.push(inv)
  }
  let (v_rc, v_out, v_err) = run_capture(v_argv, project_dir, [])
  if v_rc != 0 {
    return finish_fail(
      "Step 2: quint verify failed: " + bytes_to_string_lossy(v_out) + v_err,
    )
  }
  // witness observation
  let (w_rc, w_out_b, w_err) = run_capture(
    [
      "quint", "verify", q_source, "--backend", "veil", "--main", q_main,
      "--no-invariant", "--observation", q_witness,
    ],
    project_dir,
    [],
  )
  let w_out = bytes_to_string_lossy(w_out_b)
  if w_rc != 0 || !w_out.contains("[observed] Observed " + q_witness) {
    return finish_fail(
      "Step 2: missing reachable witness " + q_witness + ": " + w_out + w_err,
    )
  }
  // Mutant matrix via Veil
  for mut_toks in mutant_entries {
    // Format: [label, "file", path, "sha256", pin, "expect", "violates", inv1, ",", inv2, ...]
    if mut_toks.length() < 8 {
      return finish_fail("Step 2: malformed mutant field")
    }
    let m_label = mut_toks[0]
    let m_path = mut_toks[2]
    let m_pin = mut_toks[4]
    let actual_m_sha = match sha256_file_hex(resolve_rel_path(project_dir, m_path)) {
      Ok(h) => h
      Err(e) => return finish_fail("Step 2: " + e)
    }
    if actual_m_sha != m_pin {
      return finish_fail("Step 2: stale mutant pin for " + m_label)
    }
    let expected_viol : Array[String] = []
    for mi = 7; mi < mut_toks.length(); mi = mi + 1 {
      let inv = mut_toks[mi]
      if inv != "," {
        if !str_set_contains(q_checks, inv) {
          return finish_fail(
            "Step 2: unexpected mutant target '" + inv + "' in " + m_label,
          )
        }
        expected_viol.push(inv)
      }
    }
    for inv in q_checks {
      let holds = !str_set_contains(expected_viol, inv)
      let (mrc, mout_b, merr) = run_capture(
        [
          "quint", "verify", m_path, "--backend", "veil", "--main", q_main,
          "--invariants", inv,
        ],
        project_dir,
        [],
      )
      let mcomb = bytes_to_string_lossy(mout_b) + merr
      if (mrc == 0) != holds {
        return finish_fail(
          "Step 2: mutant " +
          m_label +
          " x " +
          inv +
          " unexpected exit " +
          mrc.to_string(),
        )
      }
      let verdict = if holds {
        "[ok] No violation found"
      } else {
        "[violation] Found an issue"
      }
      if !mcomb.contains(verdict) {
        return finish_fail(
          "Step 2: missing '" + verdict + "' for " + m_label + " x " + inv,
        )
      }
    }
  }
  passed_steps = 2

  // [3/10] Resolve the graph and cover every source statement
  log_step(3, "Resolve the graph and cover every source statement")
  let (c_rc, c_out, c_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["check", cfg.module_file, "--fresh", "--format", "json"],
  )
  if c_rc != 0 {
    return finish_fail("Step 3: check --fresh failed: " + c_out + c_err)
  }
  let c_errs = @emit.validate_diagnostic_schema(c_out)
  if !c_errs.is_empty() {
    return finish_fail(
      "Step 3: check --fresh schema failed: " + join_sep(c_errs, "; "),
    )
  }
  let (cov_rc, cov_out, cov_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["coverage", cfg.module_file, "--format", "json"],
  )
  if cov_rc != 0 {
    return finish_fail("Step 3: coverage failed: " + cov_out + cov_err)
  }
  let cov_json = @json.parse(cov_out) catch {
    _ => return finish_fail("Step 3: invalid coverage JSON")
  }
  match cov_json {
    Object(cm) =>
      if cm.get("ok") != Some(Json::boolean(true)) ||
         json_int_field(cm, "total_sources") != Some(reqs.length()) ||
         json_int_field(cm, "covered_sources") != Some(reqs.length()) {
        return finish_fail("Step 3: incomplete source coverage: " + cov_out)
      }
    _ => return finish_fail("Step 3: coverage JSON not an object")
  }
  // Exact (uid, digest) set parity between graph covers and manifest reqs
  let graph_covers : Array[String] = []
  let rows_by_local : Map[String, Map[String, Json]] = Map([])
  for r in graph_rows {
    rows_by_local[json_str_field(r, "local_id")] = r
    match r.get("covers") {
      Some(Array(cs)) =>
        for c in cs {
          match c {
            Object(cm) =>
              graph_covers.push(
                json_str_field(cm, "uid") + "|" + json_str_field(cm, "digest"),
              )
            _ => ()
          }
        }
      _ => ()
    }
  }
  let req_pairs : Array[String] = []
  for r in reqs {
    req_pairs.push(r.uid + "|" + r.statement_digest)
  }
  if !str_sets_equal(graph_covers, req_pairs) {
    return finish_fail("Step 3: coverage (uid, digest) identity mismatch")
  }
  // Verify every check invariant is mapped to a model-scoped veil proof row
  if models_entries.length() != q_checks.length() {
    return finish_fail("Step 3: incomplete invariant mapping in quint models")
  }
  let mapped_invs : Array[String] = []
  for me in models_entries {
    if me.length() < 2 {
      return finish_fail("Step 3: malformed models entry")
    }
    let inv = me[0]
    let row_name = me[1]
    mapped_invs.push(inv)
    match rows_by_local.get(row_name) {
      Some(rm) => {
        let p_entries = extract_field_entries(rm, "proof")
        if json_str_field(rm, "scope") != "model" ||
           p_entries.is_empty() ||
           p_entries[0].is_empty() ||
           p_entries[0][0] != "veil" ||
           p_entries[0][p_entries[0].length() - 1] != inv {
          return finish_fail("Step 3: missing scoped veil proof for " + inv)
        }
      }
      None => return finish_fail("Step 3: models references unknown row " + row_name)
    }
  }
  if !str_sets_equal(mapped_invs, q_checks) {
    return finish_fail("Step 3: unmapped quint invariant")
  }
  // Verify file, ir, proofs pins on disk
  for pair in [
    ("file", file_entries[0]),
    ("ir", ir_entries[0]),
    ("proofs", proofs_entries[0]),
  ] {
    let fname = pair.0
    let toks = pair.1
    if toks.length() < 3 {
      return finish_fail("Step 3: malformed pin for " + fname)
    }
    let actual = match sha256_file_hex(resolve_rel_path(project_dir, toks[0])) {
      Ok(h) => h
      Err(e) => return finish_fail("Step 3: " + e)
    }
    if actual != toks[2] {
      return finish_fail("Step 3: stale artifact pin for " + fname)
    }
  }
  passed_steps = 3

  // [4/10] Audit the inductive model proofs
  log_step(4, "Audit the inductive model proofs")
  let proofs_path = proofs_entries[0][0]
  let p_argv : Array[String] = [
    "quint", "verify", q_source, "--backend", "veil", "--main", q_main,
    "--proofs", proofs_path, "--invariants",
  ]
  for inv in q_checks {
    p_argv.push(inv)
  }
  let (p_rc, p_out_b, p_err) = run_capture(p_argv, project_dir, [])
  let p_out = bytes_to_string_lossy(p_out_b)
  if p_rc != 0 {
    return finish_fail("Step 4: veil proofs audit failed: " + p_out + p_err)
  }
  for inv in q_checks {
    if !p_out.contains("✓ " + inv + " is proved") {
      return finish_fail("Step 4: missing audited proof of " + inv)
    }
  }
  passed_steps = 4

  // [5/10] Edit one source statement (stale-source propagation)
  log_step(5, "Edit one source statement")
  let stale_dir = scratch + "/stale-source"
  match copy_dir_recursive(project_dir, stale_dir) {
    Ok(_) => ()
    Err(e) => return finish_fail("Step 5: " + e)
  }
  let stale_manifest_path = resolve_rel_path(stale_dir, cfg.manifest)
  let stale_raw = @fs.read_file_to_string(stale_manifest_path) catch {
    _ => return finish_fail("Step 5: cannot read copied manifest")
  }
  let stale_parsed = @json.parse(stale_raw) catch {
    _ => return finish_fail("Step 5: invalid JSON in copied manifest")
  }
  let mut mutated_uid = ""
  let new_manifest_json = match stale_parsed {
    Object(root) => {
      let mut found_count = 0
      let new_reqs : Array[Json] = []
      match root.get("requirements") {
        Some(Array(xs)) =>
          for item in xs {
            match item {
              Object(rm) =>
                if json_str_field(rm, "id") == cfg.changed_requirement {
                  found_count = found_count + 1
                  let old_stmt = json_str_field(rm, "statement")
                  if old_stmt == cfg.new_statement {
                    return finish_fail(
                      "Step 5: source mutation must change the EARS sentence",
                    )
                  }
                  mutated_uid = json_str_field(rm, "uid")
                  let updated_rm : Map[String, Json] = Map([])
                  for k, v in rm {
                    updated_rm[k] = v
                  }
                  updated_rm["statement"] = Json::string(cfg.new_statement)
                  updated_rm["statement_digest"] = Json::string(
                    compute_drwatt_statement_digest(cfg.new_statement),
                  )
                  new_reqs.push(Json::object(updated_rm))
                } else {
                  new_reqs.push(item)
                }
              _ => new_reqs.push(item)
            }
          }
        _ => return finish_fail("Step 5: manifest missing requirements")
      }
      if found_count != 1 {
        return finish_fail(
          "Step 5: expected 1 occurrence of changed_requirement " +
          cfg.changed_requirement,
        )
      }
      let new_root : Map[String, Json] = Map([])
      for k, v in root {
        new_root[k] = v
      }
      new_root["requirements"] = Json::array(new_reqs)
      Json::object(new_root)
    }
    _ => return finish_fail("Step 5: manifest root not object")
  }
  @fs.write_string_to_file(
    stale_manifest_path,
    format_json_pretty(new_manifest_json),
  ) catch {
    _ => return finish_fail("Step 5: cannot write mutated manifest")
  }
  match validate_drwatt_manifest_native(stale_dir, cfg.manifest, false) {
    Ok(_) => ()
    Err(e) => return finish_fail("Step 5: mutated manifest invalid: " + e)
  }
  // Find covering owner rows for mutated_uid
  let owners : Array[String] = []
  for r in graph_rows {
    let rid = json_str_field(r, "id")
    match r.get("covers") {
      Some(Array(cs)) =>
        for c in cs {
          match c {
            Object(cm) =>
              if json_str_field(cm, "uid") == mutated_uid &&
                 !str_set_contains(owners, rid) {
                owners.push(rid)
              }
            _ => ()
          }
        }
      _ => ()
    }
  }
  if owners.is_empty() {
    return finish_fail(
      "Step 5: edited statement has no covering rows in graph",
    )
  }
  let (sc_rc, sc_out, sc_err) = run_mars_tool(
    compiler_exe,
    stale_dir,
    ["check", cfg.module_file, "--fresh", "--format", "json"],
  )
  if sc_rc == 0 {
    return finish_fail("Step 5: stale source unexpectedly passed check --fresh")
  }
  for owner in owners {
    match
      check_diag_json(
        sc_out,
        ["MARS-E053", "stale-source"],
        "stale-source",
        graph_module,
        Some(owner),
        "Step 5 stale check (" + owner + ")",
      ) {
      Ok(_) => ()
      Err(e) => return finish_fail(e + " | stderr=" + sc_err)
    }
  }
  let (sg_rc, sg_out, sg_err) = run_mars_tool(
    compiler_exe,
    stale_dir,
    ["emit-graph", cfg.module_file],
  )
  if sg_rc == 0 {
    return finish_fail("Step 5: stale emit-graph unexpectedly succeeded")
  }
  let sg_errs = @emit.validate_graph_schema(sg_out)
  if !sg_errs.is_empty() {
    return finish_fail(
      "Step 5: stale emit-graph schema failed: " + join_sep(sg_errs, "; ") + sg_err,
    )
  }
  let sg_json = @json.parse(sg_out) catch {
    _ => return finish_fail("Step 5: cannot parse stale graph JSON")
  }
  let marked_stale : Array[String] = []
  match sg_json {
    Object(so) =>
      match so.get("rows") {
        Some(Array(srs)) =>
          for sr in srs {
            match sr {
              Object(srm) =>
                if json_str_field(srm, "status") == "stale-source" {
                  marked_stale.push(json_str_field(srm, "id"))
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  if !str_sets_equal(marked_stale, owners) {
    return finish_fail(
      "Step 5: stale graph rows [" +
      join_sep(marked_stale, ", ") +
      "] != owners [" +
      join_sep(owners, ", ") +
      "]",
    )
  }
  passed_steps = 5

  // [6/10] Remove a premise and weaken its drop certificate
  log_step(6, "Remove a premise and weaken its drop certificate")
  let rp_dir = match apply_mutation_copy("remove_premise", cfg.remove_premise) {
    Ok(d) => d
    Err(e) => return finish_fail("Step 6: " + e)
  }
  let lean_argv = match lean_pinned_argv(["-DwarningAsError=true", cfg.remove_premise.file], rp_dir) {
    Ok(a) => a
    Err(e) => return finish_fail("Step 6: " + e)
  }
  let (rp_rc, rp_out_b, rp_err) = run_capture(lean_argv, rp_dir, [])
  let rp_comb = bytes_to_string_lossy(rp_out_b) + rp_err
  if rp_rc == 0 {
    return finish_fail("Step 6: remove_premise unexpectedly succeeded in Lean")
  }
  if cfg.remove_premise.lean_failure.length() > 0 &&
     !rp_comb.contains(cfg.remove_premise.lean_failure) {
    return finish_fail(
      "Step 6: removed premise failed without expected '" +
      cfg.remove_premise.lean_failure +
      "'",
    )
  }
  let dc_dir = match
    apply_mutation_copy("drop_certificate", cfg.drop_certificate) {
    Ok(d) => d
    Err(e) => return finish_fail("Step 6: " + e)
  }
  let lean_argv = match lean_pinned_argv(["-DwarningAsError=true", cfg.drop_certificate.file], dc_dir) {
    Ok(a) => a
    Err(e) => return finish_fail("Step 6: " + e)
  }
  let (dc_lrc, dc_lout_b, dc_lerr) = run_capture(lean_argv, dc_dir, [])
  if dc_lrc != 0 {
    return finish_fail(
      "Step 6: weakened drop certificate did not typecheck standalone in Lean: " +
      bytes_to_string_lossy(dc_lout_b) +
      dc_lerr,
    )
  }
  let (dc_arc, dc_aout, dc_aerr) = run_mars_tool(
    compiler_exe,
    dc_dir,
    ["audit", cfg.module_file],
  )
  let dc_comb = dc_aout + "\n" + dc_aerr
  if dc_arc == 0 {
    return finish_fail("Step 6: audit unexpectedly accepted weakened drop certificate")
  }
  let has_dc_reason = contains_ci(dc_comb, "mismatch") ||
    contains_ci(dc_comb, "wrong type") ||
    contains_ci(dc_comb, "different type")
  if !dc_comb.contains(cfg.drop_certificate.name) || !has_dc_reason {
    return finish_fail(
      "Step 6: audit must reject insufficient drop certificate '" +
      cfg.drop_certificate.name +
      "': " +
      dc_comb,
    )
  }
  passed_steps = 6

  // [7/10] Substitute a closed conclusion
  log_step(7, "Substitute a closed conclusion")
  let cp_dir = match apply_mutation_copy("closed_prop", cfg.closed_prop) {
    Ok(d) => d
    Err(e) => return finish_fail("Step 7: " + e)
  }
  let (cp_rc, cp_out, cp_err) = run_mars_tool(
    compiler_exe,
    cp_dir,
    ["check", cfg.module_file, "--fresh", "--format", "json"],
  )
  if cp_rc == 0 {
    return finish_fail("Step 7: closed conclusion unexpectedly passed")
  }
  match
    check_diag_json(
      cp_out,
      ["MARS-E011", "closed-prop"],
      "closed-prop",
      graph_module,
      if cfg.closed_prop.row.length() > 0 {
        Some(cfg.closed_prop.row)
      } else {
        None
      },
      "Step 7 closed-prop",
    ) {
    Ok(_) => ()
    Err(e) => return finish_fail(e + " | stderr=" + cp_err)
  }
  passed_steps = 7

  // [8/10] Weaken a WHERE premise
  log_step(8, "Weaken a WHERE premise")
  let ww_dir = match apply_mutation_copy("weaken_where", cfg.weaken_where) {
    Ok(d) => d
    Err(e) => return finish_fail("Step 8: " + e)
  }
  let (ww_rc, ww_out, ww_err) = run_mars_tool(
    compiler_exe,
    ww_dir,
    ["audit", cfg.module_file],
  )
  let ww_comb = ww_out + "\n" + ww_err
  if ww_rc == 0 {
    return finish_fail("Step 8: weakened WHERE premise unexpectedly passed audit")
  }
  let has_ww_reason = contains_ci(ww_comb, "fidelity") ||
    contains_ci(ww_comb, "mismatch") ||
    contains_ci(ww_comb, "wrong type") ||
    contains_ci(ww_comb, "different type") ||
    contains_ci(ww_comb, "weakened")
  if (cfg.weaken_where.row.length() > 0 && !ww_comb.contains(cfg.weaken_where.row)) ||
     !has_ww_reason {
    return finish_fail(
      "Step 8: audit must identify weakened WHERE premise on '" +
      cfg.weaken_where.row +
      "': " +
      ww_comb,
    )
  }
  passed_steps = 8

  // [9/10] Audit a partial module with typed obligations
  log_step(9, "Audit a partial module with typed obligations")
  let lean_out_path = scratch + "/Obligations.lean"
  let (el_rc, el_out, el_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["emit-lean", cfg.module_file, "-o", lean_out_path],
  )
  if el_rc != 0 {
    return finish_fail("Step 9: emit-lean failed: " + el_out + el_err)
  }
  let emitted_lean = @fs.read_file_to_string(lean_out_path) catch {
    _ => return finish_fail("Step 9: emit-lean did not write " + lean_out_path)
  }
  if emitted_lean.contains("→ True") || !emitted_lean.contains("OWED") {
    return finish_fail("Step 9: emitted Lean scaffold invalid")
  }
  let (au_rc, au_out, au_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["audit", cfg.module_file],
  )
  let au_comb = au_out + "\n" + au_err
  if au_rc != 0 {
    return finish_fail("Step 9: audit failed: " + au_comb)
  }
  let owed_lines : Array[String] = []
  for raw_l in split_lines_lf(au_comb) {
    let tl = trim_str(raw_l)
    if tl.has_prefix("OWED ") {
      owed_lines.push(tl)
    }
  }
  if owed_lines.length() != cfg.owed.length() {
    return finish_fail(
      "Step 9: expected " +
      cfg.owed.length().to_string() +
      " OWED lines, got " +
      owed_lines.length().to_string(),
    )
  }
  for name in cfg.owed {
    let mut matched = false
    for l in owed_lines {
      if l.contains(name) && l.contains(":") {
        matched = true
        break
      }
    }
    if !matched {
      return finish_fail(
        "Step 9: missing typed OWED line with ':' for " + name,
      )
    }
  }
  let (st_rc, st_out, st_err) = run_mars_tool(
    compiler_exe,
    project_dir,
    ["status", cfg.module_file, "--json", "--audit"],
  )
  if st_rc != 0 {
    return finish_fail("Step 9: status --json --audit failed: " + st_out + st_err)
  }
  let st_json = @json.parse(st_out) catch {
    _ => return finish_fail("Step 9: invalid status JSON")
  }
  match st_json {
    Object(sm) => {
      if sm.get("release_ready") != Some(Json::boolean(false)) {
        return finish_fail("Step 9: partial module must have release_ready == false")
      }
      let blockers : Array[String] = []
      match sm.get("blockers") {
        Some(Array(bs)) =>
          for b in bs {
            match b {
              String(s) => blockers.push(s)
              _ => ()
            }
          }
        _ => return finish_fail("Step 9: status missing blockers array")
      }
      if !str_sets_equal(blockers, cfg.owed) {
        return finish_fail(
          "Step 9: blockers [" +
          join_sep(blockers, ", ") +
          "] != expected owed [" +
          join_sep(cfg.owed, ", ") +
          "]",
        )
      }
      match sm.get("counts") {
        Some(Object(cm)) =>
          match cm.get("MUST") {
            Some(Object(must_m)) => {
              let mod_proved = match must_m.get("model") {
                Some(Object(mm)) =>
                  match json_int_field(mm, "proved") {
                    Some(v) => v
                    None =>
                      match json_int_field(mm, "model-proved") {
                        Some(v) => v
                        None => -1
                      }
                  }
                _ => -1
              }
              let (impl_proved, impl_owed) = match must_m.get("implementation") {
                Some(Object(im)) => {
                  let pr = match json_int_field(im, "proved") {
                    Some(v) => v
                    None =>
                      match json_int_field(im, "implementation-proved") {
                        Some(v) => v
                        None => 0
                      }
                  }
                  let ow = match json_int_field(im, "owed") {
                    Some(v) => v
                    None => -1
                  }
                  (pr, ow)
                }
                _ => (-1, -1)
              }
              if mod_proved != q_checks.length() ||
                 impl_owed != cfg.owed.length() ||
                 impl_proved < 1 {
                return finish_fail(
                  "Step 9: audited MUST counts mismatch: model_proved=" +
                  mod_proved.to_string() +
                  " impl_proved=" +
                  impl_proved.to_string() +
                  " impl_owed=" +
                  impl_owed.to_string(),
                )
              }
            }
            _ => return finish_fail("Step 9: status missing counts.MUST")
          }
        _ => return finish_fail("Step 9: status missing counts")
      }
    }
    _ => return finish_fail("Step 9: status payload not an object")
  }
  passed_steps = 9

  // [10/10] Run from a renamed project with no Python glue
  log_step(10, "Run from a renamed project with no Python glue")
  let fresh_dir = scratch + "/fresh-project"
  match copy_dir_recursive(project_dir, fresh_dir) {
    Ok(_) => ()
    Err(e) => return finish_fail("Step 10: " + e)
  }
  let py_files : Array[String] = []
  find_py_files_recursive(fresh_dir, "", py_files)
  if !py_files.is_empty() {
    return finish_fail(
      "Step 10: project contains Python glue: " + join_sep(py_files, ", "),
    )
  }
  match
    replace_once_file(
      resolve_rel_path(fresh_dir, cfg.module_file),
      "module " + graph_module + " version ",
      "module IndependentProject version ",
    ) {
    Ok(_) => ()
    Err(e) => return finish_fail("Step 10: " + e)
  }
  let (fc_rc, fc_out, fc_err) = run_mars_tool(
    compiler_exe,
    fresh_dir,
    ["check", cfg.module_file, "--fresh"],
  )
  if fc_rc != 0 {
    return finish_fail(
      "Step 10: renamed project check --fresh failed: " + fc_out + fc_err,
    )
  }
  let (fcov_rc, fcov_out, fcov_err) = run_mars_tool(
    compiler_exe,
    fresh_dir,
    ["coverage", cfg.module_file, "--format", "json"],
  )
  if fcov_rc != 0 {
    return finish_fail(
      "Step 10: renamed project coverage failed: " + fcov_out + fcov_err,
    )
  }
  report.push(
    "\nThe renamed project passed with its original Quint, Lean and DrWatt files and zero Python glue.",
  )
  passed_steps = 10

  host_rm_rf(scratch)
  let summary = passed_steps.to_string() + "/10 checklist steps passed."
  let full_md = "# MARS project checklist verification\n\n" +
    summary +
    " The graph covers " +
    reqs.length().to_string() +
    " source identities. Veil verifies " +
    q_components.length().to_string() +
    " invariants and their conjunction. The audit leaves " +
    cfg.owed.length().to_string() +
    " implementation obligations open.\n" +
    join_sep(report, "\n") +
    "\n"
  match report_path {
    Some(rp) => {
      @fs.write_string_to_file(rp, full_md) catch {
        _ => return Err("failed to write checklist report to " + rp)
      }
    }
    None => ()
  }
  Ok((passed_steps, full_md))
}

///|
fn cmd_verify_checklist(args : Array[String]) -> Unit {
  let mut case_path : String? = None
  let mut report_path : String? = None
  let mut drwatt_override : String? = None
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--report" {
      if i + 1 >= args.length() {
        println("error: --report requires a file path")
        @env.exit(2)
      }
      report_path = Some(args[i + 1])
      i = i + 2
    } else if a == "--drwatt" {
      if i + 1 >= args.length() {
        println("error: --drwatt requires an executable path")
        @env.exit(2)
      }
      drwatt_override = Some(args[i + 1])
      i = i + 2
    } else if a.has_prefix("-") {
      println("error: unsupported option '" + a + "' for subcommand 'verify-checklist'")
      @env.exit(2)
    } else {
      match case_path {
        None => case_path = Some(a)
        Some(_) => {
          println("Usage: mars1 verify-checklist <checklist.toml> [--report <path>] [--drwatt <exe>]")
          @env.exit(2)
        }
      }
      i = i + 1
    }
  }
  let target = match case_path {
    Some(p) => p
    None => {
      println("Usage: mars1 verify-checklist <checklist.toml> [--report <path>] [--drwatt <exe>]")
      @env.exit(2)
      ""
    }
  }
  match
    run_verify_checklist(
      target,
      report_path,
      drwatt_override,
      resolve_self_exe_path(),
      true,
    ) {
    Ok((n, _)) => println(n.to_string() + "/10 checklist steps passed.")
    Err(e) => {
      println("FAIL: " + e)
      @env.exit(1)
    }
  }
}
