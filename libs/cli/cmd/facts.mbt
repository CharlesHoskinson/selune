///|
/// Revision-bound fact extractor, multi-module monorepo discovery (Dogfood Upgrade #1),
/// Draft 2020-12 `moonbit-source-facts/1` & `moonbit-graph-manifest/1` store,
/// and semantic graph queries (`find`, `deps`, `dependents`, `impact`).

///|
pub fn is_held_out_path(path : String) -> Bool {
  if path.is_empty() {
    return false
  }
  let norm = str_replace_all(path, "\\", "/")
  for seg in split_char(norm, '/') {
    let lo = ascii_lower(seg)
    if lo == "held_out_tests" || lo == "held-out-tests" || lo == ".held_out" {
      return true
    }
  }
  false
}

///|
pub fn normalize_visibility(vis : String) -> String {
  let v = vis.trim().to_owned()
  if v == "pub" {
    "pub"
  } else if v == "pub(all)" {
    "pub_all"
  } else if v == "pub(open)" {
    "pub_open"
  } else if v == "pub(readonly)" {
    "pub_readonly"
  } else if v == "priv" {
    "priv"
  } else if v.has_prefix("pub") {
    "pub"
  } else {
    "priv"
  }
}

///|
pub fn normalize_kind(kind : String, name : String) -> String {
  if kind == "fn" && name.contains("::") {
    return "method"
  }
  if kind == "fn" ||
    kind == "method" ||
    kind == "struct" ||
    kind == "enum" ||
    kind == "type" ||
    kind == "trait" ||
    kind == "trait_impl" ||
    kind == "const" ||
    kind == "let" ||
    kind == "error" ||
    kind == "typealias" ||
    kind == "test" ||
    kind == "package" {
    kind
  } else {
    "fn"
  }
}

///|
/// Extract `{ ... }` balanced brace block starting at `open_brace_idx`, ignoring string literals.
pub fn extract_brace_block(src : String, open_brace_idx : Int) -> (Int, String) {
  let mut depth = 0
  let mut i = open_brace_idx
  let mut in_str = false
  let mut esc = false
  let n = src.length()
  while i < n {
    let ch = src[i]
    if in_str {
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '"' {
        in_str = false
      }
    } else if ch == '"' {
      in_str = true
    } else if ch == '{' {
      depth = depth + 1
    } else if ch == '}' {
      depth = depth - 1
      if depth == 0 {
        return (i, substr(src, open_brace_idx, i + 1))
      }
    }
    i = i + 1
  }
  (if n > 0 { n - 1 } else { 0 }, substr(src, open_brace_idx, n))
}

///|
/// Find the opening `{` of a declaration body starting at `start`, skipping string/char literals,
/// comments, and nested `(...)` / `[...]` delimiters (so default args like `"{}"` never misfire).
/// Stops and returns `-1` if a new top-level block separator `///|` or declaration starts first.
pub fn find_decl_open_brace(src : String, start : Int) -> Int {
  let n = src.length()
  let mut i = start
  let mut paren_depth = 0
  let mut bracket_depth = 0
  let mut in_str = false
  let mut esc = false
  while i < n {
    let ch = src[i]
    if in_str {
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '"' {
        in_str = false
      }
      i = i + 1
      continue
    }
    if ch == '/' && i + 1 < n && src[i + 1] == '/' {
      let nl = str_find(src, "\n", start=i)
      let line_txt = if nl < 0 {
        substr(src, i, n)
      } else {
        substr(src, i, nl)
      }
      if paren_depth == 0 && bracket_depth == 0 && i > start && line_txt.has_prefix("///|") {
        return -1
      }
      i = if nl < 0 { n } else { nl + 1 }
      continue
    }
    if ch == '/' && i + 1 < n && src[i + 1] == '*' {
      let close = str_find(src, "*/", start=i + 2)
      i = if close < 0 { n } else { close + 2 }
      continue
    }
    if ch == '"' {
      in_str = true
      i = i + 1
      continue
    }
    if ch == '\'' {
      i = i + 1
      while i < n {
        if src[i] == '\\' && i + 1 < n {
          i = i + 2
          continue
        }
        if src[i] == '\'' {
          i = i + 1
          break
        }
        i = i + 1
      }
      continue
    }
    if ch == '(' {
      paren_depth = paren_depth + 1
    } else if ch == ')' && paren_depth > 0 {
      paren_depth = paren_depth - 1
    } else if ch == '[' {
      bracket_depth = bracket_depth + 1
    } else if ch == ']' && bracket_depth > 0 {
      bracket_depth = bracket_depth - 1
    } else if ch == '{' && paren_depth == 0 && bracket_depth == 0 {
      return i
    } else if ch == '\n' && paren_depth == 0 && bracket_depth == 0 && i + 1 < n {
      let next_nl = str_find(src, "\n", start=i + 1)
      let next_line = if next_nl < 0 {
        substr(src, i + 1, n)
      } else {
        substr(src, i + 1, next_nl)
      }
      if parse_decl_line(next_line) is Some(_) ||
        parse_test_block_line(next_line) is Some(_) {
        return -1
      }
    }
    i = i + 1
  }
  -1
}

///|
/// Alpha-normalize a MoonBit function or body source string via `hoskinson/agentic_identity`.
/// Ignores whitespace, comments, parameter names, and local variable names across scopes.
pub fn canonicalize_body_text(body : String) -> String {
  @id.canonicalize_body(body)
}

///|
pub fn parse_moon_mod_name(root : String) -> String {
  let mm = path_join(root, "moon.mod")
  match read_file_str(mm) {
    Ok(text) => {
      for ln in split_lines(text) {
        let s = ln.trim().to_owned()
        if s.has_prefix("name") {
          let eq = str_find(s, "=")
          if eq > 0 {
            let lhs = substr(s, 0, eq).trim().to_owned()
            if lhs == "name" {
              let rhs = substr(s, eq + 1, s.length()).trim().to_owned()
              let q1 = str_find(rhs, "\"")
              if q1 >= 0 {
                let q2 = str_find(rhs, "\"", start=q1 + 1)
                if q2 > q1 {
                  return substr(rhs, q1 + 1, q2)
                }
              }
            }
          }
        }
      }
      path_basename(root)
    }
    Err(_) => path_basename(root)
  }
}

///|
/// Package entry discovered under a module or monorepo root.
pub struct DiscoveredPkg {
  pkg_key : String
  pkg_leaf : String
  pkg_dir : String
  mod_name : String
}

///|
/// Discover MoonBit module roots inside `root` (Live Dogfood Upgrade #1).
/// Returns `(is_monorepo_auto, Array[(mod_rel, mod_abs)])`.
pub fn discover_module_roots(
  root : String,
  module_filter? : String? = None,
) -> Result[(Bool, Array[(String, String)]), String] {
  match module_filter {
    Some(mf) => {
      let clean = strip_trailing_slashes(mf)
      let abs_m = path_join(root, clean)
      if !is_dir_follow(abs_m) {
        return Err("Requested --module path not found: \{mf}")
      }
      if !is_file_follow(path_join(abs_m, "moon.mod")) &&
        !is_file_follow(path_join(abs_m, "moon.work")) {
        return Err("Requested --module has no moon.mod or moon.work: \{mf}")
      }
      return Ok((false, [(clean, abs_m)]))
    }
    None => ()
  }
  if is_file_follow(path_join(root, "moon.mod")) ||
    is_file_follow(path_join(root, "moon.work")) {
    return Ok((false, [(".", root)]))
  }
  // Multi-module monorepo auto-discovery!
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(
    root,
    [
      ".git",
      ".agentic",
      "_build",
      ".mooncakes",
      "held_out_tests",
      "held-out-tests",
      "node_modules",
      "target",
    ],
    entries,
  )
  let mods : Array[(String, String)] = []
  for item in entries {
    let (abs_p, rel, kind) = item
    if kind == 1 && path_basename(rel) == "moon.mod" && !is_held_out_path(rel) {
      let mod_rel = path_parent(rel)
      let mod_abs = path_parent(abs_p)
      mods.push((mod_rel, mod_abs))
    }
  }
  if mods.is_empty() {
    return Err("No moon.mod or moon.work found in \{root}")
  }
  Ok((true, mods))
}

///|
/// Discover packages (`moon.pkg`) inside a single module root `mod_root`.
pub fn discover_packages_in_module(
  repo_root : String,
  mod_root : String,
  mod_rel : String,
) -> Array[DiscoveredPkg] {
  let mod_name = parse_moon_mod_name(mod_root)
  let mod_parts = split_char(mod_name, '/')
  let mod_leaf = if mod_parts.is_empty() {
    mod_name
  } else {
    mod_parts[mod_parts.length() - 1]
  }
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(
    mod_root,
    [".git", ".agentic", "_build", ".mooncakes", "held_out_tests", "node_modules"],
    entries,
  )
  let pkgs : Array[DiscoveredPkg] = []
  for item in entries {
    let (abs_p, rel, kind) = item
    if kind != 1 || path_basename(rel) != "moon.pkg" {
      continue
    }
    let pkg_dir = path_parent(abs_p)
    // Skip moon.pkg belonging to a nested sub-module (another moon.mod between mod_root and pkg_dir)
    if pkg_dir != mod_root {
      let mut nested_mod = false
      let mut cur = pkg_dir
      while cur != mod_root && cur != path_parent(cur) {
        if is_file_follow(path_join(cur, "moon.mod")) {
          nested_mod = true
          break
        }
        cur = path_parent(cur)
      }
      if nested_mod {
        continue
      }
    }
    let rel_in_mod = match path_relative_to(pkg_dir, mod_root) {
      Some(r) => r
      None => "."
    }
    let (pkg_key, pkg_leaf) = if mod_rel == "." {
      let k = if rel_in_mod == "." { mod_leaf } else { rel_in_mod }
      let l = if rel_in_mod == "." { mod_leaf } else { path_basename(pkg_dir) }
      (k, l)
    } else {
      let k = if rel_in_mod == "." {
        mod_rel
      } else {
        mod_rel + "/" + rel_in_mod
      }
      let l = if rel_in_mod == "." { mod_leaf } else { path_basename(pkg_dir) }
      (k, l)
    }
    let _ = repo_root
    pkgs.push({ pkg_key, pkg_leaf, pkg_dir, mod_name })
  }
  pkgs
}

///|
/// Convenience single-root package discovery (used in worktree rename/propose/closure).
pub fn discover_packages(root : String) -> Array[DiscoveredPkg] {
  match discover_module_roots(root) {
    Ok((_, mods)) => {
      let all : Array[DiscoveredPkg] = []
      for m in mods {
        for p in discover_packages_in_module(root, m.1, m.0) {
          all.push(p)
        }
      }
      all
    }
    Err(_) => []
  }
}

///|
fn parse_pkg_imports_filtered(
  pkg_dir : String,
  mod_name : String,
  mod_rel : String,
  test_only : Bool,
) -> Array[(String, String)] {
  let pkg_file = path_join(pkg_dir, "moon.pkg")
  let text = match read_file_str(pkg_file) {
    Ok(s) => s
    Err(_) => return []
  }
  let out : Array[(String, String)] = []
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let idx = str_find(text, "import", start=pos)
    if idx < 0 {
      break
    }
    // Verify word boundary before "import"
    let ok_before = idx == 0 || !is_ident_char(text[idx - 1].to_int())
    let mut p = idx + 6
    while p < n && is_ws(text[p].to_int()) {
      p = p + 1
    }
    if ok_before && p < n && text[p] == '{' {
      let (end_b, block) = extract_brace_block(text, p)
      let after = substr(text, end_b + 1, end_b + 25).trim().to_owned()
      let is_test_block = after.has_prefix("for \"test\"") ||
        after.has_prefix("for \"wbtest\"")
      if (test_only && is_test_block) || (!test_only && !is_test_block) {
        for ln in split_lines(block) {
          let q1 = str_find(ln, "\"")
          if q1 < 0 {
            continue
          }
          let q2 = str_find(ln, "\"", start=q1 + 1)
          if q2 <= q1 {
            continue
          }
          let imp_path = substr(ln, q1 + 1, q2)
          let rest = substr(ln, q2 + 1, ln.length())
          let at_idx = str_find(rest, "@")
          let alias_name = if at_idx >= 0 {
            let mut e = at_idx + 1
            while e < rest.length() && is_ident_char(rest[e].to_int()) {
              e = e + 1
            }
            substr(rest, at_idx + 1, e)
          } else {
            let segs = split_char(imp_path, '/')
            segs[segs.length() - 1]
          }
          let prefix = mod_name + "/"
          if imp_path.has_prefix(prefix) {
            let sub_rel = substr(imp_path, prefix.length(), imp_path.length())
            let target_key = if mod_rel == "." {
              sub_rel
            } else {
              mod_rel + "/" + sub_rel
            }
            out.push((target_key, alias_name))
          } else if imp_path == mod_name {
            let mod_segs = split_char(mod_name, '/')
            let target_key = if mod_rel == "." {
              mod_segs[mod_segs.length() - 1]
            } else {
              mod_rel
            }
            out.push((target_key, alias_name))
          }
        }
      }
      pos = end_b + 1
    } else {
      pos = idx + 6
    }
  }
  out
}

///|
/// Parse non-test `import { "mod/pkg" @alias, ... }` entries from `moon.pkg`.
pub fn parse_pkg_imports(
  pkg_dir : String,
  mod_name : String,
  mod_rel? : String = ".",
) -> Array[(String, String)] {
  parse_pkg_imports_filtered(pkg_dir, mod_name, mod_rel, false)
}

///|
/// Parse test-only `import { "mod/pkg" @alias, ... } for "test" / "wbtest"` entries from `moon.pkg`.
fn parse_pkg_test_imports(
  pkg_dir : String,
  mod_name : String,
  mod_rel? : String = ".",
) -> Array[(String, String)] {
  parse_pkg_imports_filtered(pkg_dir, mod_name, mod_rel, true)
}

///|
/// Parse external (non-module-local) `import { "ext/pkg" @alias, ... }` entries from `moon.pkg`
/// into `Map[alias_name, full_import_path]` for deterministic fallback closure triples.
pub fn parse_external_pkg_imports(
  pkg_dir : String,
  mod_name : String,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let pkg_file = path_join(pkg_dir, "moon.pkg")
  let text = match read_file_str(pkg_file) {
    Ok(s) => s
    Err(_) => return out
  }
  let prefix = mod_name + "/"
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let idx = str_find(text, "import", start=pos)
    if idx < 0 {
      break
    }
    let ok_before = idx == 0 || !is_ident_char(text[idx - 1].to_int())
    let mut p = idx + 6
    while p < n && is_ws(text[p].to_int()) {
      p = p + 1
    }
    if ok_before && p < n && text[p] == '{' {
      let (end_b, block) = extract_brace_block(text, p)
      let after = substr(text, end_b + 1, end_b + 25).trim().to_owned()
      if !after.has_prefix("for \"test\"") && !after.has_prefix("for \"wbtest\"") {
        for ln in split_lines(block) {
          let q1 = str_find(ln, "\"")
          if q1 < 0 {
            continue
          }
          let q2 = str_find(ln, "\"", start=q1 + 1)
          if q2 <= q1 {
            continue
          }
          let imp_path = substr(ln, q1 + 1, q2)
          if imp_path.has_prefix(prefix) || imp_path == mod_name {
            continue
          }
          let rest = substr(ln, q2 + 1, ln.length())
          let at_idx = str_find(rest, "@")
          let alias_name = if at_idx >= 0 {
            let mut e = at_idx + 1
            while e < rest.length() && is_ident_char(rest[e].to_int()) {
              e = e + 1
            }
            substr(rest, at_idx + 1, e)
          } else {
            let segs = split_char(imp_path, '/')
            segs[segs.length() - 1]
          }
          if !alias_name.is_empty() {
            out[alias_name] = imp_path
          }
        }
      }
      pos = end_b + 1
    } else {
      pos = idx + 6
    }
  }
  out
}

///|
/// Parse declaration header at start of a line:
/// `[pub[(...)]] [async] (fn|struct|enum|trait|type|typealias|const|let)[<typeparams>] <name>`
/// Returns `Some((raw_vis, raw_kind, name, name_col_offset))`.
pub fn parse_decl_line(line : String) -> (String, String, String, Int)? {
  let n = line.length()
  let mut i = 0
  let mut raw_vis = "priv"
  if line.has_prefix("pub") {
    let mut j = 3
    if j < n && line[j] == '(' {
      while j < n && line[j] != ')' {
        j = j + 1
      }
      if j < n {
        j = j + 1
      }
    }
    if j < n && is_ws(line[j].to_int()) {
      raw_vis = substr(line, 0, j)
      i = j
      while i < n && is_ws(line[i].to_int()) {
        i = i + 1
      }
    }
  }
  // Optional `async `
  if substr(line, i, i + 6) == "async " {
    i = i + 6
    while i < n && is_ws(line[i].to_int()) {
      i = i + 1
    }
  }
  // Keyword
  let k_start = i
  while i < n && is_ident_char(line[i].to_int()) {
    i = i + 1
  }
  let kw = substr(line, k_start, i)
  if kw != "fn" &&
    kw != "struct" &&
    kw != "enum" &&
    kw != "trait" &&
    kw != "type" &&
    kw != "typealias" &&
    kw != "const" &&
    kw != "let" {
    return None
  }
  // Optional generic parameters `[...]`
  if i < n && line[i] == '[' {
    let mut depth = 0
    while i < n {
      if line[i] == '[' {
        depth = depth + 1
      } else if line[i] == ']' {
        depth = depth - 1
        if depth == 0 {
          i = i + 1
          break
        }
      }
      i = i + 1
    }
  }
  if i >= n || !is_ws(line[i].to_int()) {
    return None
  }
  while i < n && is_ws(line[i].to_int()) {
    i = i + 1
  }
  if i >= n || !is_ident_start(line[i].to_int()) {
    return None
  }
  let name_start = i
  while i < n {
    let c = line[i].to_int()
    if is_ident_char(c) || c == 58 { // ':' for Type::method
      i = i + 1
    } else {
      break
    }
  }
  let mut name = substr(line, name_start, i)
  while name.has_suffix(":") {
    name = substr(name, 0, name.length() - 1)
  }
  if name.is_empty() {
    return None
  }
  Some((raw_vis, kw, name, name_start))
}

///|
/// Parse `pkg.generated.mbti` into:
/// - `Map[name, (kind, visibility, signature_line, full_interface_entry)]` (preserving attributes and
///   struct/enum/trait member blocks for `InterfaceDigest`)
/// - `Array[String]` of package `impl` trait coherence declarations.
pub fn parse_mbti_entries(
  mbti_path : String,
) -> (Map[String, (String, String, String, String)], Array[String]) {
  let sigs : Map[String, (String, String, String, String)] = Map([])
  let impls : Array[String] = []
  let text = match read_file_str(mbti_path) {
    Ok(s) => s
    Err(_) => return (sigs, impls)
  }
  let lines = split_lines(text)
  let pending_attrs : Array[String] = []
  let mut li = 0
  while li < lines.length() {
    let s = lines[li].trim().to_owned()
    if s.is_empty() || s.has_prefix("//") {
      if s.is_empty() {
        pending_attrs.clear()
      }
      li = li + 1
      continue
    }
    if s.has_prefix("package ") || s.has_prefix("import ") {
      pending_attrs.clear()
      // Skip multi-line `import { ... }` blocks
      if s.contains("{") && !s.contains("}") {
        let mut depth = 0
        while li < lines.length() {
          for t in @id.lex_moonbit(lines[li]) {
            if t.text == "{" {
              depth = depth + 1
            } else if t.text == "}" {
              depth = depth - 1
            }
          }
          li = li + 1
          if depth <= 0 {
            break
          }
        }
        continue
      }
      li = li + 1
      continue
    }
    if s.has_prefix("#") {
      pending_attrs.push(s)
      li = li + 1
      continue
    }
    if s.has_prefix("pub impl ") || s.has_prefix("impl ") {
      let buf = StringBuilder()
      for a in pending_attrs {
        buf.write_string(a)
        buf.write_string("\n")
      }
      pending_attrs.clear()
      buf.write_string(s)
      impls.push(buf.to_string())
      li = li + 1
      continue
    }
    match parse_decl_line(s) {
      Some((raw_vis, raw_kind, name, _col)) => {
        let vis = normalize_visibility(raw_vis)
        let kind = normalize_kind(raw_kind, name)
        let entry_buf = StringBuilder()
        for a in pending_attrs {
          entry_buf.write_string(a)
          entry_buf.write_string("\n")
        }
        pending_attrs.clear()
        entry_buf.write_string(s)
        // Collect multi-line `{ ... }` body in `.mbti` (e.g., struct fields, enum variants, trait methods)
        let mut depth = 0
        for t in @id.lex_moonbit(s) {
          if t.text == "{" {
            depth = depth + 1
          } else if t.text == "}" {
            depth = depth - 1
          }
        }
        while depth > 0 && li + 1 < lines.length() {
          li = li + 1
          let bl = lines[li].trim().to_owned()
          entry_buf.write_string("\n")
          entry_buf.write_string(bl)
          for t in @id.lex_moonbit(bl) {
            if t.text == "{" {
              depth = depth + 1
            } else if t.text == "}" {
              depth = depth - 1
            }
          }
        }
        sigs[name] = (kind, vis, s, entry_buf.to_string())
      }
      None => pending_attrs.clear()
    }
    li = li + 1
  }
  (sigs, impls)
}

///|
/// Parse `pkg.generated.mbti` signatures -> Map[name, (kind, visibility, signature_line)].
pub fn parse_mbti_signatures(
  mbti_path : String,
) -> Map[String, (String, String, String)] {
  let (entries, _impls) = parse_mbti_entries(mbti_path)
  let sigs : Map[String, (String, String, String)] = Map([])
  entries.each((name, tuple) => sigs[name] = (tuple.0, tuple.1, tuple.2))
  sigs
}

///|
/// Persisted record of a single landed `Rename` operation in `.agentic/logical_ids.json`.
pub struct PersistedRename {
  landing_id : String
  revision : String
  pkg : String
  kind : String
  old_name : String
  new_name : String
  logical_id : String
}

///|
/// Persisted `LogicalIdRegistry` state loaded from / saved to `.agentic/logical_ids.json`.
pub struct PersistedLogicalRegistry {
  registry : @id.LogicalIdRegistry
  renames : Array[PersistedRename]
  applied_landings : Array[String]
}

///|
/// Load persisted logical ID registry from SQLite (`.agentic/fact_store/index.sqlite`, D2).
/// Returns an empty fresh registry if no entries exist yet.
pub fn load_logical_id_registry(repo : String) -> PersistedLogicalRegistry {
  sqlite_load_logical_id_registry(repo)
}

///|
/// Atomically persist logical ID registry into SQLite (`.agentic/fact_store/index.sqlite`, D2).
pub fn save_logical_id_registry(
  repo : String,
  state : PersistedLogicalRegistry,
) -> Result[Unit, String] {
  sqlite_save_logical_id_registry(repo, state)
}

///|
/// Resolve a raw symbol reference (`def:<pkg>/<kind>/<name>[#<seq>]`, `<pkg>.<name>`, or `<name>`)
/// to `(resolved_pkg, resolved_kind, current_old_name)` against an existing `LogicalIdRegistry`
/// and discovered packages in `repo` / `wt`.
fn resolve_registry_rename_target(
  repo : String,
  reg : @id.LogicalIdRegistry,
  raw_sym : String,
  wt : String?,
) -> (String, String, String) {
  // 1. Exact LogicalDefId already registered (handles chained renames by stable LogicalDefId!)
  match @id.LogicalDefId::parse(raw_sym) {
    Some(lid) =>
      match reg.find_by_logical_id(lid) {
        Some(triple) => return triple
        None => ()
      }
    None => ()
  }
  let (full_pkg_opt, leaf_opt, kind_opt, bare_name) = parse_symbol_ref_with_kind(
    raw_sym,
  )
  let raw_kind = kind_opt.unwrap_or("fn")
  let norm_kind = normalize_kind(raw_kind, bare_name)

  // 2. Match against existing entries in `reg`
  let entries = reg.entries()
  // 2a. Exact `(pkg, kind, name)` match
  match full_pkg_opt {
    Some(fp) => {
      match reg.lookup(fp, norm_kind, bare_name) {
        Some(_) => return (fp, norm_kind, bare_name)
        None => ()
      }
      if raw_kind != norm_kind {
        match reg.lookup(fp, raw_kind, bare_name) {
          Some(_) => return (fp, raw_kind, bare_name)
          None => ()
        }
      }
    }
    None => ()
  }
  // 2b. Match by `(pkg == fp || leaf == pl)` and `name == bare_name`
  let pkg_matches : Array[(String, String, String)] = []
  for pair in entries {
    match @id.parse_registry_key(pair.0) {
      Some((epkg, ekind, ename)) =>
        if ename == bare_name {
          let pkg_ok = match (full_pkg_opt, leaf_opt) {
            (Some("root"), _) => true
            (Some(fp), Some(pl)) =>
              epkg == fp || epkg == pl || path_basename(epkg) == pl
            (Some(fp), None) =>
              epkg == fp || path_basename(epkg) == path_basename(fp)
            (None, Some(pl)) => epkg == pl || path_basename(epkg) == pl
            (None, None) => true
          }
          if pkg_ok {
            pkg_matches.push((epkg, ekind, ename))
          }
        }
      None => ()
    }
  }
  if pkg_matches.length() == 1 {
    return pkg_matches[0]
  }
  for m in pkg_matches {
    if m.1 == norm_kind || m.1 == raw_kind {
      return m
    }
  }

  // 3. Not yet in registry (rename before first publish): resolve canonical package key from repo/wt
  let search_root = match wt {
    Some(w) => if is_dir_follow(w) { w } else { repo }
    None => repo
  }
  let pkgs = discover_packages(search_root)
  match full_pkg_opt {
    Some(fp) => {
      if fp == "root" {
        for p in pkgs {
          if realpath_or(p.pkg_dir) == realpath_or(search_root) {
            return (p.pkg_key, norm_kind, bare_name)
          }
        }
      }
      for p in pkgs {
        if p.pkg_key == fp {
          return (p.pkg_key, norm_kind, bare_name)
        }
      }
    }
    None => ()
  }
  match leaf_opt {
    Some(pl) => {
      let leaf_hits : Array[String] = []
      for p in pkgs {
        if p.pkg_leaf == pl {
          leaf_hits.push(p.pkg_key)
        }
      }
      if leaf_hits.length() == 1 {
        return (leaf_hits[0], norm_kind, bare_name)
      }
    }
    None => ()
  }
  let fallback_pkg = match full_pkg_opt {
    Some(fp) => fp
    None => leaf_opt.unwrap_or("root")
  }
  (fallback_pkg, norm_kind, bare_name)
}

///|
/// Explicitly record a `Rename` `(pkg, kind, old_name -> new_name)` into the persisted
/// `.agentic/logical_ids.json` registry and save atomically.
pub fn record_rename_in_registry(
  repo : String,
  pkg : String,
  kind : String,
  old_name : String,
  new_name : String,
  landing_id? : String = "",
  revision? : String = "",
) -> Result[@id.LogicalDefId, String] {
  let state = load_logical_id_registry(repo)
  if !landing_id.is_empty() && array_contains_str(state.applied_landings, landing_id) {
    match state.registry.lookup(pkg, kind, new_name) {
      Some(existing) => return Ok(existing)
      None => ()
    }
  }
  let preserved_id = state.registry.record_rename_or_assign(
    pkg,
    kind,
    old_name,
    new_name,
  )
  state.renames.push({
    landing_id,
    revision,
    pkg,
    kind,
    old_name,
    new_name,
    logical_id: preserved_id.to_string(),
  })
  if !landing_id.is_empty() && !array_contains_str(state.applied_landings, landing_id) {
    state.applied_landings.push(landing_id)
  }
  match save_logical_id_registry(repo, state) {
    Ok(_) => Ok(preserved_id)
    Err(e) => Err(e)
  }
}

///|
/// Idempotently record all landed `Rename` EditOps from a commit landing into `.agentic/logical_ids.json`.
pub fn apply_landed_renames_to_registry(
  repo : String,
  landing_id : String,
  revision : String,
  operations : Array[Json],
  wt? : String? = None,
) -> Result[Array[PersistedRename], String] {
  let state = load_logical_id_registry(repo)
  let marker = if !landing_id.is_empty() { landing_id } else { revision }
  if !marker.is_empty() && array_contains_str(state.applied_landings, marker) {
    return Ok([])
  }
  let applied : Array[PersistedRename] = []
  for op in operations {
    let k = {
      let k1 = jget_str_or(op, "op", "")
      if !k1.is_empty() {
        k1
      } else {
        let k2 = jget_str_or(op, "kind", "")
        if !k2.is_empty() { k2 } else { jget_str_or(op, "type", "") }
      }
    }
    if k != "Rename" {
      continue
    }
    let sym = {
      let s1 = jget_str_or(op, "symbol", "")
      if !s1.is_empty() {
        s1
      } else {
        let s2 = jget_str_or(op, "handle", "")
        if !s2.is_empty() { s2 } else { jget_str_or(op, "old_name", "") }
      }
    }
    let new_name = {
      let n1 = jget_str_or(op, "new_name", "")
      if !n1.is_empty() { n1 } else { jget_str_or(op, "to", "") }
    }
    if sym.is_empty() || new_name.is_empty() {
      continue
    }
    let (pkg, kind, old_name) = resolve_registry_rename_target(
      repo,
      state.registry,
      sym,
      wt,
    )
    if old_name == new_name {
      continue
    }
    let preserved_id = state.registry.record_rename_or_assign(
      pkg,
      kind,
      old_name,
      new_name,
    )
    let rec : PersistedRename = {
      landing_id,
      revision,
      pkg,
      kind,
      old_name,
      new_name,
      logical_id: preserved_id.to_string(),
    }
    state.renames.push(rec)
    applied.push(rec)
  }
  if !marker.is_empty() && !array_contains_str(state.applied_landings, marker) {
    state.applied_landings.push(marker)
  }
  if !applied.is_empty() || !marker.is_empty() {
    match save_logical_id_registry(repo, state) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(applied)
}

///|
/// Idempotently invert any persisted `Rename` entries belonging to `reverts_revision`
/// so reverting (or double-reverting) a `Rename` commit preserves the exact `LogicalDefId`.
pub fn apply_revert_renames_to_registry(
  repo : String,
  landing_id : String,
  revision : String,
  reverts_revision : String,
) -> Result[Array[PersistedRename], String] {
  let state = load_logical_id_registry(repo)
  let marker = if !landing_id.is_empty() { landing_id } else { revision }
  if !marker.is_empty() && array_contains_str(state.applied_landings, marker) {
    return Ok([])
  }
  let to_invert : Array[PersistedRename] = []
  for r in state.renames {
    if !reverts_revision.is_empty() && r.revision == reverts_revision {
      to_invert.push(r)
    }
  }
  let applied : Array[PersistedRename] = []
  let mut idx = to_invert.length() - 1
  while idx >= 0 {
    let r = to_invert[idx]
    let preserved_id = state.registry.record_rename_or_assign(
      r.pkg,
      r.kind,
      r.new_name,
      r.old_name,
    )
    let inv : PersistedRename = {
      landing_id,
      revision,
      pkg: r.pkg,
      kind: r.kind,
      old_name: r.new_name,
      new_name: r.old_name,
      logical_id: preserved_id.to_string(),
    }
    state.renames.push(inv)
    applied.push(inv)
    idx = idx - 1
  }
  if !marker.is_empty() && !array_contains_str(state.applied_landings, marker) {
    state.applied_landings.push(marker)
  }
  if !applied.is_empty() {
    match save_logical_id_registry(repo, state) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(applied)
}

///|
/// Check whether Git revision `cand_rev` is equal to or an ancestor of `target_rev`.
fn is_revision_at_or_before(
  repo : String,
  cand_rev : String,
  target_rev : String,
) -> Bool {
  if cand_rev.is_empty() || target_rev.is_empty() || cand_rev == target_rev {
    return true
  }
  if !has_git_repo(repo) {
    return true
  }
  let c_sha = if cand_rev.has_prefix("rev:") {
    substr(cand_rev, 4, cand_rev.length())
  } else {
    cand_rev
  }
  let t_sha = if target_rev.has_prefix("rev:") {
    substr(target_rev, 4, target_rev.length())
  } else {
    target_rev
  }
  if c_sha == t_sha {
    return true
  }
  match git_run(repo, ["merge-base", "--is-ancestor", c_sha, t_sha]) {
    Ok(r) => r.exit_code == 0
    Err(_) => false
  }
}

///|
/// Load logical ID registry from SQLite and sync any unapplied `Rename` operations
/// recorded in SQLite `op_log` (D1) up through `target_rev`.
pub fn sync_registry_from_op_log(
  repo : String,
  target_rev : String,
) -> PersistedLogicalRegistry {
  let state = load_logical_id_registry(repo)
  let log_entries = sqlite_list_op_log(repo)
  if log_entries.is_empty() {
    return state
  }
  let mut changed = false
  for e in log_entries {
    let lid = jget_str_or(e, "landing_id", "")
    let rev = jget_str_or(e, "revision", "")
    let marker = if !lid.is_empty() { lid } else { rev }
    if !marker.is_empty() && array_contains_str(state.applied_landings, marker) {
      continue
    }
    if !is_revision_at_or_before(repo, rev, target_rev) {
      continue
    }
    let ops = jget_arr(e, "operations")
    let mut saw_rename = false
    for op in ops {
      let k = {
        let k1 = jget_str_or(op, "op", "")
        if !k1.is_empty() { k1 } else { jget_str_or(op, "kind", "") }
      }
      if k == "Rename" {
        let sym = {
          let s1 = jget_str_or(op, "symbol", "")
          if !s1.is_empty() {
            s1
          } else {
            let s2 = jget_str_or(op, "handle", "")
            if !s2.is_empty() { s2 } else { jget_str_or(op, "old_name", "") }
          }
        }
        let new_name = {
          let n1 = jget_str_or(op, "new_name", "")
          if !n1.is_empty() { n1 } else { jget_str_or(op, "to", "") }
        }
        if !sym.is_empty() && !new_name.is_empty() {
          let (pkg, kind, old_name) = resolve_registry_rename_target(
            repo,
            state.registry,
            sym,
            None,
          )
          if old_name != new_name {
            let preserved_id = state.registry.record_rename_or_assign(
              pkg,
              kind,
              old_name,
              new_name,
            )
            state.renames.push({
              landing_id: lid,
              revision: rev,
              pkg,
              kind,
              old_name,
              new_name,
              logical_id: preserved_id.to_string(),
            })
            saw_rename = true
            changed = true
          }
        }
      }
    }
    if saw_rename && !marker.is_empty() && !array_contains_str(state.applied_landings, marker) {
      state.applied_landings.push(marker)
      changed = true
    }
  }
  if changed {
    ignore(save_logical_id_registry(repo, state))
  }
  state
}

///|
/// Return persisted `(pkg, old_name, new_name)` rename transforms recorded in `.agentic/logical_ids.json`.
/// If `since_rev` is non-empty, starts after the entry whose revision matches `since_rev` (or includes all
/// renames after `since_rev` using Git ancestry when available).
pub fn load_persisted_rename_transforms(
  repo : String,
  since_rev : String,
) -> Array[(String, String, String)] {
  let state = load_logical_id_registry(repo)
  let out : Array[(String, String, String)] = []
  let mut past_since = since_rev.is_empty()
  for r in state.renames {
    if !past_since {
      if r.revision == since_rev {
        past_since = true
        continue
      }
      if !r.revision.is_empty() && !is_revision_at_or_before(repo, r.revision, since_rev) {
        past_since = true
      } else {
        continue
      }
    }
    out.push((r.pkg, r.old_name, r.new_name))
  }
  out
}

///|
/// Look up the current `(pkg, kind, name)` bound to a persisted `LogicalDefId` string.
pub fn resolve_logical_id_current_name(
  repo : String,
  raw_sym : String,
) -> (String, String, String)? {
  match @id.LogicalDefId::parse(raw_sym) {
    Some(lid) => {
      let state = load_logical_id_registry(repo)
      state.registry.find_by_logical_id(lid)
    }
    None => None
  }
}

///|
/// Parse `[pub] [async] test ["name"] [(...)] {` at start of a line -> `Some(test_name_or_empty, brace_offset)`.
pub fn parse_test_block_line(line : String) -> (String, Int)? {
  let n = line.length()
  let mut i = 0
  while i < n && is_ws(line[i].to_int()) {
    i = i + 1
  }
  if i + 3 < n &&
    substr(line, i, i + 3) == "pub" &&
    is_ws(line[i + 3].to_int()) {
    i = i + 3
    while i < n && is_ws(line[i].to_int()) {
      i = i + 1
    }
  }
  if i + 5 < n &&
    substr(line, i, i + 5) == "async" &&
    is_ws(line[i + 5].to_int()) {
    i = i + 5
    while i < n && is_ws(line[i].to_int()) {
      i = i + 1
    }
  }
  if i + 4 > n || substr(line, i, i + 4) != "test" {
    return None
  }
  i = i + 4
  if i >= n || (!is_ws(line[i].to_int()) && line[i] != '{' && line[i] != '"' && line[i] != '(') {
    return None
  }
  while i < n && is_ws(line[i].to_int()) {
    i = i + 1
  }
  let mut tname = ""
  if i < n && line[i] == '"' {
    let q2 = str_find(line, "\"", start=i + 1)
    if q2 < 0 {
      return None
    }
    tname = substr(line, i + 1, q2)
    i = q2 + 1
    while i < n && is_ws(line[i].to_int()) {
      i = i + 1
    }
  }
  if i < n && line[i] == '(' {
    let rp = str_find(line, ")", start=i + 1)
    if rp < 0 {
      return None
    }
    i = rp + 1
    while i < n && is_ws(line[i].to_int()) {
      i = i + 1
    }
  }
  if i < n && line[i] == '{' {
    Some((tname, i))
  } else {
    None
  }
}

///|
pub struct ExtractedDef {
  logical_id : String
  package_key : String
  pkg_leaf : String
  kind : String
  name : String
  visibility : String
  signature : String
  doc_comment : String
  body : String
  interface_digest : String
  body_digest : String
  mut closure_digest : String
  mut version_id : String
  file : String
  start_line : Int
  end_line : Int
  body_start_line : Int
  body_start_col : Int
  provenance : String
  extractor : String
}

///|
pub struct ExtractedTestSpec {
  kind : String // "test" or "spec"
  name : String
  package_key : String
  pkg_leaf : String
  file : String
  line : Int
  body : String
}

///|
fn count_newlines_before(s : String, pos : Int) -> Int {
  let limit = if pos > s.length() { s.length() } else { pos }
  let mut cnt = 0
  for i = 0; i < limit; i = i + 1 {
    if s[i] == '\n' {
      cnt = cnt + 1
    }
  }
  cnt
}

///|
/// Compute a `BodyDigest` via `hoskinson/agentic_identity` without ever hashing the
/// definition name or package key into the body payload.
fn compute_def_body_digest(
  raw_kind : String,
  kind : String,
  header_slice : String,
  body_src : String,
  has_brace_body : Bool,
) -> String {
  let body_input = if has_brace_body {
    if raw_kind == "fn" {
      // Include `fn` header so `split_header_and_body` binds all parameters into AlphaEnv
      // and drops the function name, visibility, and signature before `{`.
      header_slice + body_src
    } else {
      // For `struct`/`enum`/`trait`, hash only the `{ ... }` body so renaming the type
      // does not alter `BodyDigest` unless fields/variants/types change.
      body_src
    }
  } else if raw_kind == "const" || raw_kind == "type" || raw_kind == "typealias" {
    let eq = str_find(body_src, "=")
    if eq >= 0 {
      substr(body_src, eq, body_src.length())
    } else {
      body_src
    }
  } else {
    // `let` bindings are alpha-normalized by `@id.canonicalize_body`; `extern` preserves foreign linkage.
    body_src
  }
  let ctx : @id.BodyContext = { ..@id.BodyContext::default(), kind, }
  @id.compute_body_digest(body_input, ctx~).to_string()
}

///|
pub fn extract_mbt_definitions(
  root : String,
  pkg_key : String,
  pkg_leaf : String,
  pkg_dir : String,
  mbti_sigs : Map[String, (String, String, String)],
  registry? : @id.LogicalIdRegistry? = None,
  trait_coherence_set? : Array[String] = [],
  mbti_if_entries? : Map[String, String] = Map([]),
) -> (Array[ExtractedDef], Array[ExtractedTestSpec]) {
  let defs : Array[ExtractedDef] = []
  let tspecs : Array[ExtractedTestSpec] = []
  let seen_names : Map[String, Bool] = Map([])
  let reg = match registry {
    Some(r) => r
    None => @id.LogicalIdRegistry::new()
  }
  let dir_names = list_dir_sorted(pkg_dir)

  for fname in dir_names {
    if !fname.has_suffix(".mbt") {
      continue
    }
    let full = path_join(pkg_dir, fname)
    if !is_reg_file_no_follow(full) {
      continue
    }
    let rel_path = match path_relative_to(full, root) {
      Some(r) => r
      None => fname
    }
    let src = match read_file_str(full) {
      Ok(s) => s
      Err(_) => continue
    }
    let lines = split_lines(src)
    // Precompute exact line start offsets handling \r\n cleanly
    let exact_offs : Array[Int] = [0]
    for i = 0; i < src.length(); i = i + 1 {
      if src[i] == '\n' {
        exact_offs.push(i + 1)
      }
    }

    if fname.has_suffix("_test.mbt") || fname.has_suffix("_wbtest.mbt") {
      for li = 0; li < lines.length(); li = li + 1 {
        match parse_test_block_line(lines[li]) {
          Some((raw_tname, brace_col)) => {
            let line_start = if li < exact_offs.length() {
              exact_offs[li]
            } else {
              0
            }
            let tname = if raw_tname.is_empty() {
              "anon_\{line_start}"
            } else {
              raw_tname
            }
            let (_end_idx, body) = extract_brace_block(
              src,
              line_start + brace_col,
            )
            tspecs.push({
              kind: "test",
              name: tname,
              package_key: pkg_key,
              pkg_leaf,
              file: rel_path,
              line: li + 1,
              body,
            })
          }
          None => ()
        }
      }
      continue
    }

    for li = 0; li < lines.length(); li = li + 1 {
      let ln = lines[li]
      match parse_decl_line(ln) {
        Some((raw_vis, raw_kind, name, _col)) => {
          let line_start = if li < exact_offs.length() {
            exact_offs[li]
          } else {
            0
          }
          let line_no = li + 1
          let doc_lines : Array[String] = []
          let attr_lines : Array[String] = []
          let mut idx = li - 1
          while idx >= 0 {
            let t = lines[idx].trim().to_owned()
            if t.has_prefix("///") || t.has_prefix("//") || t.has_prefix("#") {
              if t.has_prefix("//") {
                doc_lines.push(t)
              } else if t.has_prefix("#") {
                attr_lines.push(t)
              }
              idx = idx - 1
            } else {
              break
            }
          }
          let doc_rev : Array[String] = []
          for di = doc_lines.length() - 1; di >= 0; di = di - 1 {
            doc_rev.push(doc_lines[di])
          }
          let doc_comment = join_strings(doc_rev, "\n")
          let attr_rev : Array[String] = []
          for ai = attr_lines.length() - 1; ai >= 0; ai = ai - 1 {
            attr_rev.push(attr_lines[ai])
          }
          let attr_prefix = join_strings(attr_rev, "\n")

          let brace_idx = find_decl_open_brace(src, line_start)
          let next_nl = str_find(src, "\n", start=line_start)
          let header_slice = if brace_idx >= 0 {
            substr(src, line_start, brace_idx)
          } else if next_nl >= 0 {
            substr(src, line_start, next_nl)
          } else {
            substr(src, line_start, src.length())
          }
          let has_brace_body = brace_idx >= 0 && !header_slice.contains("\n///|")
          let (body_src, end_line, body_start_line, body_start_col, sig_fallback) = if has_brace_body {
            let (end_idx, b) = extract_brace_block(src, brace_idx)
            let el = count_newlines_before(src, end_idx) + 1
            let bsl = count_newlines_before(src, brace_idx) + 1
            let mut bsc = brace_idx
            let mut k = brace_idx - 1
            while k >= 0 {
              if src[k] == 10 {
                bsc = brace_idx - (k + 1)
                break
              }
              k = k - 1
            }
            (b, el, bsl, bsc, collapse_ws(header_slice))
          } else {
            let b = if next_nl >= 0 {
              substr(src, line_start, next_nl)
            } else {
              substr(src, line_start, src.length())
            }
            (b, line_no, line_no, 0, b.trim().to_owned())
          }

          let (kind, vis, sig_line, prov, extractor) = match mbti_sigs.get(name) {
            Some((mk, mv, ms)) =>
              (mk, mv, ms, "compiler_resolved", "moon_info_mbti")
            None =>
              (
                normalize_kind(raw_kind, name),
                normalize_visibility(raw_vis),
                sig_fallback,
                "parser_extracted",
                "regex_source_scanner",
              )
          }
          let if_entry = match mbti_if_entries.get(name) {
            Some(entry) => entry
            None => {
              let base_entry = if has_brace_body && raw_kind != "fn" {
                header_slice + body_src
              } else {
                sig_line
              }
              if attr_prefix.is_empty() {
                base_entry
              } else {
                attr_prefix + "\n" + base_entry
              }
            }
          }
          let if_digest = @id.compute_interface_digest(
            if_entry,
            trait_coherence_set~,
          ).to_string()
          let body_digest = compute_def_body_digest(
            raw_kind,
            kind,
            header_slice,
            body_src,
            has_brace_body,
          )
          let logical_id = reg.get_or_assign(pkg_key, kind, name).to_string()
          seen_names[name] = true
          defs.push({
            logical_id,
            package_key: pkg_key,
            pkg_leaf,
            kind,
            name,
            visibility: vis,
            signature: sig_line,
            doc_comment,
            body: body_src,
            interface_digest: if_digest,
            body_digest,
            closure_digest: "",
            version_id: "",
            file: rel_path,
            start_line: line_no,
            end_line,
            body_start_line,
            body_start_col,
            provenance: prov,
            extractor,
          })
        }
        None => ()
      }
    }
  }

  for fname in dir_names {
    if !fname.has_suffix(".mbtp") {
      continue
    }
    let full = path_join(pkg_dir, fname)
    if !is_reg_file_no_follow(full) {
      continue
    }
    let rel_path = match path_relative_to(full, root) {
      Some(r) => r
      None => fname
    }
    match read_file_str(full) {
      Ok(text) =>
        tspecs.push({
          kind: "spec",
          name: path_stem(fname),
          package_key: pkg_key,
          pkg_leaf,
          file: rel_path,
          line: 1,
          body: text,
        })
      Err(_) => ()
    }
  }

  // Add mbti-only symbols
  let mbti_names : Array[String] = []
  mbti_sigs.each((k, _v) => mbti_names.push(k))
  sort_strings_lex(mbti_names)
  let mbti_rel = match path_relative_to(path_join(pkg_dir, "pkg.generated.mbti"), root) {
    Some(r) => r
    None => "pkg.generated.mbti"
  }
  for name in mbti_names {
    if seen_names.get(name) is None {
      match mbti_sigs.get(name) {
        Some((kind, vis, sig_line)) => {
          let if_entry = mbti_if_entries.get(name).unwrap_or(sig_line)
          let if_digest = @id.compute_interface_digest(
            if_entry,
            trait_coherence_set~,
          ).to_string()
          let body_ctx : @id.BodyContext = { ..@id.BodyContext::default(), kind, }
          let body_digest = @id.compute_body_digest("mbti_only", ctx=body_ctx).to_string()
          let logical_id = reg.get_or_assign(pkg_key, kind, name).to_string()
          defs.push({
            logical_id,
            package_key: pkg_key,
            pkg_leaf,
            kind,
            name,
            visibility: vis,
            signature: sig_line,
            doc_comment: "",
            body: sig_line,
            interface_digest: if_digest,
            body_digest,
            closure_digest: "",
            version_id: "",
            file: mbti_rel,
            start_line: 1,
            end_line: 1,
            body_start_line: 1,
            body_start_col: 0,
            provenance: "compiler_resolved",
            extractor: "moon_info_mbti",
          })
        }
        None => ()
      }
    }
  }
  (defs, tspecs)
}

fn is_ident_code_unit(c : UInt16) -> Bool {
  (c >= 65 && c <= 90) ||
  (c >= 97 && c <= 122) ||
  (c >= 48 && c <= 57) ||
  c == 95
}

///|
fn matches_at_pos(src : String, pos : Int, needle : String) -> Bool {
  let nlen = needle.length()
  if pos < 0 || pos + nlen > src.length() {
    return false
  }
  for k in 0..<nlen {
    if src[pos + k] != needle[k] {
      return false
    }
  }
  true
}

///|
/// Gap M3: Locate the exact `(call_site_line, call_site_col)` of a qualified
/// (`@alias.callee`) or local (`callee(...)`) call target inside `body`,
/// skipping comments and string/char literals. The returned column points to
/// the exact start of `callee_name` so SCIP range `[line, col, col + len]`
/// spans the target identifier name accurately.
fn find_call_site_in_body(
  body : String,
  base_line : Int,
  base_col : Int,
  alias_opt : String?,
  callee_name : String,
) -> (Int, Int)? {
  if callee_name.is_empty() {
    return None
  }
  let n = body.length()
  let mut i = 0
  let mut line = base_line
  let mut col = base_col
  while i < n {
    let ch = body[i]
    // Skip `//` line comments
    if ch == 47 && i + 1 < n && body[i + 1] == 47 {
      while i < n && body[i] != 10 {
        i = i + 1
      }
      continue
    }
    // Skip `/* ... */` block comments
    if ch == 47 && i + 1 < n && body[i + 1] == 42 {
      i = i + 2
      col = col + 2
      while i + 1 < n && !(body[i] == 42 && body[i + 1] == 47) {
        if body[i] == 10 {
          line = line + 1
          col = 0
        } else {
          col = col + 1
        }
        i = i + 1
      }
      if i + 1 < n {
        i = i + 2
        col = col + 2
      }
      continue
    }
    // Skip double-quoted string literals
    if ch == 34 {
      i = i + 1
      col = col + 1
      while i < n {
        let sc = body[i]
        if sc == 92 && i + 1 < n {
          i = i + 2
          col = col + 2
          continue
        }
        if sc == 10 {
          line = line + 1
          col = 0
          i = i + 1
          continue
        }
        i = i + 1
        col = col + 1
        if sc == 34 {
          break
        }
      }
      continue
    }
    // Skip char literals
    if ch == 39 {
      i = i + 1
      col = col + 1
      while i < n {
        let sc = body[i]
        if sc == 92 && i + 1 < n {
          i = i + 2
          col = col + 2
          continue
        }
        i = i + 1
        col = col + 1
        if sc == 39 || sc == 10 {
          if sc == 10 {
            line = line + 1
            col = 0
          }
          break
        }
      }
      continue
    }
    match alias_opt {
      Some(al) => {
        let prefix = "@" + al + "."
        if ch == 64 && matches_at_pos(body, i, prefix) {
          let name_pos = i + prefix.length()
          let name_col = col + prefix.length()
          if matches_at_pos(body, name_pos, callee_name) {
            let after_pos = name_pos + callee_name.length()
            let boundary_ok = after_pos >= n ||
              !is_ident_code_unit(body[after_pos])
            if boundary_ok {
              return Some((line, name_col))
            }
          }
        }
      }
      None =>
        if matches_at_pos(body, i, callee_name) {
          let prev_ok = if i == 0 {
            true
          } else {
            let pc = body[i - 1]
            !is_ident_code_unit(pc) && pc != 46 && pc != 58
          }
          let after_pos = i + callee_name.length()
          let mut p = after_pos
          while p < n && (body[p] == 32 || body[p] == 9) {
            p = p + 1
          }
          if prev_ok && p < n && body[p] == 40 {
            return Some((line, col))
          }
        }
    }
    if ch == 10 {
      line = line + 1
      col = 0
    } else {
      col = col + 1
    }
    i = i + 1
  }
  None
}

///|
/// Extract `@alias.callee` (and `@alias.Type::method`) references using the `libs/identity`
/// MoonBit lexer so strings and comments never trigger false matches.
fn extract_qualified_calls(src : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let tokens = @id.lex_moonbit(src)
  let n = tokens.length()
  let mut i = 0
  while i < n {
    if tokens[i].kind == @id.TokenKind::PkgIdent &&
      i + 2 < n &&
      tokens[i + 1].text == "." &&
      (tokens[i + 2].kind == @id.TokenKind::LowerIdent ||
        tokens[i + 2].kind == @id.TokenKind::UpperIdent) {
      let raw_pkg = tokens[i].text
      let alias_name = if raw_pkg.has_prefix("@") {
        substr(raw_pkg, 1, raw_pkg.length())
      } else {
        raw_pkg
      }
      if i + 4 < n &&
        tokens[i + 3].text == "::" &&
        (tokens[i + 4].kind == @id.TokenKind::LowerIdent ||
          tokens[i + 4].kind == @id.TokenKind::UpperIdent) {
        out.push((alias_name, tokens[i + 2].text + "::" + tokens[i + 4].text))
        out.push((alias_name, tokens[i + 2].text))
        i = i + 5
        continue
      }
      out.push((alias_name, tokens[i + 2].text))
      i = i + 3
      continue
    }
    i = i + 1
  }
  out
}

///|
/// Extract direct local calls (`callee(...)` and `Type::method(...)`) using the `libs/identity`
/// MoonBit lexer (ignoring strings, comments, and member accesses after `.`).
fn extract_local_calls(src : String) -> Array[String] {
  let out : Array[String] = []
  let tokens = @id.lex_moonbit(src)
  let n = tokens.length()
  let mut i = 0
  while i < n {
    let prev_text = if i > 0 { tokens[i - 1].text } else { "" }
    if tokens[i].kind == @id.TokenKind::UpperIdent &&
      prev_text != "." &&
      prev_text != "::" &&
      i + 3 < n &&
      tokens[i + 1].text == "::" &&
      tokens[i + 2].kind == @id.TokenKind::LowerIdent &&
      tokens[i + 3].text == "(" {
      out.push(tokens[i].text + "::" + tokens[i + 2].text)
      i = i + 3
      continue
    }
    if tokens[i].kind == @id.TokenKind::LowerIdent &&
      prev_text != "." &&
      prev_text != "::" &&
      i + 1 < n &&
      tokens[i + 1].text == "(" {
      out.push(tokens[i].text)
    }
    i = i + 1
  }
  out
}

///|
/// Extract same-package symbol references (functions, methods, constants, and types) from
/// body + signature tokens for transitive `ClosureDigest` dependency collection.
fn extract_local_symbol_refs(src : String) -> Array[String] {
  let out : Array[String] = []
  let tokens = @id.lex_moonbit(src)
  let n = tokens.length()
  let mut i = 0
  while i < n {
    let prev_text = if i > 0 { tokens[i - 1].text } else { "" }
    let next_text = if i + 1 < n { tokens[i + 1].text } else { "" }
    if tokens[i].kind == @id.TokenKind::UpperIdent &&
      prev_text != "." &&
      prev_text != "::" {
      if i + 2 < n &&
        tokens[i + 1].text == "::" &&
        (tokens[i + 2].kind == @id.TokenKind::LowerIdent ||
          tokens[i + 2].kind == @id.TokenKind::UpperIdent) {
        out.push(tokens[i].text + "::" + tokens[i + 2].text)
      }
      out.push(tokens[i].text)
    } else if tokens[i].kind == @id.TokenKind::LowerIdent &&
      prev_text != "." &&
      prev_text != "::" &&
      next_text != ":" {
      out.push(tokens[i].text)
    }
    i = i + 1
  }
  out
}

///|
/// Extract dot-method call names (`expr.method(...)`) using the `libs/identity`
/// MoonBit lexer (ignoring strings and comments).
fn extract_dot_method_calls(src : String) -> Array[String] {
  let out : Array[String] = []
  let tokens = @id.lex_moonbit(src)
  let n = tokens.length()
  let mut i = 0
  while i + 2 < n {
    if tokens[i].text == "." &&
      tokens[i + 1].kind == @id.TokenKind::LowerIdent &&
      tokens[i + 2].text == "(" {
      out.push(tokens[i + 1].text)
      i = i + 3
      continue
    }
    i = i + 1
  }
  out
}

///|
/// Extract local helper `fn` bodies inside a `*_test.mbt` or `*_wbtest.mbt` file
/// so tests calling test-file helpers inherit the helpers' covered definitions.
fn extract_test_file_helpers(src : String) -> Map[String, String] {
  let helpers : Map[String, String] = Map([])
  let lines = split_lines(src)
  let exact_offs : Array[Int] = [0]
  for i = 0; i < src.length(); i = i + 1 {
    if src[i] == '\n' {
      exact_offs.push(i + 1)
    }
  }
  for li = 0; li < lines.length(); li = li + 1 {
    match parse_decl_line(lines[li]) {
      Some((_, raw_kind, name, _)) =>
        if raw_kind == "fn" {
          let line_start = if li < exact_offs.length() {
            exact_offs[li]
          } else {
            0
          }
          let brace_idx = find_decl_open_brace(src, line_start)
          if brace_idx >= 0 {
            let header_slice = substr(src, line_start, brace_idx)
            if !header_slice.contains("\n///|") {
              let (_end_idx, body) = extract_brace_block(src, brace_idx)
              helpers[name] = header_slice + " " + body
            }
          }
        }
      None => ()
    }
  }
  helpers
}

///|
/// Expand a test body with transitively called helper functions from the same test file.
fn expand_test_body_with_helpers(
  body : String,
  helpers : Map[String, String],
) -> String {
  if helpers.is_empty() {
    return body
  }
  let buf = StringBuilder()
  buf.write_string(body)
  let queue : Array[String] = extract_local_calls(body)
  let visited : Map[String, Bool] = Map([])
  let mut qi = 0
  while qi < queue.length() {
    let hname = queue[qi]
    qi = qi + 1
    if visited.get(hname) is Some(true) {
      continue
    }
    visited[hname] = true
    match helpers.get(hname) {
      Some(hbody) => {
        buf.write_char('\n')
        buf.write_string(hbody)
        for nested in extract_local_calls(hbody) {
          if visited.get(nested) is None {
            queue.push(nested)
          }
        }
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
/// Resolve covered logical definition IDs from a test body, package alias maps,
/// and all known definitions (`"{pkg}\u0000{name}" -> logical_id`).
fn compute_test_covers_from_maps(
  pkg_key : String,
  pkg_leaf : String,
  body : String,
  alias_to_pkg : Map[String, String],
  leaf_to_pkg_key : Map[String, String],
  def_lid_by_pkg_name : Map[String, String],
  pkg_method_lids : Map[String, Array[(String, String)]],
) -> Array[String] {
  let covers_map : Map[String, Bool] = Map([])
  let ref_types : Map[String, (String, String)] = Map([])

  fn record_type_ref(tp : String, raw_name : String) -> Unit {
    if raw_name.is_empty() {
      return
    }
    let c0 = raw_name[0].to_int()
    if c0 >= 65 && c0 <= 90 {
      let sep = str_find(raw_name, "::")
      let tname = if sep > 0 { substr(raw_name, 0, sep) } else { raw_name }
      ref_types["\{tp}\u0000\{tname}"] = (tp, tname)
    }
  }

  // 1. Qualified references `@alias.symbol` and `@alias.Type::method`
  for qcall in extract_qualified_calls(body) {
    let (alias_name, callee_name) = qcall
    let target_pkg = match alias_to_pkg.get(alias_name) {
      Some(tp) => tp
      None =>
        if alias_name == pkg_leaf {
          pkg_key
        } else {
          leaf_to_pkg_key.get(alias_name).unwrap_or(alias_name)
        }
    }
    record_type_ref(target_pkg, callee_name)
    match def_lid_by_pkg_name.get("\{target_pkg}\u0000\{callee_name}") {
      Some(lid) => covers_map[lid] = true
      None => ()
    }
  }

  // 2. Unqualified local calls (`foo(...)`, `Type::method(...)`) and symbol refs
  for callee_name in extract_local_calls(body) {
    record_type_ref(pkg_key, callee_name)
    match def_lid_by_pkg_name.get("\{pkg_key}\u0000\{callee_name}") {
      Some(lid) => covers_map[lid] = true
      None => ()
    }
  }
  for ref_name in extract_local_symbol_refs(body) {
    record_type_ref(pkg_key, ref_name)
    match def_lid_by_pkg_name.get("\{pkg_key}\u0000\{ref_name}") {
      Some(lid) => covers_map[lid] = true
      None => ()
    }
  }

  // 3. Dot-method calls `recv.method(...)` matched against referenced types first,
  //    then against same-package `Type::method` definitions if no referenced type matched.
  for mname in extract_dot_method_calls(body) {
    let mut matched_ref_type = false
    ref_types.each((_, pair) => {
      let (tp, tname) = pair
      match def_lid_by_pkg_name.get("\{tp}\u0000\{tname}::\{mname}") {
        Some(lid) => {
          covers_map[lid] = true
          matched_ref_type = true
        }
        None => ()
      }
    })
    if !matched_ref_type {
      let suffix = "::" + mname
      for pair in pkg_method_lids.get(pkg_key).unwrap_or([]) {
        if pair.0.has_suffix(suffix) {
          covers_map[pair.1] = true
        }
      }
    }
  }

  let out : Array[String] = []
  covers_map.each((k, _v) => out.push(k))
  sort_strings_lex(out)
  out
}

///|
fn build_entity_record(
  entity_id : String,
  entity_type : String,
  revision : String,
  provenance : String,
  extractor : String,
  properties : Json,
) -> Json {
  jobj([
    ("entity_id", jstr(entity_id)),
    ("entity_type", jstr(entity_type)),
    ("revision", jstr(revision)),
    ("provenance", jstr(provenance)),
    ("provenance_meta", jobj([("extractor", jstr(extractor))])),
    ("properties", properties),
  ])
}

///|
fn build_edge_record(
  edge_id : String,
  rel_type : String,
  revision : String,
  from_id : String,
  to_id : String,
  provenance : String,
  extractor : String,
  properties? : Json? = None,
) -> Json {
  let entries : Array[(String, Json)] = [
    ("edge_id", jstr(edge_id)),
    ("rel_type", jstr(rel_type)),
    ("revision", jstr(revision)),
    ("from_revision", jstr(revision)),
    ("from_id", jstr(from_id)),
    ("to_revision", jstr(revision)),
    ("to_id", jstr(to_id)),
    ("provenance", jstr(provenance)),
    ("provenance_meta", jobj([("extractor", jstr(extractor))])),
  ]
  match properties {
    Some(p) => entries.push(("properties", p))
    None => ()
  }
  jobj(entries)
}

///|
fn def_to_json(d : ExtractedDef) -> Json {
  jobj([
    ("logical_id", jstr(d.logical_id)),
    ("package", jstr(d.package_key)),
    ("pkg_leaf", jstr(d.pkg_leaf)),
    ("kind", jstr(d.kind)),
    ("name", jstr(d.name)),
    ("visibility", jstr(d.visibility)),
    ("signature", jstr(d.signature)),
    ("doc_comment", jstr(d.doc_comment)),
    ("body", jstr(d.body)),
    ("interface_digest", jstr(d.interface_digest)),
    ("body_digest", jstr(d.body_digest)),
    ("closure_digest", jstr(d.closure_digest)),
    ("version_id", jstr(d.version_id)),
    ("file", jstr(d.file)),
    ("start_line", jint(d.start_line)),
    ("end_line", jint(d.end_line)),
    ("provenance", jstr(d.provenance)),
    ("extractor", jstr(d.extractor)),
  ])
}

///|
fn test_spec_to_json(
  t : ExtractedTestSpec,
  covers? : Array[String]? = None,
) -> Json {
  let fields : Array[(String, Json)] = [
    ("kind", jstr(t.kind)),
    ("name", jstr(t.name)),
    ("package", jstr(t.package_key)),
    ("pkg_leaf", jstr(t.pkg_leaf)),
    ("file", jstr(t.file)),
    ("line", jint(t.line)),
    ("body", jstr(t.body)),
  ]
  match covers {
    Some(c) => fields.push(("covers", jstr_arr(c)))
    None => ()
  }
  jobj(fields)
}

///|
fn parse_logical_id_or_make(d : ExtractedDef) -> @id.LogicalDefId {
  match @id.LogicalDefId::parse(d.logical_id) {
    Some(id) => id
    None => @id.LogicalDefId::make(d.package_key, d.kind, d.name)
  }
}

///|
fn parse_interface_digest_or_compute(d : ExtractedDef) -> @id.InterfaceDigest {
  match @id.InterfaceDigest::parse(d.interface_digest) {
    Some(id) => id
    None => @id.compute_interface_digest(d.signature)
  }
}

///|
fn parse_body_digest_or_compute(d : ExtractedDef) -> @id.BodyDigest {
  match @id.BodyDigest::parse(d.body_digest) {
    Some(id) => id
    None =>
      @id.compute_body_digest(
        d.body,
        ctx={ ..@id.BodyContext::default(), kind: d.kind },
      )
  }
}

///|
/// Compute per-definition transitive `ClosureDigest` values across all extracted definitions
/// using `hoskinson/agentic_identity::compute_closure_digest` over sorted
/// `(logical_id, interface_digest, body_digest)` triples.
pub fn compute_definitions_closure_digests(
  pkg_defs : Map[String, Array[ExtractedDef]],
  pkg_imports : Map[String, Array[(String, String)]],
  pkg_ext_imports : Map[String, Map[String, String]],
  pkg_if_digests : Map[String, String],
  all_defs_by_pkg_name : Map[String, ExtractedDef],
  leaf_to_pkg_key : Map[String, String],
  sorted_pkg_keys : Array[String],
) -> Unit {
  let all_defs_by_lid : Map[String, ExtractedDef] = Map([])
  let direct_deps_by_lid : Map[String, Array[String]] = Map([])
  let external_deps_by_lid : Map[String, Array[@id.DepDigestEntry]] = Map([])

  for pk in sorted_pkg_keys {
    for d in pkg_defs.get(pk).unwrap_or([]) {
      all_defs_by_lid[d.logical_id] = d
    }
  }

  // Pass 1: collect direct internal & external/unresolved dependencies for every definition.
  for pk in sorted_pkg_keys {
    let defs = pkg_defs.get(pk).unwrap_or([])
    let imports = pkg_imports.get(pk).unwrap_or([])
    let ext_imports = pkg_ext_imports.get(pk).unwrap_or(Map([]))
    let alias_to_pkg : Map[String, String] = Map([])
    for imp in imports {
      alias_to_pkg[imp.1] = imp.0
    }
    for d in defs {
      let lid = d.logical_id
      let direct_lids : Array[String] = []
      let direct_seen : Map[String, Bool] = Map([])
      let ext_deps : Array[@id.DepDigestEntry] = []
      let ext_seen : Map[String, Bool] = Map([])
      let combined_src = d.signature + "\n" + d.body

      for qcall in extract_qualified_calls(combined_src) {
        let (alias_name, callee_name) = qcall
        let target_pkg = match alias_to_pkg.get(alias_name) {
          Some(tp) => tp
          None => leaf_to_pkg_key.get(alias_name).unwrap_or(alias_name)
        }
        match all_defs_by_pkg_name.get("\{target_pkg}\u0000\{callee_name}") {
          Some(target_def) =>
            if target_def.logical_id != lid &&
              direct_seen.get(target_def.logical_id) is None {
              direct_seen[target_def.logical_id] = true
              direct_lids.push(target_def.logical_id)
            }
          None => {
            let ext_pkg = match ext_imports.get(alias_name) {
              Some(ep) => ep
              None =>
                match alias_to_pkg.get(alias_name) {
                  Some(tp) => tp
                  None => "ext/" + alias_name
                }
            }
            let ext_key = "\{ext_pkg}::\{callee_name}"
            if ext_seen.get(ext_key) is None {
              ext_seen[ext_key] = true
              let ext_if = match pkg_if_digests.get(target_pkg) {
                Some(dig) =>
                  match @id.InterfaceDigest::parse(dig) {
                    Some(parsed) => parsed
                    None =>
                      @id.compute_interface_digest(
                        "extern \{ext_pkg}::\{callee_name}",
                      )
                  }
                None =>
                  @id.compute_interface_digest(
                    "extern \{ext_pkg}::\{callee_name}",
                  )
              }
              let ext_body = @id.compute_body_digest(
                "extern \{ext_pkg}::\{callee_name}",
                ctx={ ..@id.BodyContext::default(), kind: "ext" },
              )
              ext_deps.push({
                logical: @id.LogicalDefId::make(ext_pkg, "ext", callee_name),
                interface: ext_if,
                body: ext_body,
              })
            }
          }
        }
      }

      for ref_name in extract_local_symbol_refs(combined_src) {
        if ref_name == d.name {
          continue
        }
        match all_defs_by_pkg_name.get("\{pk}\u0000\{ref_name}") {
          Some(target_def) =>
            if target_def.logical_id != lid &&
              direct_seen.get(target_def.logical_id) is None {
              direct_seen[target_def.logical_id] = true
              direct_lids.push(target_def.logical_id)
            }
          None => ()
        }
      }

      direct_deps_by_lid[lid] = direct_lids
      external_deps_by_lid[lid] = ext_deps
    }
  }

  // Pass 2: BFS transitive dependency closure per definition -> @id.compute_closure_digest
  for pk in sorted_pkg_keys {
    for d in pkg_defs.get(pk).unwrap_or([]) {
      let lid = d.logical_id
      let visited : Map[String, Bool] = Map([])
      visited[lid] = true
      let queue : Array[String] = []
      for dep_lid in direct_deps_by_lid.get(lid).unwrap_or([]) {
        if visited.get(dep_lid) is None {
          queue.push(dep_lid)
        }
      }
      let dep_entries : Array[@id.DepDigestEntry] = []
      for ext_e in external_deps_by_lid.get(lid).unwrap_or([]) {
        dep_entries.push(ext_e)
      }
      let mut qi = 0
      while qi < queue.length() {
        let cur_lid = queue[qi]
        qi = qi + 1
        if visited.get(cur_lid) is Some(_) {
          continue
        }
        visited[cur_lid] = true
        match all_defs_by_lid.get(cur_lid) {
          Some(dep_def) => {
            dep_entries.push({
              logical: parse_logical_id_or_make(dep_def),
              interface: parse_interface_digest_or_compute(dep_def),
              body: parse_body_digest_or_compute(dep_def),
            })
            for ext_e in external_deps_by_lid.get(cur_lid).unwrap_or([]) {
              dep_entries.push(ext_e)
            }
            for next_lid in direct_deps_by_lid.get(cur_lid).unwrap_or([]) {
              if visited.get(next_lid) is None {
                queue.push(next_lid)
              }
            }
          }
          None => ()
        }
      }
      let subject : @id.SymbolHandle = {
        logical: parse_logical_id_or_make(d),
        interface: parse_interface_digest_or_compute(d),
        body: parse_body_digest_or_compute(d),
      }
      d.closure_digest = @id.compute_closure_digest(subject, dep_entries).to_string()
    }
  }
}

///|
/// Materialize `revision` into a private temp dir, run sandboxed `moon info` (fail-closed
/// for single modules; multi-module monorepo auto-discovery when no root `moon.mod`/`moon.work`),
/// and build Draft 2020-12 `moonbit-source-facts/1` shards + `moonbit-graph-manifest/1`.
pub fn ensure_published(
  repo : String,
  revision? : String? = None,
  knowledge_dir? : String? = None,
  knowledge_stale? : Bool = false,
  module_filter? : String? = None,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let rev = normalize_rev(repo, revision)
  let reg_state = sync_registry_from_op_log(repo, rev)
  let tmp_dir = match mkdtemp(scratch_tmp_root(), "selune-pub-") {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let src_root = path_join(tmp_dir, "tree")
  match extract_git_tree_to_dir(repo, rev, src_root) {
    Ok(_) => ()
    Err(e) => {
      ignore(rmtree(tmp_dir))
      return Err(e)
    }
  }

  let (is_monorepo, mod_roots) = match
    discover_module_roots(src_root, module_filter~) {
    Ok(pair) => pair
    Err(e) => {
      ignore(rmtree(tmp_dir))
      return Err(e)
    }
  }

  // Run sandboxed `moon info` per module.
  // - Single-module / explicit --module: FAIL CLOSED if `moon info` fails (P0-06!).
  // - Multi-module monorepo auto-discovery: run `moon info` when fast/available for modules
  //   without pre-generated `.mbti` (or refresh cleanly), falling back to existing `.mbti` /
  //   AST parser provenance if an isolated sub-module lacks offline registry deps.
  let all_pkgs : Array[(DiscoveredPkg, String)] = []
  for mod_pair in mod_roots {
    let (mod_rel, mod_abs) = mod_pair
    if !is_monorepo {
      let info_spec = @tc.cmd_info(
        frozen=path_exists_any(path_join(mod_abs, ".mooncakes")),
        target_dir="/work/build",
      )
      let chdir_sub = if mod_rel == "." { None } else { Some(mod_rel) }
      let run = run_moon_in_bwrap_checked(
        src_root,
        info_spec.args,
        repo=Some(repo),
        timeout_s=120,
        writable_src=true,
        chdir_sub~,
      )
      if run.status != "passed" || run.rc != 0 {
        ignore(rmtree(tmp_dir))
        return Err(
          "moon info failed for \{rev} (\{run.status}, rc=\{run.rc}): \{substr(run.output, 0, 500)}",
        )
      }
    } else {
      // Check whether any package in this child module lacks `pkg.generated.mbti`
      let child_pkgs = discover_packages_in_module(src_root, mod_abs, mod_rel)
      let mut needs_info = false
      for cp in child_pkgs {
        if !is_file_follow(path_join(cp.pkg_dir, "pkg.generated.mbti")) {
          needs_info = true
          break
        }
      }
      if needs_info {
        let info_spec = @tc.cmd_info(frozen=true, target_dir="/work/build")
        let _ = run_moon_in_bwrap_checked(
          src_root,
          info_spec.args,
          repo=Some(repo),
          timeout_s=30,
          writable_src=true,
          chdir_sub=Some(mod_rel),
        )
      }
    }
    for p in discover_packages_in_module(src_root, mod_abs, mod_rel) {
      all_pkgs.push((p, mod_rel))
    }
  }
  // Sort packages deterministically BEFORE assigning LogicalDefId sequence numbers!
  all_pkgs.sort_by((a, b) => lex_compare(a.0.pkg_key, b.0.pkg_key))

  let pkg_defs : Map[String, Array[ExtractedDef]] = Map([])
  let pkg_imports : Map[String, Array[(String, String)]] = Map([])
  let pkg_test_imports : Map[String, Array[(String, String)]] = Map([])
  let pkg_ext_imports : Map[String, Map[String, String]] = Map([])
  let pkg_tests : Map[String, Array[ExtractedTestSpec]] = Map([])
  let all_defs_by_pkg_name : Map[String, ExtractedDef] = Map([])
  let def_lid_by_pkg_name : Map[String, String] = Map([])
  let pkg_method_lids : Map[String, Array[(String, String)]] = Map([])
  let leaf_to_pkg_key : Map[String, String] = Map([])
  let sorted_pkg_keys : Array[String] = []
  let pkg_dir_by_key : Map[String, String] = Map([])

  for pair in all_pkgs {
    let (pkg, mod_rel) = pair
    leaf_to_pkg_key[pkg.pkg_leaf] = pkg.pkg_key
    pkg_dir_by_key[pkg.pkg_key] = pkg.pkg_dir
    let mbti_path = path_join(pkg.pkg_dir, "pkg.generated.mbti")
    let (mbti_entries, pkg_impls) = parse_mbti_entries(mbti_path)
    let mbti_sigs : Map[String, (String, String, String)] = Map([])
    let mbti_if_entries : Map[String, String] = Map([])
    mbti_entries.each((name, tuple) => {
      mbti_sigs[name] = (tuple.0, tuple.1, tuple.2)
      mbti_if_entries[name] = tuple.3
    })
    let (defs, tspecs) = extract_mbt_definitions(
      src_root,
      pkg.pkg_key,
      pkg.pkg_leaf,
      pkg.pkg_dir,
      mbti_sigs,
      registry=Some(reg_state.registry),
      trait_coherence_set=pkg_impls,
      mbti_if_entries~,
    )
    pkg_defs[pkg.pkg_key] = defs
    pkg_imports[pkg.pkg_key] = parse_pkg_imports(
      pkg.pkg_dir,
      pkg.mod_name,
      mod_rel~,
    )
    pkg_test_imports[pkg.pkg_key] = parse_pkg_test_imports(
      pkg.pkg_dir,
      pkg.mod_name,
      mod_rel~,
    )
    pkg_ext_imports[pkg.pkg_key] = parse_external_pkg_imports(
      pkg.pkg_dir,
      pkg.mod_name,
    )
    pkg_tests[pkg.pkg_key] = tspecs
    sorted_pkg_keys.push(pkg.pkg_key)
    let m_list : Array[(String, String)] = []
    for d in defs {
      all_defs_by_pkg_name["\{pkg.pkg_key}\u0000\{d.name}"] = d
      def_lid_by_pkg_name["\{pkg.pkg_key}\u0000\{d.name}"] = d.logical_id
      if d.name.contains("::") {
        m_list.push((d.name, d.logical_id))
      }
    }
    pkg_method_lids[pkg.pkg_key] = m_list
  }
  sort_strings_lex(sorted_pkg_keys)
  ignore(save_logical_id_registry(repo, reg_state))

  let pkg_if_digests : Map[String, String] = Map([])
  for pk in sorted_pkg_keys {
    let pkg_dir = pkg_dir_by_key.get(pk).unwrap_or(src_root)
    let mbti_path = path_join(pkg_dir, "pkg.generated.mbti")
    match read_file_str(mbti_path) {
      Ok(mbti_text) =>
        pkg_if_digests[pk] = @id.compute_package_interface_digest(mbti_text).to_string()
      Err(_) => {
        let defs = pkg_defs.get(pk).unwrap_or([])
        let items : Array[String] = []
        for d in defs {
          items.push("\{d.logical_id}:\{d.interface_digest}")
        }
        sort_strings_lex(items)
        pkg_if_digests[pk] = "if:sha256:" + sha256_str_hex(join_strings(items, "|"))
      }
    }
  }

  // Compute real per-definition transitive ClosureDigest triples across the whole repository!
  compute_definitions_closure_digests(
    pkg_defs,
    pkg_imports,
    pkg_ext_imports,
    pkg_if_digests,
    all_defs_by_pkg_name,
    leaf_to_pkg_key,
    sorted_pkg_keys,
  )

  let shards_by_pkg : Map[String, Json] = Map([])
  let pkg_shard_digests : Map[String, Json] = Map([])
  let pkg_shards_for_sql : Array[(String, String, String, Json)] = []
  let defs_by_vid : Map[String, Json] = Map([])
  let tests_by_eid : Map[String, Json] = Map([])
  let all_edges_out : Array[Json] = []
  let all_defs_out : Array[Json] = []
  let all_tests_out : Array[Json] = []

  for pk in sorted_pkg_keys {
    let defs = pkg_defs.get(pk).unwrap_or([])
    let imports = pkg_imports.get(pk).unwrap_or([])
    let tspecs = pkg_tests.get(pk).unwrap_or([])
    let pkg_dir = pkg_dir_by_key.get(pk).unwrap_or(src_root)

    let alias_to_pkg : Map[String, String] = Map([])
    let dep_if_map : Map[String, Json] = Map([])
    for imp in imports {
      alias_to_pkg[imp.1] = imp.0
      match pkg_if_digests.get(imp.0) {
        Some(dig) => dep_if_map[imp.0] = jstr(dig)
        None => ()
      }
    }

    // Package source digest for shard_key
    let src_entries : Array[(String, String, Int)] = []
    walk_tree_no_follow(
      pkg_dir,
      [".git", ".agentic", "_build", ".mooncakes"],
      src_entries,
    )
    let src_hash_buf : Array[Byte] = []
    for item in src_entries {
      let (abs_f, _r, kind) = item
      if kind != 1 {
        continue
      }
      let base = path_basename(abs_f)
      if base.has_suffix(".mbt") ||
        base.has_suffix(".mbti") ||
        base.has_suffix(".mbtp") ||
        base == "moon.pkg" {
        let rel_src = match path_relative_to(abs_f, src_root) {
          Some(r) => r
          None => base
        }
        for b in @utf8.encode(rel_src) {
          src_hash_buf.push(b)
        }
        src_hash_buf.push(b'\x00')
        match read_file_bytes(abs_f) {
          Ok(fb) =>
            for b in fb {
              src_hash_buf.push(b)
            }
          Err(_) => ()
        }
        src_hash_buf.push(b'\x00')
      }
    }
    let pkg_src_digest = "sha256:" +
      sha256_bytes_hex(Bytes::from_array(src_hash_buf))

    let entities : Array[(String, String, Json)] = []
    let edges : Array[(String, String, String, Json)] = []
    let edge_dedup : Map[String, Bool] = Map([])

    for d in defs {
      let cl_digest = d.closure_digest
      let body_tail = substr(
        d.body_digest,
        if d.body_digest.length() > 12 { d.body_digest.length() - 12 } else { 0 },
        d.body_digest.length(),
      )
      let vid = "ver:\{pk}:\{d.name}:\{body_tail}"
      d.version_id = vid
      let lid = d.logical_id

      let span = jobj([
        ("file_path", jstr(d.file)),
        ("start_line", jint(if d.start_line < 0 { 0 } else { d.start_line })),
        ("start_col", jint(0)),
        ("end_line", jint(if d.end_line < 0 { 0 } else { d.end_line })),
        ("end_col", jint(1)),
      ])
      entities.push(
        (
          lid,
          d.provenance,
          build_entity_record(
            lid,
            "LogicalDefinition",
            rev,
            d.provenance,
            d.extractor,
            jobj([
              ("logical_id", jstr(lid)),
              ("package", jstr(pk)),
              ("kind", jstr(d.kind)),
              ("name", jstr(d.name)),
              ("visibility", jstr(d.visibility)),
              ("span", span),
            ]),
          ),
        ),
      )
      let dv_props : Array[(String, Json)] = [
        ("logical_id", jstr(lid)),
        ("interface_digest", jstr(d.interface_digest)),
        ("body_digest", jstr(d.body_digest)),
        ("closure_digest", jstr(cl_digest)),
        ("package", jstr(pk)),
        ("signature", jstr(substr(d.signature, 0, 8192))),
        ("span", span),
      ]
      if !d.doc_comment.is_empty() {
        dv_props.push(("doc_comment", jstr(substr(d.doc_comment, 0, 16384))))
      }
      entities.push(
        (
          vid,
          d.provenance,
          build_entity_record(
            vid,
            "DefinitionVersion",
            rev,
            d.provenance,
            d.extractor,
            jobj(dv_props),
          ),
        ),
      )
      let ver_eid = "edge:ver:\{pk}:\{d.name}"
      edges.push(
        (
          ver_eid,
          "VERSION_OF",
          d.provenance,
          build_edge_record(
            ver_eid,
            "VERSION_OF",
            rev,
            vid,
            lid,
            d.provenance,
            d.extractor,
          ),
        ),
      )

      // Qualified calls `@alias.fn` -> CALLS & DEPENDS_ON (honestly tagged parser_extracted!)
      for qcall in extract_qualified_calls(d.body) {
        let (alias_name, callee_name) = qcall
        let target_pkg = match alias_to_pkg.get(alias_name) {
          Some(tp) => tp
          None => leaf_to_pkg_key.get(alias_name).unwrap_or(alias_name)
        }
        match all_defs_by_pkg_name.get("\{target_pkg}\u0000\{callee_name}") {
          Some(target_def) =>
            if target_def.logical_id != lid {
              let eid = "edge:calls:\{lid}->\{target_def.logical_id}"
              if edge_dedup.get(eid) is None {
                edge_dedup[eid] = true
                let props : Array[(String, Json)] = [
                  ("call_site_file", jstr(d.file)),
                  ("is_direct", jbool(true)),
                ]
                match
                  find_call_site_in_body(
                    d.body,
                    d.body_start_line,
                    d.body_start_col,
                    Some(alias_name),
                    callee_name,
                  ) {
                  Some((cl, cc)) => {
                    props.push(("call_site_line", jint(cl)))
                    props.push(("call_site_col", jint(cc)))
                  }
                  None => props.push(("call_site_line", jint(d.start_line)))
                }
                edges.push(
                  (
                    eid,
                    "CALLS",
                    "parser_extracted",
                    build_edge_record(
                      eid,
                      "CALLS",
                      rev,
                      lid,
                      target_def.logical_id,
                      "parser_extracted",
                      "regex_source_scanner",
                      properties=Some(jobj(props)),
                    ),
                  ),
                )
              }
              let dep_eid = "edge:deps:\{lid}->\{target_def.logical_id}"
              if edge_dedup.get(dep_eid) is None {
                edge_dedup[dep_eid] = true
                edges.push(
                  (
                    dep_eid,
                    "DEPENDS_ON",
                    "parser_extracted",
                    build_edge_record(
                      dep_eid,
                      "DEPENDS_ON",
                      rev,
                      lid,
                      target_def.logical_id,
                      "parser_extracted",
                      "regex_source_scanner",
                      properties=Some(jobj([("is_direct", jbool(true))])),
                    ),
                  ),
                )
              }
            }
          None => ()
        }
      }

      // Local calls `callee(...)` -> CALLS
      for callee_name in extract_local_calls(d.body) {
        if callee_name == d.name {
          continue
        }
        match all_defs_by_pkg_name.get("\{pk}\u0000\{callee_name}") {
          Some(target_def) =>
            if target_def.logical_id != lid {
              let eid = "edge:local_calls:\{lid}->\{target_def.logical_id}"
              if edge_dedup.get(eid) is None {
                edge_dedup[eid] = true
                let props : Array[(String, Json)] = [
                  ("call_site_file", jstr(d.file)),
                  ("is_direct", jbool(true)),
                ]
                match
                  find_call_site_in_body(
                    d.body,
                    d.body_start_line,
                    d.body_start_col,
                    None,
                    callee_name,
                  ) {
                  Some((cl, cc)) => {
                    props.push(("call_site_line", jint(cl)))
                    props.push(("call_site_col", jint(cc)))
                  }
                  None => props.push(("call_site_line", jint(d.start_line)))
                }
                edges.push(
                  (
                    eid,
                    "CALLS",
                    "parser_extracted",
                    build_edge_record(
                      eid,
                      "CALLS",
                      rev,
                      lid,
                      target_def.logical_id,
                      "parser_extracted",
                      "regex_source_scanner",
                      properties=Some(jobj(props)),
                    ),
                  ),
                )
              }
            }
          None => ()
        }
      }
      let dj = def_to_json(d)
      all_defs_out.push(dj)
      defs_by_vid[d.version_id] = dj
    }

    // ProofObligation / Specification entities
    let test_alias_to_pkg : Map[String, String] = Map([])
    alias_to_pkg.each((k, v) => test_alias_to_pkg[k] = v)
    for imp in pkg_test_imports.get(pk).unwrap_or([]) {
      test_alias_to_pkg[imp.1] = imp.0
    }
    let test_file_helpers : Map[String, Map[String, String]] = Map([])
    for idx_t = 0; idx_t < tspecs.length(); idx_t = idx_t + 1 {
      let ts = tspecs[idx_t]
      let tj = if ts.kind == "spec" {
        test_spec_to_json(ts)
      } else {
        let helpers = match test_file_helpers.get(ts.file) {
          Some(h) => h
          None => {
            let h = match read_file_str(path_join(src_root, ts.file)) {
              Ok(src_txt) => extract_test_file_helpers(src_txt)
              Err(_) => Map([])
            }
            test_file_helpers[ts.file] = h
            h
          }
        }
        let expanded_body = expand_test_body_with_helpers(ts.body, helpers)
        let covers = compute_test_covers_from_maps(
          ts.package_key,
          ts.pkg_leaf,
          expanded_body,
          test_alias_to_pkg,
          leaf_to_pkg_key,
          def_lid_by_pkg_name,
          pkg_method_lids,
        )
        test_spec_to_json(ts, covers=Some(covers))
      }
      all_tests_out.push(tj)
      let spec_dig = "spec:sha256:" + sha256_str_hex("\{ts.file}|\{ts.body}")
      if ts.kind == "spec" {
        let sid = "spec:\{pk}:\{ts.name}:\{idx_t}"
        tests_by_eid[sid] = tj
        entities.push(
          (
            sid,
            "parser_extracted",
            build_entity_record(
              sid,
              "Specification",
              rev,
              "parser_extracted",
              "mbtp_scanner",
              jobj([
                ("specification_digest", jstr(spec_dig)),
                ("spec_id", jstr(sid)),
                ("kind", jstr("mbtp_predicate")),
                ("file_path", jstr(ts.file)),
                ("protected", jbool(true)),
              ]),
            ),
          ),
        )
      } else {
        let h8 = substr(sha256_str_hex(ts.name), 0, 8)
        let ob_id = "ob:\{pk}:test:\{idx_t}:\{h8}"
        tests_by_eid[ob_id] = tj
        entities.push(
          (
            ob_id,
            "parser_extracted",
            build_entity_record(
              ob_id,
              "ProofObligation",
              rev,
              "parser_extracted",
              "test_block_scanner",
              jobj([
                ("obligation_id", jstr(ob_id)),
                ("kind", jstr("test")),
                ("specification_digest", jstr(spec_dig)),
                ("protected", jbool(true)),
              ]),
            ),
          ),
        )
      }
    }

    entities.sort_by((a, b) => {
      let c = lex_compare(a.0, b.0)
      if c != 0 { c } else { lex_compare(a.1, b.1) }
    })
    edges.sort_by((a, b) => {
      let c1 = lex_compare(a.0, b.0)
      if c1 != 0 {
        c1
      } else {
        let c2 = lex_compare(a.1, b.1)
        if c2 != 0 { c2 } else { lex_compare(a.2, b.2) }
      }
    })
    let ent_arr : Array[Json] = []
    for e in entities {
      ent_arr.push(e.2)
    }
    let edge_arr : Array[Json] = []
    for e in edges {
      edge_arr.push(e.3)
      all_edges_out.push(e.3)
    }

    let shard = jobj([
      ("schema", jstr("moonbit-source-facts/1")),
      ("revision", jstr(rev)),
      ("toolchain_digest", jstr(tc_digest)),
      ("package", jstr(pk)),
      ("entities", jarr(ent_arr)),
      ("edges", jarr(edge_arr)),
      (
        "shard_key",
        jobj([
          ("package_source_digest", jstr(pkg_src_digest)),
          ("dependency_interface_digests", Json::object(dep_if_map)),
          ("toolchain_digest", jstr(tc_digest)),
          ("schema_version", jstr("moonbit-source-facts/1")),
        ]),
      ),
    ])
    let shard_raw = canonical_json(shard)
    let shard_hex = sha256_str_hex(shard_raw)
    let shard_digest = "sha256:" + shard_hex
    let shard_path = path_join(adir, "fact_store/shards/\{shard_hex}.json")
    if !is_file_follow(shard_path) {
      match write_file_str_atomic(shard_path, shard_raw) {
        Ok(_) => ()
        Err(e) => {
          ignore(rmtree(tmp_dir))
          return Err(e)
        }
      }
    }
    shards_by_pkg[pk] = shard
    pkg_shard_digests[pk] = jstr(shard_digest)
    pkg_shards_for_sql.push((pk, shard_digest, shard_raw, shard))
  }

  ignore(rmtree(tmp_dir))

  // Optional knowledge layer hash (excluding held-out paths!)
  let knowledge_layer_json : Json = if !knowledge_stale {
    match knowledge_dir {
      Some(kdir) =>
        if is_dir_follow(kdir) {
          let k_entries : Array[(String, String, Int)] = []
          walk_tree_no_follow(kdir, [".git", ".agentic", "_build"], k_entries)
          let k_buf : Array[Byte] = []
          for item in k_entries {
            let (abs_f, _rel, kind) = item
            if kind != 1 || !abs_f.has_suffix(".md") {
              continue
            }
            let rel_doc = match path_relative_to(abs_f, repo) {
              Some(r) => r
              None => path_basename(abs_f)
            }
            if is_held_out_path(rel_doc) {
              continue
            }
            for b in @utf8.encode(rel_doc) {
              k_buf.push(b)
            }
            match read_file_bytes(abs_f) {
              Ok(fb) =>
                for b in fb {
                  k_buf.push(b)
                }
              Err(_) => ()
            }
          }
          jstr("sha256:" + sha256_bytes_hex(Bytes::from_array(k_buf)))
        } else {
          jnull()
        }
      None => jnull()
    }
  } else {
    jnull()
  }

  let manifest_core = jobj([
    ("schema", jstr("moonbit-graph-manifest/1")),
    ("revision", jstr(rev)),
    ("toolchain_digest", jstr(tc_digest)),
    ("fact_schema", jstr("moonbit-source-facts/1")),
    ("shards", Json::object(pkg_shard_digests)),
    ("knowledge_layer", knowledge_layer_json),
  ])
  let man_hex = sha256_str_hex(canonical_json(manifest_core))
  let manifest_digest = "man:sha256:" + man_hex
  let manifest = jobj([
    ("schema", jstr("moonbit-graph-manifest/1")),
    ("revision", jstr(rev)),
    ("toolchain_digest", jstr(tc_digest)),
    ("fact_schema", jstr("moonbit-source-facts/1")),
    ("shards", Json::object(pkg_shard_digests)),
    ("knowledge_layer", knowledge_layer_json),
    ("manifest_digest", jstr(manifest_digest)),
  ])

  let man_path = path_join(adir, "fact_store/manifests/\{man_hex}.json")
  match write_file_str_atomic(man_path, canonical_json(manifest)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // Gap 13 (D5): Atomically publish shards, manifest, revision_index, entities, edges,
  // and auto-materialized OGS Graph Adapter tables into `.agentic/fact_store/index.sqlite`!
  match
    sqlite_publish_facts(
      repo,
      rev,
      tc_digest,
      manifest,
      pkg_shards_for_sql,
      defs_by_vid,
      tests_by_eid,
    ) {
    Ok(_) => Ok(manifest)
    Err(e) => Err(e)
  }
}

///|
pub fn load_or_publish_snapshot(
  repo : String,
  revision? : String? = None,
  module_filter? : String? = None,
) -> Result[Json, String] {
  load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only=false)
}

///|
fn load_or_publish_snapshot_mode(
  repo : String,
  revision? : String? = None,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  if !read_only {
    ignore(ensure_agentic_dir(repo))
  }
  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let rev = normalize_rev(repo, revision)
  if module_filter is None {
    match sqlite_load_snapshot_mode(repo, rev, tc_digest, read_only) {
      Some(snap) => return Ok(snap)
      None => ()
    }
  }
  if read_only {
    return Err("fact_store_unindexed_read_only")
  }
  match ensure_published(repo, revision=Some(rev), module_filter~) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match sqlite_load_snapshot(repo, rev, tc_digest) {
    Some(snap) => Ok(snap)
    None => Err("failed to reload published snapshot from SQLite for \{rev}")
  }
}

///|
/// Reconstruct `{revision, entities, edges}` from published shard files for `revision`,
/// re-hashing every shard on load to detect tampering or corruption (Gap 79).
pub fn load_revision_store_snapshot(
  repo : String,
  snap_meta : Json,
) -> Result[Json, String] {
  let adir = path_join(repo, ".agentic")
  let rev = jget_str_or(snap_meta, "revision", "")
  let manifest = match jget(snap_meta, "manifest") {
    Some(m) => m
    None => return Err("snapshot missing manifest")
  }
  let manifest_tc = jget_str_or(manifest, "toolchain_digest", "")
  let shards_map = match jget_obj(manifest, "shards") {
    Some(sm) => sm
    None => return Err("manifest missing shards map")
  }
  let pkg_keys : Array[String] = []
  shards_map.each((k, _v) => pkg_keys.push(k))
  sort_strings_lex(pkg_keys)

  let all_entities : Array[Json] = []
  let all_edges : Array[Json] = []
  for pk in pkg_keys {
    let dig = match shards_map.get(pk) {
      Some(String(s)) => s
      _ => continue
    }
    let hex_part = if dig.has_prefix("sha256:") {
      substr(dig, 7, dig.length())
    } else {
      dig
    }
    let sp = path_join(adir, "fact_store/shards/\{hex_part}.json")
    let raw_str = match read_file_str(sp) {
      Ok(s) => s
      Err(e) => return Err("missing shard \{sp}: \{e}")
    }
    let shard = match parse_json_str(raw_str) {
      Ok(j) => j
      Err(e) => return Err("corrupt shard JSON \{sp}: \{e}")
    }
    let raw_hash = sha256_str_hex(raw_str)
    let canon_hash = sha256_str_hex(canonical_json(shard))
    if raw_hash != hex_part && canon_hash != hex_part {
      return Err(
        "shard digest mismatch for \{sp}: expected sha256:\{hex_part}, actual sha256:\{canon_hash}",
      )
    }
    let shard_tc = jget_str_or(shard, "toolchain_digest", "")
    if !manifest_tc.is_empty() && !shard_tc.is_empty() && shard_tc != manifest_tc {
      return Err(
        "shard toolchain_digest mismatch for \{sp}: expected \{manifest_tc}, got \{shard_tc}",
      )
    }
    for ent in jget_arr(shard, "entities") {
      all_entities.push(ent)
    }
    for edge in jget_arr(shard, "edges") {
      all_edges.push(edge)
    }
  }
  Ok(
    jobj([
      ("revision", jstr(rev)),
      ("entities", jarr(all_entities)),
      ("edges", jarr(all_edges)),
    ]),
  )
}

///|
pub fn cmd_find(
  repo : String,
  revision : String?,
  name_opt : String?,
  type_opt : String?,
  pkg_opt : String?,
  kind_opt : String?,
  module_filter? : String? = None,
) -> Result[Json, String] {
  cmd_find_mode(
    repo,
    revision,
    name_opt,
    type_opt,
    pkg_opt,
    kind_opt,
    module_filter~,
    read_only=false,
  )
}

///|
fn cmd_find_mode(
  repo : String,
  revision : String?,
  name_opt : String?,
  type_opt : String?,
  pkg_opt : String?,
  kind_opt : String?,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  let snap = match
    load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rev = jget_str_or(snap, "revision", "")
  let name_q = ascii_lower(name_opt.unwrap_or("").trim().to_owned())
  let type_q = ascii_lower(type_opt.unwrap_or("").trim().to_owned())
  let pkg_q = ascii_lower(pkg_opt.unwrap_or("").trim().to_owned())
  let kind_q = ascii_lower(kind_opt.unwrap_or("").trim().to_owned())

  // Gap 13: Read definitions through the SQLite Graph Adapter (`ogs_graph_nodes` / `ogs_graph_edges`)!
  let defs_arr = match
    sqlite_graph_find_definitions_mode(
      repo, rev, name_q, type_q, pkg_q, kind_q, read_only,
    ) {
    Ok(rows) => rows
    Err(e) => return Err(e)
  }
  Ok(
    jobj([
      ("revision", jstr(rev)),
      (
        "query",
        jobj([
          ("name", match name_opt { Some(v) => jstr(v); None => jnull() }),
          ("type", match type_opt { Some(v) => jstr(v); None => jnull() }),
          ("package", match pkg_opt { Some(v) => jstr(v); None => jnull() }),
          ("kind", match kind_opt { Some(v) => jstr(v); None => jnull() }),
        ]),
      ),
      ("count", jint(defs_arr.length())),
      ("definitions", jarr(defs_arr)),
    ]),
  )
}

///|
pub fn resolve_def_id(snap : Json, raw_def : String) -> String {
  let defs = jget_arr(snap, "definitions")
  if raw_def.has_prefix("def:") {
    for d in defs {
      if jget_str_or(d, "logical_id", "") == raw_def {
        return raw_def
      }
    }
    let (full_pkg_opt, leaf_opt, kind_opt, bare_name) = parse_symbol_ref_with_kind(
      raw_def,
    )
    let matches : Array[(String, String)] = []
    for d in defs {
      let pkg = jget_str_or(d, "package", "")
      let leaf = jget_str_or(d, "pkg_leaf", path_basename(pkg))
      let d_name = jget_str_or(d, "name", "")
      let d_kind = jget_str_or(d, "kind", "")
      let pkg_ok = match (full_pkg_opt, leaf_opt) {
        (Some(fp), Some(pl)) => pkg == fp || pkg == pl || leaf == pl
        (Some(fp), None) => pkg == fp || leaf == path_basename(fp)
        (None, Some(pl)) => pkg == pl || leaf == pl
        (None, None) => true
      }
      if d_name == bare_name && pkg_ok {
        matches.push((d_kind, jget_str_or(d, "logical_id", "")))
      }
    }
    if matches.length() == 1 {
      return matches[0].1
    }
    match kind_opt {
      Some(k) => {
        let kind_matches : Array[String] = []
        for m in matches {
          if m.0 == k {
            kind_matches.push(m.1)
          }
        }
        if kind_matches.length() == 1 {
          return kind_matches[0]
        }
      }
      None => ()
    }
    return raw_def
  }
  for d in defs {
    let pkg = jget_str_or(d, "package", "")
    let leaf = jget_str_or(d, "pkg_leaf", path_basename(pkg))
    let name = jget_str_or(d, "name", "")
    if "\{pkg}.\{name}" == raw_def ||
      "\{leaf}.\{name}" == raw_def ||
      name == raw_def {
      return jget_str_or(d, "logical_id", raw_def)
    }
  }
  raw_def
}

///|
pub fn traverse_graph(
  snap : Json,
  root_id : String,
  direction : String,
  depth : Int,
) -> (Array[Json], Array[Json]) {
  let defs_by_id : Map[String, Json] = Map([])
  for d in jget_arr(snap, "definitions") {
    defs_by_id[jget_str_or(d, "logical_id", "")] = d
  }
  let rel_edges : Array[Json] = []
  for e in jget_arr(snap, "edges") {
    let rt = jget_str_or(e, "rel_type", "")
    if rt == "CALLS" || rt == "DEPENDS_ON" {
      rel_edges.push(e)
    }
  }
  let visited_depth : Map[String, Int] = Map([])
  visited_depth[root_id] = 0
  let mut frontier : Map[String, Bool] = Map([])
  frontier[root_id] = true
  let found_edges : Array[Json] = []

  let steps = if depth < 0 { 0 } else { depth }
  for step = 0; step < steps; step = step + 1 {
    let next_hop = step + 1
    let next_frontier : Map[String, Bool] = Map([])
    for e in rel_edges {
      let from_id = jget_str_or(e, "from_id", "")
      let to_id = jget_str_or(e, "to_id", "")
      if direction == "out" && frontier.get(from_id) is Some(true) {
        found_edges.push(e)
        if visited_depth.get(to_id) is None {
          visited_depth[to_id] = next_hop
          next_frontier[to_id] = true
        }
      } else if direction == "in" && frontier.get(to_id) is Some(true) {
        found_edges.push(e)
        if visited_depth.get(from_id) is None {
          visited_depth[from_id] = next_hop
          next_frontier[from_id] = true
        }
      }
    }
    frontier = next_frontier
    if frontier.is_empty() {
      break
    }
  }

  let id_depths : Array[(String, Int)] = []
  visited_depth.each((k, h) => if k != root_id && h > 0 { id_depths.push((k, h)) })
  id_depths.sort_by((a, b) => {
    let c = a.1.compare(b.1)
    if c != 0 { c } else { lex_compare(a.0, b.0) }
  })
  let found_defs : Array[Json] = []
  for pair in id_depths {
    let (did, hop) = pair
    match defs_by_id.get(did) {
      Some(d) =>
        found_defs.push(
          jobj([
            ("logical_id", jstr(jget_str_or(d, "logical_id", ""))),
            ("package", jstr(jget_str_or(d, "package", ""))),
            ("name", jstr(jget_str_or(d, "name", ""))),
            ("signature", jstr(jget_str_or(d, "signature", ""))),
            ("interface_digest", jstr(jget_str_or(d, "interface_digest", ""))),
            ("body_digest", jstr(jget_str_or(d, "body_digest", ""))),
            ("file", jstr(jget_str_or(d, "file", ""))),
            ("line", jint(jget_int(d, "start_line").unwrap_or(1))),
            ("provenance", jstr(jget_str_or(d, "provenance", "parser_extracted"))),
            ("depth", jint(hop)),
          ]),
        )
      None => ()
    }
  }
  (found_defs, found_edges)
}

///|
pub fn cmd_graph_query(
  repo : String,
  revision : String?,
  raw_def_id : String,
  depth : Int,
  mode : String,
  module_filter? : String? = None,
) -> Result[Json, String] {
  cmd_graph_query_mode(
    repo,
    revision,
    raw_def_id,
    depth,
    mode,
    module_filter~,
    read_only=false,
  )
}

///|
fn cmd_graph_query_mode(
  repo : String,
  revision : String?,
  raw_def_id : String,
  depth : Int,
  mode : String,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  let snap = match
    load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let root = resolve_def_id(snap, raw_def_id)
  let direction = if mode == "deps" { "out" } else { "in" }
  let rev = jget_str_or(snap, "revision", "")
  // Gap 13: Traverse through SQLite Graph Adapter (`WITH RECURSIVE` over `ogs_graph_edges` & `ogs_graph_nodes`)!
  let (defs, edges) = match
    sqlite_graph_traverse_mode(repo, rev, root, direction, depth, read_only) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  if mode == "impact" {
    let pkg_list : Array[String] = []
    for d in defs {
      pkg_list.push(jget_str_or(d, "package", ""))
    }
    for d in jget_arr(snap, "definitions") {
      if jget_str_or(d, "logical_id", "") == root {
        pkg_list.push(jget_str_or(d, "package", ""))
      }
    }
    let pkgs = dedup_sorted(pkg_list)
    let test_files : Array[String] = []
    for t in jget_arr(snap, "tests_and_specs") {
      let tf = jget_str_or(t, "file", "")
      let tp = jget_str_or(t, "package", "")
      if array_contains_str(pkgs, tp) && !is_held_out_path(tf) {
        test_files.push(tf)
      }
    }
    return Ok(
      jobj([
        ("revision", jstr(rev)),
        ("root", jstr(root)),
        ("depth", jint(depth)),
        ("transitive_count", jint(defs.length())),
        ("affected_packages", jstr_arr(pkgs)),
        ("affected_definitions", jarr(defs)),
        ("affected_tests", jstr_arr(dedup_sorted(test_files))),
        ("edges", jarr(edges)),
      ]),
    )
  }
  Ok(
    jobj([
      ("revision", jstr(rev)),
      ("root", jstr(root)),
      ("direction", jstr(mode)),
      ("depth", jint(depth)),
      ("count", jint(defs.length())),
      ("definitions", jarr(defs)),
      ("edges", jarr(edges)),
    ]),
  )
}
