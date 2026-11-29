///|
/// Parse JSON array output of `moon ide peek-def --json`.
pub fn parse_peek_def_json(
  output : String,
) -> Array[DefLocation] raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  if trimmed.is_empty() || trimmed == "null" {
    return []
  }
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  guard parsed is Array(arr) else {
    raise InvalidJson(msg="expected JSON array from moon ide peek-def --json")
  }
  let defs : Array[DefLocation] = []
  for item in arr {
    guard item is Object(obj) else {
      raise InvalidJson(msg="expected object in peek-def array")
    }
    let path = json_str_field(obj, "path")
    let range = parse_range(json_str_field(obj, "range"))
    defs.push({ path, range, })
  }
  defs
}

///|
fn parse_ref_object(
  obj : Map[String, Json],
) -> ReferenceLocation raise ToolchainParseError {
  let path = json_str_field(obj, "path")
  let range = parse_range(json_str_field(obj, "range"))
  let is_test = match obj.get("is_test") {
    Some(True) => true
    _ => false
  }
  { path, range, is_test, }
}

///|
/// Parse JSON output of `moon ide find-references --json` (accepts `null` as empty).
pub fn parse_find_references_json(
  output : String,
) -> Array[ReferenceLocation] raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  if trimmed.is_empty() || trimmed == "null" {
    return []
  }
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  if parsed is Null {
    return []
  }
  guard parsed is Array(arr) else {
    raise InvalidJson(
      msg="expected JSON array or null from moon ide find-references --json",
    )
  }
  let refs : Array[ReferenceLocation] = []
  for item in arr {
    guard item is Object(obj) else {
      raise InvalidJson(msg="expected object in find-references array")
    }
    refs.push(parse_ref_object(obj))
  }
  refs
}

///|
fn parse_hover_object(
  obj : Map[String, Json],
) -> HoverResult raise ToolchainParseError {
  let range = parse_range(json_str_field(obj, "range"))
  let contents : Array[String] = []
  match obj.get("contents") {
    Some(Array(arr)) =>
      for c in arr {
        match c {
          String(s) => contents.push(s)
          _ => ()
        }
      }
    Some(_) => raise InvalidJson(msg="hover contents must be array")
    None => raise InvalidJson(msg="hover missing contents")
  }
  { range, contents, }
}

///|
/// Parse single-location JSON output of `moon ide hover --json`.
pub fn parse_hover_json(
  output : String,
) -> HoverResult raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  guard parsed is Object(obj) else {
    raise InvalidJson(msg="expected JSON object from moon ide hover --json")
  }
  parse_hover_object(obj)
}

///|
/// Parse multi-`--loc` batch JSON array from `moon ide hover --json`.
pub fn parse_hover_batch_json(
  output : String,
) -> Array[BatchHoverEntry] raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  guard parsed is Array(arr) else {
    raise InvalidJson(msg="expected JSON array for batch hover")
  }
  let out : Array[BatchHoverEntry] = []
  for item in arr {
    guard item is Object(obj) else {
      raise InvalidJson(msg="expected object in batch hover array")
    }
    let loc = json_str_field(obj, "loc")
    let result : HoverResult? = match obj.get("result") {
      Some(Object(robj)) => Some(parse_hover_object(robj))
      _ => None
    }
    let error : String? = match obj.get("error") {
      Some(String(s)) => Some(s)
      _ => None
    }
    out.push({ loc, result, error, })
  }
  out
}

///|
/// Parse JSON array output of `moon ide workspace-symbols --json`.
pub fn parse_workspace_symbols_json(
  output : String,
) -> Array[WorkspaceSymbol] raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  if trimmed.is_empty() || trimmed == "null" {
    return []
  }
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  guard parsed is Array(arr) else {
    raise InvalidJson(
      msg="expected JSON array from moon ide workspace-symbols --json",
    )
  }
  let symbols : Array[WorkspaceSymbol] = []
  for item in arr {
    guard item is Object(obj) else {
      raise InvalidJson(msg="expected object in workspace-symbols array")
    }
    let name = json_str_field(obj, "name")
    let kind = json_str_field(obj, "kind")
    guard obj.get("location") is Some(Object(loc_obj)) else {
      raise InvalidJson(msg="workspace symbol missing location object")
    }
    let path = json_str_field(loc_obj, "path")
    let range = parse_range(json_str_field(loc_obj, "range"))
    symbols.push({ name, kind, path, range, })
  }
  symbols
}

///|
/// Parse JSON array output of `moon ide codelens <file>`.
pub fn parse_codelens_json(
  output : String,
) -> Array[CodeLensEntry] raise ToolchainParseError {
  let trimmed = output.trim().to_owned()
  if trimmed.is_empty() || trimmed == "null" {
    return []
  }
  let parsed = @json.parse(trimmed) catch {
    err => raise InvalidJson(msg=err.to_string())
  }
  guard parsed is Array(arr) else {
    raise InvalidJson(msg="expected JSON array from moon ide codelens")
  }
  let entries : Array[CodeLensEntry] = []
  for item in arr {
    guard item is Object(obj) else {
      raise InvalidJson(msg="expected object in codelens array")
    }
    let range = parse_range(json_str_field(obj, "range"))
    guard obj.get("command") is Some(Object(cmd_obj)) else {
      raise InvalidJson(msg="codelens entry missing command object")
    }
    let title = json_str_field(cmd_obj, "title")
    let command = json_str_field(cmd_obj, "command")
    let mut target_path : String? = None
    let mut target_pos : SourceRange? = None
    let locations : Array[ReferenceLocation] = []
    match cmd_obj.get("arguments") {
      Some(Array(args_arr)) => {
        if args_arr.length() >= 1 {
          match args_arr[0] {
            String(s) => target_path = Some(s)
            _ => ()
          }
        }
        if args_arr.length() >= 2 {
          match args_arr[1] {
            String(r_str) => target_pos = Some(parse_range(r_str))
            _ => ()
          }
        }
        if args_arr.length() >= 3 {
          match args_arr[2] {
            Array(loc_arr) =>
              for l in loc_arr {
                match l {
                  Object(lobj) => locations.push(parse_ref_object(lobj))
                  _ => ()
                }
              }
            _ => ()
          }
        }
      }
      _ => ()
    }
    entries.push({ range, title, command, target_path, target_pos, locations, })
  }
  entries
}

///|
/// Parse patch-style edit list output from `moon ide rename` (without `--apply`).
pub fn parse_rename_patch(output : String) -> Array[RenameFilePatch] {
  let patches : Array[RenameFilePatch] = []
  let normalized = canonicalize_text_lf(output)
  let mut current_path : String? = None
  let mut current_hunks : Array[RenameHunk] = []
  let mut in_hunk = false
  let mut removed : Array[String] = []
  let mut added : Array[String] = []
  let flush_hunk = () => {
    if in_hunk && (!removed.is_empty() || !added.is_empty()) {
      current_hunks.push({ removed, added, })
    }
    removed = []
    added = []
    in_hunk = false
  }
  let flush_file = () => {
    flush_hunk()
    match current_path {
      Some(path) => patches.push({ path, hunks: current_hunks, })
      None => ()
    }
    current_path = None
    current_hunks = []
  }
  for line_v in normalized.split("\n") {
    let line = line_v.to_owned()
    if line == "*** Begin Patch" {
      continue
    }
    if line == "*** End Patch" {
      flush_file()
      break
    }
    if line.strip_prefix("*** Update File: ") is Some(path_v) {
      flush_file()
      current_path = Some(path_v.trim().to_owned())
      continue
    }
    if line.has_prefix("@@") {
      flush_hunk()
      in_hunk = true
      continue
    }
    if in_hunk {
      if line.strip_prefix("-") is Some(rem) {
        removed.push(rem.to_owned())
      } else if line.strip_prefix("+") is Some(add_l) {
        added.push(add_l.to_owned())
      }
    }
  }
  if current_path is Some(_) {
    flush_file()
  }
  patches
}

///|
/// Parse text output of `moon ide outline <file_or_dir>`.
pub fn parse_outline_text(
  output : String,
  default_file~ : String = "",
) -> Array[OutlineItem] {
  let items : Array[OutlineItem] = []
  let normalized = canonicalize_text_lf(output)
  let mut current_file = default_file
  for line_v in normalized.split("\n") {
    let line = line_v.to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    if !line.contains("|") && trimmed.has_suffix(":") {
      guard trimmed.strip_suffix(":") is Some(fname) else { continue }
      current_file = fname.to_owned()
      continue
    }
    guard line.split_once("|") is Some((lhs_v, rhs_v)) else { continue }
    let lhs = lhs_v.trim().to_owned()
    if lhs.is_empty() {
      continue
    }
    let line_digits = match lhs.strip_prefix("L") {
      Some(rest) => rest.to_owned()
      None => lhs
    }
    match parse_nonneg_int(line_digits) {
      Some(line_no) =>
        items.push({
          file: current_file,
          line: line_no,
          signature: rhs_v.trim().to_owned(),
        })
      None => ()
    }
  }
  items
}

///|
fn parse_usage_comment(comment : String) -> (Int32?, Int32?, String?) {
  let c = comment.trim().to_owned()
  if c.strip_prefix("usage:") is Some(rest_v) {
    let rest = rest_v.trim().to_owned()
    let total = extract_labeled_int("usage:" + rest, "usage:")
    let test_usages = if rest.contains("in test") {
      match rest.find("(") {
        Some(idx) => {
          let sub = rest[idx + 1:].to_owned()
          extract_labeled_int("n:" + sub, "n:")
        }
        None => None
      }
    } else {
      None
    }
    (total, test_usages, None)
  } else {
    (None, None, Some(c))
  }
}

///|
/// Parse text output of `moon ide analyze`.
pub fn parse_analyze_text(output : String) -> Array[AnalyzeItem] {
  let items : Array[AnalyzeItem] = []
  let normalized = canonicalize_text_lf(output)
  let mut current_pkg = ""
  for line_v in normalized.split("\n") {
    let line = line_v.to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() || trimmed.has_prefix("//") {
      continue
    }
    if trimmed.strip_prefix("package \"") is Some(rest_v) &&
      rest_v.strip_suffix("\"") is Some(pkg_v) {
      current_pkg = pkg_v.to_owned()
      continue
    }
    if trimmed.find("//") is Some(idx) {
      let sig = trimmed[:idx].trim().to_owned()
      let comment = trimmed[idx + 2:].trim().to_owned()
      let (total_usages, test_usages, note) = parse_usage_comment(comment)
      items.push({
        pkg: current_pkg,
        signature: sig,
        total_usages,
        test_usages,
        note,
      })
    }
  }
  items
}

///|
/// Parse text output of `moon ide doc <query>`.
pub fn parse_doc_text(output : String) -> DocSummary {
  let normalized = canonicalize_text_lf(output)
  let mut pkg = ""
  let mut module_version : String? = None
  let signatures : Array[String] = []
  for line_v in normalized.split("\n") {
    let trimmed = line_v.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    if trimmed.has_prefix("package \"") {
      let without_prefix = trimmed[9:].to_owned()
      match without_prefix.split_once("\"") {
        Some((p_v, rest_v)) => {
          pkg = p_v.to_owned()
          let rest = rest_v.trim().to_owned()
          if rest.strip_prefix("//") is Some(ver_v) {
            let v = ver_v.trim().to_owned()
            if !v.is_empty() {
              module_version = Some(v)
            }
          }
        }
        None => ()
      }
      continue
    }
    if trimmed == "workspace" {
      break
    }
    if trimmed.has_prefix("pub ") ||
      trimmed.has_prefix("fn ") ||
      trimmed.has_prefix("struct ") ||
      trimmed.has_prefix("enum ") ||
      trimmed.has_prefix("trait ") ||
      trimmed.has_prefix("type ") {
      signatures.push(trimmed)
    }
  }
  { pkg, module_version, signatures, }
}
