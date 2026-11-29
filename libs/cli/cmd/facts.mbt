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
/// Strip `//` line comments and alpha-rename local `let [mut] var` bindings canonically.
pub fn canonicalize_body_text(body : String) -> String {
  // 1. Strip line comments outside string literals
  let stripped = StringBuilder(capacity=body.length())
  let mut i = 0
  let n = body.length()
  let mut in_str = false
  let mut esc = false
  while i < n {
    let ch = body[i]
    if in_str {
      stripped.write_char(ch.to_int().unsafe_to_char())
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '"' {
        in_str = false
      }
      i = i + 1
    } else if ch == '"' {
      in_str = true
      stripped.write_char('"')
      i = i + 1
    } else if ch == '/' && i + 1 < n && body[i + 1] == '/' {
      while i < n && body[i] != '\n' {
        i = i + 1
      }
    } else {
      stripped.write_char(ch.to_int().unsafe_to_char())
      i = i + 1
    }
  }
  let no_comments = stripped.to_string()
  // 2. Collect `let [mut] <var>` bindings in order
  let renames : Map[String, String] = Map([])
  let mut counter = 0
  let m = no_comments.length()
  let mut pos = 0
  while pos < m {
    let c = no_comments[pos].to_int()
    if is_ident_start(c) {
      let mut end = pos + 1
      while end < m && is_ident_char(no_comments[end].to_int()) {
        end = end + 1
      }
      let tok = substr(no_comments, pos, end)
      if tok == "let" {
        let mut p2 = end
        while p2 < m && is_ws(no_comments[p2].to_int()) {
          p2 = p2 + 1
        }
        if p2 < m && is_ident_start(no_comments[p2].to_int()) {
          let mut e2 = p2 + 1
          while e2 < m && is_ident_char(no_comments[e2].to_int()) {
            e2 = e2 + 1
          }
          let mut var_name = substr(no_comments, p2, e2)
          if var_name == "mut" {
            let mut p3 = e2
            while p3 < m && is_ws(no_comments[p3].to_int()) {
              p3 = p3 + 1
            }
            if p3 < m && is_ident_start(no_comments[p3].to_int()) {
              let mut e3 = p3 + 1
              while e3 < m && is_ident_char(no_comments[e3].to_int()) {
                e3 = e3 + 1
              }
              var_name = substr(no_comments, p3, e3)
            }
          }
          if !var_name.is_empty() && var_name != "_" {
            let fc = var_name[0].to_int()
            if (fc >= 97 && fc <= 122) || fc == 95 {
              if renames.get(var_name) is None {
                renames[var_name] = "$v\{counter}"
                counter = counter + 1
              }
            }
          }
        }
      }
      pos = end
    } else {
      pos = pos + 1
    }
  }
  // 3. Replace bound local variable identifiers (not preceded by '.' or '@', not followed by ':')
  let out = StringBuilder(capacity=m)
  pos = 0
  while pos < m {
    let c = no_comments[pos].to_int()
    if is_ident_start(c) {
      let mut end = pos + 1
      while end < m && is_ident_char(no_comments[end].to_int()) {
        end = end + 1
      }
      let tok = substr(no_comments, pos, end)
      let prev_dot_or_at = pos > 0 &&
        (no_comments[pos - 1] == '.' || no_comments[pos - 1] == '@')
      let next_colon = end < m && no_comments[end] == ':'
      if !prev_dot_or_at && !next_colon {
        match renames.get(tok) {
          Some(alias_name) => out.write_string(alias_name)
          None => out.write_string(tok)
        }
      } else {
        out.write_string(tok)
      }
      pos = end
    } else {
      out.write_char(c.unsafe_to_char())
      pos = pos + 1
    }
  }
  collapse_ws(out.to_string())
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
/// Parse non-test `import { "mod/pkg" @alias, ... }` entries from `moon.pkg`.
pub fn parse_pkg_imports(
  pkg_dir : String,
  mod_name : String,
  mod_rel? : String = ".",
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
/// Parse `pkg.generated.mbti` signatures -> Map[name, (kind, visibility, signature_line)].
pub fn parse_mbti_signatures(
  mbti_path : String,
) -> Map[String, (String, String, String)] {
  let sigs : Map[String, (String, String, String)] = Map([])
  let text = match read_file_str(mbti_path) {
    Ok(s) => s
    Err(_) => return sigs
  }
  for raw_ln in split_lines(text) {
    let s = raw_ln.trim().to_owned()
    if s.is_empty() ||
      s.has_prefix("//") ||
      s.has_prefix("package ") ||
      s.has_prefix("import ") {
      continue
    }
    match parse_decl_line(s) {
      Some((raw_vis, raw_kind, name, _col)) => {
        let vis = normalize_visibility(raw_vis)
        let kind = normalize_kind(raw_kind, name)
        sigs[name] = (kind, vis, s)
      }
      None => ()
    }
  }
  sigs
}

///|
/// Parse `test ["name"] {` at start of a line -> `Some(test_name_or_empty, brace_offset)`.
pub fn parse_test_block_line(line : String) -> (String, Int)? {
  if !line.has_prefix("test") {
    return None
  }
  let n = line.length()
  if n <= 4 || (!is_ws(line[4].to_int()) && line[4] != '{') {
    return None
  }
  let mut i = 4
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
pub fn extract_mbt_definitions(
  root : String,
  pkg_key : String,
  pkg_leaf : String,
  pkg_dir : String,
  mbti_sigs : Map[String, (String, String, String)],
) -> (Array[ExtractedDef], Array[ExtractedTestSpec]) {
  let defs : Array[ExtractedDef] = []
  let tspecs : Array[ExtractedTestSpec] = []
  let seen_names : Map[String, Bool] = Map([])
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
    // Precompute line start byte/char offsets
    let line_offsets : Array[Int] = Array(capacity=lines.length())
    let mut cur_off = 0
    for ln in lines {
      line_offsets.push(cur_off)
      cur_off = cur_off + ln.length() + 1
      if cur_off <= src.length() && cur_off >= 2 && src[cur_off - 2] == '\r' {
        ()
      }
    }
    // Recompute exact line start offsets handling \r\n cleanly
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
          let mut idx = li - 1
          while idx >= 0 {
            let t = lines[idx].trim().to_owned()
            if t.has_prefix("///") || t.has_prefix("//") || t.has_prefix("#derive") {
              if t.has_prefix("//") {
                doc_lines.push(t)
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

          let brace_idx = str_find(src, "{", start=line_start)
          let next_nl = str_find(src, "\n", start=line_start)
          let header_slice = if brace_idx >= 0 {
            substr(src, line_start, brace_idx)
          } else if next_nl >= 0 {
            substr(src, line_start, next_nl)
          } else {
            substr(src, line_start, src.length())
          }
          let (body_src, end_line, sig_fallback) = if brace_idx >= 0 &&
            !header_slice.contains("\n///|") {
            let (end_idx, b) = extract_brace_block(src, brace_idx)
            let el = count_newlines_before(src, end_idx) + 1
            (b, el, collapse_ws(header_slice))
          } else {
            let b = if next_nl >= 0 {
              substr(src, line_start, next_nl)
            } else {
              substr(src, line_start, src.length())
            }
            (b, line_no, b.trim().to_owned())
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
          let if_digest = "if:sha256:" +
            sha256_str_hex("\{pkg_key}|\{kind}|\{name}|\{vis}|\{sig_line}")
          let body_canon = canonicalize_body_text(body_src)
          let body_digest = "body:sha256:" +
            sha256_str_hex("\{pkg_key}|\{kind}|\{name}|\{body_canon}")
          seen_names[name] = true
          defs.push({
            logical_id: "def:\{pkg_key}/\{kind}/\{name}",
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
          let if_digest = "if:sha256:" +
            sha256_str_hex("\{pkg_key}|\{kind}|\{name}|\{vis}|\{sig_line}")
          let body_digest = "body:sha256:" +
            sha256_str_hex("\{pkg_key}|\{kind}|\{name}|mbti_only")
          defs.push({
            logical_id: "def:\{pkg_key}/\{kind}/\{name}",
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

///|
fn extract_qualified_calls(body : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let n = body.length()
  let mut i = 0
  while i < n {
    if body[i] == '@' && i + 1 < n && is_ident_start(body[i + 1].to_int()) {
      let mut j = i + 2
      while j < n && is_ident_char(body[j].to_int()) {
        j = j + 1
      }
      if j + 1 < n && body[j] == '.' && is_ident_start(body[j + 1].to_int()) {
        let alias_name = substr(body, i + 1, j)
        let mut k = j + 2
        while k < n && is_ident_char(body[k].to_int()) {
          k = k + 1
        }
        let callee = substr(body, j + 1, k)
        out.push((alias_name, callee))
        i = k
        continue
      }
      i = j
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn extract_local_calls(body : String) -> Array[String] {
  let out : Array[String] = []
  let n = body.length()
  let mut i = 0
  while i < n {
    let c = body[i].to_int()
    if (c >= 97 && c <= 122) || c == 95 {
      let prev_ok = i == 0 || !is_ident_char(body[i - 1].to_int())
      let mut j = i + 1
      while j < n && is_ident_char(body[j].to_int()) {
        j = j + 1
      }
      if prev_ok {
        let mut k = j
        while k < n && is_ws(body[k].to_int()) {
          k = k + 1
        }
        if k < n && body[k] == '(' {
          out.push(substr(body, i, j))
        }
      }
      i = j
    } else {
      i = i + 1
    }
  }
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
fn test_spec_to_json(t : ExtractedTestSpec) -> Json {
  jobj([
    ("kind", jstr(t.kind)),
    ("name", jstr(t.name)),
    ("package", jstr(t.package_key)),
    ("pkg_leaf", jstr(t.pkg_leaf)),
    ("file", jstr(t.file)),
    ("line", jint(t.line)),
    ("body", jstr(t.body)),
  ])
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
      let info_args : Array[String] = ["info"]
      if path_exists_any(path_join(mod_abs, ".mooncakes")) {
        info_args.push("--frozen")
      }
      info_args.push("--target-dir")
      info_args.push("/work/build")
      let chdir_sub = if mod_rel == "." { None } else { Some(mod_rel) }
      let run = run_moon_in_bwrap_checked(
        src_root,
        info_args,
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
        let info_args : Array[String] = ["info", "--frozen", "--target-dir", "/work/build"]
        let _ = run_moon_in_bwrap_checked(
          src_root,
          info_args,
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

  let pkg_defs : Map[String, Array[ExtractedDef]] = Map([])
  let pkg_imports : Map[String, Array[(String, String)]] = Map([])
  let pkg_tests : Map[String, Array[ExtractedTestSpec]] = Map([])
  let all_defs_by_pkg_name : Map[String, ExtractedDef] = Map([])
  let leaf_to_pkg_key : Map[String, String] = Map([])
  let sorted_pkg_keys : Array[String] = []

  for pair in all_pkgs {
    let (pkg, mod_rel) = pair
    leaf_to_pkg_key[pkg.pkg_leaf] = pkg.pkg_key
    let mbti_sigs = parse_mbti_signatures(
      path_join(pkg.pkg_dir, "pkg.generated.mbti"),
    )
    let (defs, tspecs) = extract_mbt_definitions(
      src_root,
      pkg.pkg_key,
      pkg.pkg_leaf,
      pkg.pkg_dir,
      mbti_sigs,
    )
    pkg_defs[pkg.pkg_key] = defs
    pkg_imports[pkg.pkg_key] = parse_pkg_imports(
      pkg.pkg_dir,
      pkg.mod_name,
      mod_rel~,
    )
    pkg_tests[pkg.pkg_key] = tspecs
    sorted_pkg_keys.push(pkg.pkg_key)
    for d in defs {
      all_defs_by_pkg_name["\{pkg.pkg_key}\u0000\{d.name}"] = d
    }
  }
  sort_strings_lex(sorted_pkg_keys)

  let pkg_if_digests : Map[String, String] = Map([])
  for pk in sorted_pkg_keys {
    let defs = pkg_defs.get(pk).unwrap_or([])
    let items : Array[String] = []
    for d in defs {
      items.push("\{d.logical_id}:\{d.interface_digest}")
    }
    sort_strings_lex(items)
    pkg_if_digests[pk] = "if:sha256:" + sha256_str_hex(join_strings(items, "|"))
  }

  let pkg_dir_by_key : Map[String, String] = Map([])
  for pair in all_pkgs {
    pkg_dir_by_key[pair.0.pkg_key] = pair.0.pkg_dir
  }

  let shards_by_pkg : Map[String, Json] = Map([])
  let pkg_shard_digests : Map[String, Json] = Map([])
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
    let dep_if_vals : Array[String] = []
    for imp in imports {
      alias_to_pkg[imp.1] = imp.0
      match pkg_if_digests.get(imp.0) {
        Some(dig) => {
          dep_if_map[imp.0] = jstr(dig)
          dep_if_vals.push(dig)
        }
        None => ()
      }
    }
    sort_strings_lex(dep_if_vals)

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
      let cl_core = jobj([
        ("if", jstr(d.interface_digest)),
        ("body", jstr(d.body_digest)),
        ("deps", jstr_arr(dep_if_vals)),
        ("tc", jstr(tc_digest)),
      ])
      let cl_digest = "cl:sha256:" + sha256_str_hex(canonical_json(cl_core))
      d.closure_digest = cl_digest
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
                      properties=Some(
                        jobj([
                          ("call_site_file", jstr(d.file)),
                          ("call_site_line", jint(d.start_line)),
                          ("is_direct", jbool(true)),
                        ]),
                      ),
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
                      properties=Some(
                        jobj([
                          ("call_site_file", jstr(d.file)),
                          ("call_site_line", jint(d.start_line)),
                          ("is_direct", jbool(true)),
                        ]),
                      ),
                    ),
                  ),
                )
              }
            }
          None => ()
        }
      }
      all_defs_out.push(def_to_json(d))
    }

    // ProofObligation / Specification entities
    for idx_t = 0; idx_t < tspecs.length(); idx_t = idx_t + 1 {
      let ts = tspecs[idx_t]
      all_tests_out.push(test_spec_to_json(ts))
      let spec_dig = "spec:sha256:" + sha256_str_hex("\{ts.file}|\{ts.body}")
      if ts.kind == "spec" {
        let sid = "spec:\{pk}:\{ts.name}:\{idx_t}"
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

  let snap_data = jobj([
    ("revision", jstr(rev)),
    ("toolchain_digest", jstr(tc_digest)),
    ("manifest", manifest),
    ("definitions", jarr(all_defs_out)),
    ("tests_and_specs", jarr(all_tests_out)),
    ("edges", jarr(all_edges_out)),
  ])
  let snap_path = path_join(adir, "fact_store/latest_\{safe_filename_id(rev)}.json")
  match write_json_atomic(snap_path, snap_data) {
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
  let adir = ensure_agentic_dir(repo)
  let rev = normalize_rev(repo, revision)
  let snap_path = path_join(adir, "fact_store/latest_\{safe_filename_id(rev)}.json")
  if !is_file_follow(snap_path) {
    match ensure_published(repo, revision=Some(rev), module_filter~) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  read_json_file(snap_path)
}

///|
/// Reconstruct `{revision, entities, edges}` from published shard files for `revision`.
pub fn load_revision_store_snapshot(
  repo : String,
  snap_meta : Json,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let rev = jget_str_or(snap_meta, "revision", "")
  let manifest = match jget(snap_meta, "manifest") {
    Some(m) => m
    None => return Err("snapshot missing manifest")
  }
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
    match read_json_file(sp) {
      Ok(shard) => {
        for ent in jget_arr(shard, "entities") {
          all_entities.push(ent)
        }
        for edge in jget_arr(shard, "edges") {
          all_edges.push(edge)
        }
      }
      Err(e) => return Err("missing shard \{sp}: \{e}")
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
  let snap = match load_or_publish_snapshot(repo, revision~, module_filter~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let name_q = ascii_lower(name_opt.unwrap_or("").trim().to_owned())
  let type_q = ascii_lower(type_opt.unwrap_or("").trim().to_owned())
  let pkg_q = ascii_lower(pkg_opt.unwrap_or("").trim().to_owned())
  let kind_q = ascii_lower(kind_opt.unwrap_or("").trim().to_owned())

  let matched : Array[(String, Json)] = []
  for d in jget_arr(snap, "definitions") {
    let pkg = jget_str_or(d, "package", "")
    let name = jget_str_or(d, "name", "")
    let lid = jget_str_or(d, "logical_id", "")
    let sig = jget_str_or(d, "signature", "")
    let kind = jget_str_or(d, "kind", "")
    let leaf = jget_str_or(d, "pkg_leaf", path_basename(pkg))
    let full_name = ascii_lower("\{pkg}.\{name}")
    let leaf_name = ascii_lower("\{leaf}.\{name}")
    if !name_q.is_empty() &&
      !ascii_lower(name).contains(name_q) &&
      !full_name.contains(name_q) &&
      !leaf_name.contains(name_q) &&
      !ascii_lower(lid).contains(name_q) {
      continue
    }
    if !type_q.is_empty() && !ascii_lower(sig).contains(type_q) {
      continue
    }
    if !pkg_q.is_empty() &&
      pkg_q != ascii_lower(pkg) &&
      pkg_q != ascii_lower(leaf) {
      continue
    }
    if !kind_q.is_empty() && ascii_lower(kind) != kind_q {
      continue
    }
    matched.push(
      (
        lid,
        jobj([
          ("logical_id", jstr(lid)),
          ("package", jstr(pkg)),
          ("kind", jstr(kind)),
          ("name", jstr(name)),
          ("visibility", jstr(jget_str_or(d, "visibility", "priv"))),
          ("signature", jstr(sig)),
          ("interface_digest", jstr(jget_str_or(d, "interface_digest", ""))),
          ("body_digest", jstr(jget_str_or(d, "body_digest", ""))),
          ("closure_digest", jstr(jget_str_or(d, "closure_digest", ""))),
          ("file", jstr(jget_str_or(d, "file", ""))),
          ("line", jint(jget_int(d, "start_line").unwrap_or(1))),
          ("provenance", jstr(jget_str_or(d, "provenance", "parser_extracted"))),
        ]),
      ),
    )
  }
  matched.sort_by((a, b) => lex_compare(a.0, b.0))
  let defs_arr : Array[Json] = []
  for item in matched {
    defs_arr.push(item.1)
  }
  Ok(
    jobj([
      ("revision", jstr(jget_str_or(snap, "revision", ""))),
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
    let parts = split_char(substr(raw_def, 4, raw_def.length()), '/')
    if parts.length() >= 3 {
      let pkg_hint = parts[parts.length() - 3]
      let name = parts[parts.length() - 1]
      let matches : Array[String] = []
      for d in defs {
        let pkg = jget_str_or(d, "package", "")
        let leaf = jget_str_or(d, "pkg_leaf", path_basename(pkg))
        if jget_str_or(d, "name", "") == name &&
          (pkg == pkg_hint || leaf == pkg_hint) {
          matches.push(jget_str_or(d, "logical_id", ""))
        }
      }
      if matches.length() == 1 {
        return matches[0]
      }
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
  let visited : Map[String, Bool] = Map([])
  visited[root_id] = true
  let mut frontier : Map[String, Bool] = Map([])
  frontier[root_id] = true
  let found_edges : Array[Json] = []

  let steps = if depth < 0 { 0 } else { depth }
  for _step = 0; _step < steps; _step = _step + 1 {
    let next_frontier : Map[String, Bool] = Map([])
    for e in rel_edges {
      let from_id = jget_str_or(e, "from_id", "")
      let to_id = jget_str_or(e, "to_id", "")
      if direction == "out" && frontier.get(from_id) is Some(true) {
        found_edges.push(e)
        if visited.get(to_id) is None {
          visited[to_id] = true
          next_frontier[to_id] = true
        }
      } else if direction == "in" && frontier.get(to_id) is Some(true) {
        found_edges.push(e)
        if visited.get(from_id) is None {
          visited[from_id] = true
          next_frontier[from_id] = true
        }
      }
    }
    frontier = next_frontier
    if frontier.is_empty() {
      break
    }
  }

  let ids : Array[String] = []
  visited.each((k, _v) => if k != root_id { ids.push(k) })
  sort_strings_lex(ids)
  let found_defs : Array[Json] = []
  for did in ids {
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
  let snap = match load_or_publish_snapshot(repo, revision~, module_filter~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let root = resolve_def_id(snap, raw_def_id)
  let direction = if mode == "deps" { "out" } else { "in" }
  let (defs, edges) = traverse_graph(snap, root, direction, depth)
  let rev = jget_str_or(snap, "revision", "")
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
