///| Pure MoonBit native repository orchestration for `hoskinson/agentic_edit`.
/// Directly invokes `@edit.*` in-process while driving real `moon ide`, `moon info`,
/// `moon check`, `moon test`, and `git` subprocesses via `proc_stub.c`.

///|
struct CmdCapture {
  rc : Int
  stdout : String
  stderr : String
}

///|
fn run_capture(
  argv : Array[String],
  cwd : String,
  extra_env? : Array[(String, String)] = [],
) -> CmdCapture {
  if !host_is_native() {
    return { rc: 127, stdout: "", stderr: "native target required" }
  }
  match host_mkdtemp("edit-cmd-") {
    None => { rc: 127, stdout: "", stderr: "failed to create temp dir" }
    Some(td) => {
      let out_p = td + "/stdout.txt"
      let err_p = td + "/stderr.txt"
      let rc = host_run_cmd(argv, cwd, extra_env, out_p, err_p)
      let stdout = @fs.read_file_to_string(out_p) catch { _ => "" }
      let stderr = @fs.read_file_to_string(err_p) catch { _ => "" }
      host_rm_rf(td)
      { rc, stdout, stderr }
    }
  }
}

///|
fn join_path(a : String, b : String) -> String {
  if a.length() == 0 {
    b
  } else if b.length() == 0 {
    a
  } else if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn dirname_posix(path : String) -> String {
  let chars = path.to_array()
  let mut last = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' {
      last = i
    }
  }
  if last <= 0 {
    if last == 0 {
      "/"
    } else {
      "."
    }
  } else {
    path[0:last].to_owned()
  }
}

///|
fn basename_posix(path : String) -> String {
  let chars = path.to_array()
  let mut last = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' {
      last = i
    }
  }
  if last < 0 {
    path
  } else {
    path[last + 1:].to_owned()
  }
}

///|
fn pkg_dir_for_relpath(rel_path : String) -> String {
  let d = dirname_posix(rel_path)
  if d == "." || d == "" || d == "/" {
    "root"
  } else {
    d
  }
}

///|
fn write_repo_file(repo : String, rel : String, content : String) -> Result[Unit, String] {
  let full = join_path(repo, rel)
  let parent = dirname_posix(full)
  if parent != "." && parent.length() > 0 {
    ignore(host_mkdir_p(parent))
  }
  @fs.write_string_to_file(full, content) catch {
    e => return Err("failed to write " + full + ": " + @debug.to_string(e))
  }
  Ok(())
}

///|
fn git_head_revision(repo : String) -> String {
  let cap = run_capture(["git", "-C", repo, "rev-parse", "HEAD"], repo)
  let trimmed = cap.stdout.trim().to_owned()
  if cap.rc == 0 && trimmed.length() > 0 {
    "rev:" + trimmed
  } else {
    "rev:working-tree"
  }
}

///|
fn is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn collapse_ws(text : String) -> String {
  let buf = StringBuilder()
  let mut in_ws = false
  let mut started = false
  for c in text {
    if is_ascii_ws(c) {
      if started {
        in_ws = true
      }
    } else {
      if in_ws {
        buf.write_char(' ')
        in_ws = false
      }
      buf.write_char(c)
      started = true
    }
  }
  buf.to_string()
}

///|
fn strip_comments_and_ws(text : String) -> String {
  let buf = StringBuilder()
  for line_view in text.split("\n") {
    let line = line_view.to_owned()
    let chars = line.to_array()
    let n = chars.length()
    let mut in_str = false
    let mut esc = false
    let mut cut = n
    for i = 0; i < n; i = i + 1 {
      let ch = chars[i]
      if esc {
        esc = false
        continue
      }
      if ch == '\\' && in_str {
        esc = true
        continue
      }
      if ch == '"' {
        in_str = !in_str
        continue
      }
      if !in_str && ch == '/' && i + 1 < n && chars[i + 1] == '/' {
        cut = i
        break
      }
    }
    for i = 0; i < cut; i = i + 1 {
      buf.write_char(chars[i])
    }
    buf.write_char('\n')
  }
  collapse_ws(buf.to_string())
}

///|
struct ExtractedFn {
  name : String
  header : String
  body : String
  line : Int
  col : Int
}

///|
fn offset_to_line_col(source : String, offset : Int) -> (Int, Int) {
  let chars = source.to_array()
  let lim = if offset < chars.length() { offset } else { chars.length() }
  let mut line = 1
  let mut col = 1
  for i = 0; i < lim; i = i + 1 {
    if chars[i] == '\n' {
      line = line + 1
      col = 1
    } else {
      col = col + 1
    }
  }
  (line, col)
}

///|
fn next_non_ws_tok(tokens : Array[@edit.LexToken], start : Int) -> Int {
  let mut i = start
  while i < tokens.length() {
    match tokens[i].kind {
      Whitespace | Comment => i = i + 1
      _ => return i
    }
  }
  -1
}

///|
fn prev_non_ws_tok(tokens : Array[@edit.LexToken], start : Int) -> Int {
  let mut i = start
  while i >= 0 {
    match tokens[i].kind {
      Whitespace | Comment => i = i - 1
      _ => return i
    }
  }
  -1
}

///|
fn slice_chars(chars : Array[Char], start : Int, end : Int) -> String {
  let buf = StringBuilder()
  let lo = if start < 0 { 0 } else { start }
  let hi = if end > chars.length() { chars.length() } else { end }
  for i = lo; i < hi; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn extract_functions_from_mbt(source : String) -> Array[ExtractedFn] {
  let tokens = @edit.lex_moonbit(source)
  let chars = source.to_array()
  let n = tokens.length()
  let out : Array[ExtractedFn] = []
  let mut brace_depth = 0
  let mut i = 0
  while i < n {
    let tok = tokens[i]
    if tok.kind == @edit.LexKind::Symbol {
      if tok.text == "{" {
        brace_depth = brace_depth + 1
      } else if tok.text == "}" && brace_depth > 0 {
        brace_depth = brace_depth - 1
      }
      i = i + 1
      continue
    }
    if brace_depth == 0 && tok.kind == @edit.LexKind::Ident && tok.text == "fn" {
      // Walk backward to include pub/pub(...)/priv/async modifiers
      let mut decl_idx = i
      let mut back = prev_non_ws_tok(tokens, i - 1)
      while back >= 0 {
        let bt = tokens[back]
        if bt.kind == @edit.LexKind::Ident &&
          (bt.text == "pub" || bt.text == "priv" || bt.text == "async") {
          decl_idx = back
          back = prev_non_ws_tok(tokens, back - 1)
        } else if bt.kind == @edit.LexKind::Symbol && bt.text == ")" {
          let mut k = back - 1
          while k >= 0 &&
            !(tokens[k].kind == @edit.LexKind::Symbol && tokens[k].text == "(") {
            k = k - 1
          }
          let before_lp = prev_non_ws_tok(tokens, k - 1)
          if before_lp >= 0 &&
            tokens[before_lp].kind == @edit.LexKind::Ident &&
            tokens[before_lp].text == "pub" {
            decl_idx = before_lp
            back = prev_non_ws_tok(tokens, before_lp - 1)
          } else {
            break
          }
        } else {
          break
        }
      }

      // Skip optional generic list `[T, U]`
      let mut j = next_non_ws_tok(tokens, i + 1)
      if j >= 0 && tokens[j].kind == @edit.LexKind::Symbol && tokens[j].text == "[" {
        let mut gdepth = 1
        j = j + 1
        while j < n && gdepth > 0 {
          if tokens[j].kind == @edit.LexKind::Symbol && tokens[j].text == "[" {
            gdepth = gdepth + 1
          } else if tokens[j].kind == @edit.LexKind::Symbol && tokens[j].text == "]" {
            gdepth = gdepth - 1
          }
          j = j + 1
        }
        j = next_non_ws_tok(tokens, j)
      }

      if j >= 0 && tokens[j].kind == @edit.LexKind::Ident {
        let name_start = tokens[j].start
        let mut fn_name = tokens[j].text
        let mut after_name = next_non_ws_tok(tokens, j + 1)
        if after_name >= 0 &&
          after_name + 1 < n &&
          tokens[after_name].kind == @edit.LexKind::Symbol &&
          tokens[after_name].text == ":" &&
          tokens[after_name + 1].kind == @edit.LexKind::Symbol &&
          tokens[after_name + 1].text == ":" {
          let m_idx = next_non_ws_tok(tokens, after_name + 2)
          if m_idx >= 0 && tokens[m_idx].kind == @edit.LexKind::Ident {
            fn_name = fn_name + "::" + tokens[m_idx].text
            after_name = next_non_ws_tok(tokens, m_idx + 1)
          }
        }
        if after_name >= 0 &&
          tokens[after_name].kind == @edit.LexKind::Symbol &&
          tokens[after_name].text == "(" {
          // Find opening brace `{` of function body
          let mut pdepth = 0
          let mut k = after_name
          let mut open_idx = -1
          while k < n {
            if tokens[k].kind == @edit.LexKind::Symbol {
              if tokens[k].text == "(" || tokens[k].text == "[" {
                pdepth = pdepth + 1
              } else if tokens[k].text == ")" || tokens[k].text == "]" {
                if pdepth > 0 {
                  pdepth = pdepth - 1
                }
              } else if tokens[k].text == "{" && pdepth == 0 {
                open_idx = k
                break
              }
            }
            k = k + 1
          }
          if open_idx >= 0 {
            let mut bdepth = 1
            let mut m = open_idx + 1
            let mut close_idx = -1
            while m < n && bdepth > 0 {
              if tokens[m].kind == @edit.LexKind::Symbol {
                if tokens[m].text == "{" {
                  bdepth = bdepth + 1
                } else if tokens[m].text == "}" {
                  bdepth = bdepth - 1
                  if bdepth == 0 {
                    close_idx = m
                    break
                  }
                }
              }
              m = m + 1
            }
            if close_idx >= 0 {
              let decl_start = tokens[decl_idx].start
              let open_pos = tokens[open_idx].start
              let close_pos = tokens[close_idx].start
              let header = collapse_ws(slice_chars(chars, decl_start, open_pos))
              let body = slice_chars(chars, open_pos + 1, close_pos)
              let (line, col) = offset_to_line_col(source, name_start)
              out.push({ name: fn_name, header, body, line, col })
              i = close_idx + 1
              continue
            }
          }
        }
      }
    }
    i = i + 1
  }
  out
}

///|
fn is_ident_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_'
}

///|
fn parse_mbti_fn_name(line : String) -> String? {
  let s = line.trim().to_owned()
  if !s.has_prefix("pub ") {
    return None
  }
  let mut rest = s[4:].trim().to_owned()
  if rest.has_prefix("async ") {
    rest = rest[6:].trim().to_owned()
  }
  if !rest.has_prefix("fn ") {
    return None
  }
  rest = rest[3:].trim().to_owned()
  // Skip optional `[T]`
  if rest.has_prefix("[") {
    let chars = rest.to_array()
    let mut depth = 0
    let mut pos = 0
    while pos < chars.length() {
      if chars[pos] == '[' {
        depth = depth + 1
      } else if chars[pos] == ']' {
        depth = depth - 1
        if depth == 0 {
          pos = pos + 1
          break
        }
      }
      pos = pos + 1
    }
    rest = slice_chars(chars, pos, chars.length()).trim().to_owned()
  }
  let chars = rest.to_array()
  let mut pos = 0
  while pos < chars.length() && is_ident_char(chars[pos]) {
    pos = pos + 1
  }
  if pos == 0 {
    return None
  }
  if pos + 2 < chars.length() && chars[pos] == ':' && chars[pos + 1] == ':' {
    let mut pos2 = pos + 2
    while pos2 < chars.length() && is_ident_char(chars[pos2]) {
      pos2 = pos2 + 1
    }
    if pos2 > pos + 2 {
      pos = pos2
    }
  }
  Some(slice_chars(chars, 0, pos))
}

///|
fn read_mbti_signatures(repo : String) -> Map[String, String] {
  let sigs : Map[String, String] = Map([])
  for rel in host_walk_files(repo) {
    if !rel.has_suffix(".mbti") {
      continue
    }
    let pkg = pkg_dir_for_relpath(rel)
    let text = @fs.read_file_to_string(join_path(repo, rel)) catch { _ => "" }
    for line_view in text.split("\n") {
      let s = line_view.trim().to_owned()
      match parse_mbti_fn_name(s) {
        Some(name) => sigs[pkg + "\u0000" + name] = s
        None => ()
      }
    }
  }
  sigs
}

///|
fn parse_moon_pkg_imports(repo : String, pkg : String) -> Array[(String, String)] {
  let manifest = if pkg == "root" {
    join_path(repo, "moon.pkg")
  } else {
    join_path(join_path(repo, pkg), "moon.pkg")
  }
  if !host_is_file(manifest) {
    return []
  }
  let text = @fs.read_file_to_string(manifest) catch { _ => return [] }
  let imports : Array[(String, String)] = []
  let mut in_import = false
  for raw_view in text.split("\n") {
    let s = raw_view.trim().to_owned()
    if s.has_prefix("import") && s.contains("{") {
      in_import = true
      continue
    }
    if in_import {
      if s.has_prefix("}") {
        in_import = false
        continue
      }
      if s.has_prefix("\"") {
        let chars = s.to_array()
        let mut q2 = 1
        while q2 < chars.length() && chars[q2] != '"' {
          q2 = q2 + 1
        }
        if q2 < chars.length() {
          let imp_path = slice_chars(chars, 1, q2)
          let rest = slice_chars(chars, q2 + 1, chars.length()).trim().to_owned()
          let alias_name = if rest.has_prefix("@") {
            let rchars = rest.to_array()
            let mut end_a = 1
            while end_a < rchars.length() &&
              (is_ident_char(rchars[end_a]) || rchars[end_a] == '/') {
              end_a = end_a + 1
            }
            slice_chars(rchars, 1, end_a)
          } else {
            @edit.short_pkg_name(imp_path)
          }
          imports.push((imp_path, alias_name))
        }
      }
    }
  }
  imports
}

///|
fn pkg_imports_target(repo : String, caller_pkg : String, target_pkg : String) -> Bool {
  if caller_pkg == target_pkg {
    return true
  }
  for pair in parse_moon_pkg_imports(repo, caller_pkg) {
    let imp_path = pair.0
    if imp_path == target_pkg || imp_path.has_suffix("/" + target_pkg) {
      return true
    }
  }
  false
}

///|
fn parse_logical_def_id(logical : String) -> (String, String, String)? {
  if !logical.has_prefix("def:") {
    return None
  }
  let rest = logical[4:].to_owned()
  let parts : Array[String] = []
  for p in rest.split("/") {
    parts.push(p.to_owned())
  }
  if parts.length() < 3 {
    return None
  }
  let name = parts[parts.length() - 1]
  let kind = parts[parts.length() - 2]
  let pkg_buf = StringBuilder()
  for i = 0; i < parts.length() - 2; i = i + 1 {
    if i > 0 {
      pkg_buf.write_char('/')
    }
    pkg_buf.write_string(parts[i])
  }
  Some((pkg_buf.to_string(), kind, name))
}

///|
fn pkg_matches_target(file_pkg : String, target_pkg : String) -> Bool {
  if target_pkg.length() == 0 {
    return true
  }
  if file_pkg == target_pkg {
    return true
  }
  if file_pkg == "packages/" + target_pkg {
    return true
  }
  false
}

///|
fn split_first_dot(s : String) -> (String, String)? {
  let chars = s.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '.' {
      return Some((slice_chars(chars, 0, i), slice_chars(chars, i + 1, chars.length())))
    }
  }
  None
}

///|
fn parse_int_prefix(s : String) -> (Int, Int)? {
  let chars = s.to_array()
  let mut i = 0
  let mut acc = 0
  while i < chars.length() && chars[i] >= '0' && chars[i] <= '9' {
    acc = acc * 10 + (chars[i].to_int() - '0'.to_int())
    i = i + 1
  }
  if i == 0 {
    None
  } else {
    Some((acc, i))
  }
}

///|
fn parse_range_start(rng : String) -> (Int, Int)? {
  match parse_int_prefix(rng) {
    None => None
    Some((line, i)) => {
      let chars = rng.to_array()
      if i >= chars.length() || chars[i] != ':' {
        return None
      }
      let rest = slice_chars(chars, i + 1, chars.length())
      match parse_int_prefix(rest) {
        None => None
        Some((col, _)) => Some((line, col))
      }
    }
  }
}

///|
fn relpath_under_root(raw_path : String, repo_real : String) -> String? {
  let resolved = if raw_path.has_prefix("/") {
    match host_realpath(raw_path) {
      Some(r) => r
      None => raw_path
    }
  } else {
    let joined = join_path(repo_real, raw_path)
    match host_realpath(joined) {
      Some(r) => r
      None => joined
    }
  }
  let prefix = if repo_real.has_suffix("/") { repo_real } else { repo_real + "/" }
  if resolved.has_prefix(prefix) {
    Some(resolved[prefix.length():].to_owned())
  } else {
    None
  }
}

///|
fn find_word_col_1based(line : String, word : String) -> Int? {
  let lchars = line.to_array()
  let wchars = word.to_array()
  let n = lchars.length()
  let m = wchars.length()
  if m == 0 || m > n {
    return None
  }
  for i = 0; i + m <= n; i = i + 1 {
    let mut ok = true
    for j = 0; j < m; j = j + 1 {
      if lchars[i + j] != wchars[j] {
        ok = false
        break
      }
    }
    if ok {
      let left_ok = i == 0 || !is_ident_char(lchars[i - 1])
      let right_ok = i + m == n || !is_ident_char(lchars[i + m])
      if left_ok && right_ok {
        return Some(i + 1)
      }
    }
  }
  None
}

///|
fn symbol_handle_from_string(sym_str : String) -> Result[@edit.SymbolHandle, String] {
  match parse_logical_def_id(sym_str) {
    Some((p_pkg, p_kind, p_name)) =>
      Ok({
        logical: sym_str,
        pkg: p_pkg,
        name: p_name,
        kind: p_kind,
        file: "",
        loc: None,
        expected_digest: None,
      })
    None =>
      if sym_str.has_prefix("@") {
        let trimmed = sym_str[1:].to_owned()
        match split_first_dot(trimmed) {
          Some((q, rest)) =>
            Ok({
              logical: "def:" + q + "/fn/" + rest,
              pkg: q,
              name: rest,
              kind: "fn",
              file: "",
              loc: None,
              expected_digest: None,
            })
          None =>
            Err(
              "unqualified bare symbol '" +
              sym_str +
              "' refused: supply canonical def:<pkg>/<kind>/<name> or @pkg.symbol",
            )
        }
      } else {
        match split_first_dot(sym_str) {
          Some((q, rest)) =>
            Ok({
              logical: "def:" + q + "/fn/" + rest,
              pkg: q,
              name: rest,
              kind: "fn",
              file: "",
              loc: None,
              expected_digest: None,
            })
          None =>
            Err(
              "unqualified bare symbol '" +
              sym_str +
              "' refused: supply canonical def:<pkg>/<kind>/<name> or @pkg.symbol",
            )
        }
      }
  }
}

///|
fn resolve_symbol_in_repo(
  repo : String,
  sym : @edit.SymbolHandle,
) -> Result[@edit.SymbolHandle, String] {
  let logical = sym.logical
  let raw_name = sym.name
  let declared_pkg = sym.pkg
  let file_hint = sym.file

  let mut bare_name = raw_name
  let mut name_qual = ""
  if raw_name.has_prefix("@") {
    match split_first_dot(raw_name[1:].to_owned()) {
      Some((q, r)) => {
        name_qual = q
        bare_name = r
      }
      None => ()
    }
  } else {
    match split_first_dot(raw_name) {
      Some((q, r)) => {
        name_qual = q
        bare_name = r
      }
      None => ()
    }
  }

  let parsed_lid = if logical.length() > 0 {
    parse_logical_def_id(logical)
  } else {
    None
  }
  let mut target_pkg = if declared_pkg.length() > 0 {
    declared_pkg
  } else {
    match parsed_lid {
      Some((p, _, _)) => p
      None => name_qual
    }
  }
  if bare_name.length() == 0 {
    match parsed_lid {
      Some((_, _, n)) => bare_name = n
      None => ()
    }
  }

  if name_qual.length() > 0 &&
    target_pkg.length() > 0 &&
    name_qual != target_pkg &&
    name_qual != @edit.short_pkg_name(target_pkg) {
    return Err(
      "package qualifier mismatch: symbol '" +
      raw_name +
      "' conflicts with target pkg '" +
      target_pkg +
      "'",
    )
  }
  match parsed_lid {
    Some((lid_pkg, _, _)) =>
      if target_pkg.length() > 0 &&
        lid_pkg != target_pkg &&
        lid_pkg != @edit.short_pkg_name(target_pkg) &&
        target_pkg != "packages/" + lid_pkg {
        return Err(
          "logical ID '" +
          logical +
          "' conflicts with target pkg '" +
          target_pkg +
          "'",
        )
      }
    None => ()
  }
  if file_hint.length() > 0 {
    let hint_pkg = pkg_dir_for_relpath(file_hint)
    if target_pkg.length() > 0 && !pkg_matches_target(hint_pkg, target_pkg) {
      return Err(
        "file '" +
        file_hint +
        "' (pkg '" +
        hint_pkg +
        "') does not belong to target pkg '" +
        target_pkg +
        "'",
      )
    }
    target_pkg = hint_pkg
  }
  if bare_name.length() == 0 {
    return Err("cannot resolve empty symbol name")
  }

  let repo_real = match host_realpath(repo) {
    Some(r) => r
    None => repo
  }
  let mut matches : Array[(String, Int, Int)] = []

  // Step 1: compiler-resolved lookup via `moon ide workspace-symbols <bare_name> --json`
  let ws = run_capture(
    ["moon", "ide", "workspace-symbols", bare_name, "--json"],
    repo,
  )
  let ws_out = ws.stdout.trim().to_owned()
  if ws.rc == 0 && ws_out.length() > 0 {
    let parsed_opt : Json? = try Some(@json.parse(ws_out)) catch { _ => None }
    match parsed_opt {
      Some(Array(items)) =>
        for item in items {
          match item {
            Object(obj) => {
              let item_name = match obj.get("name") {
                Some(String(s)) => s
                _ => ""
              }
              if item_name != bare_name {
                continue
              }
              match obj.get("location") {
                Some(Object(loc_obj)) => {
                  let raw_p = match loc_obj.get("path") {
                    Some(String(s)) => s
                    _ => ""
                  }
                  let rng = match loc_obj.get("range") {
                    Some(String(s)) => s
                    _ => ""
                  }
                  if raw_p.length() == 0 {
                    continue
                  }
                  let rel_p = match relpath_under_root(raw_p, repo_real) {
                    Some(r) => r
                    None => continue
                  }
                  let item_pkg = pkg_dir_for_relpath(rel_p)
                  if file_hint.length() > 0 && rel_p != file_hint {
                    continue
                  }
                  if target_pkg.length() > 0 && !pkg_matches_target(item_pkg, target_pkg) {
                    continue
                  }
                  match parse_range_start(rng) {
                    Some((ln, cl)) => matches.push((rel_p, ln, cl))
                    None => ()
                  }
                }
                _ => ()
              }
            }
            _ => ()
          }
        }
      _ => ()
    }
  }

  // Refine to exact package match if both exact and `packages/<short>` matched
  let exact : Array[(String, Int, Int)] = []
  for m in matches {
    if pkg_dir_for_relpath(m.0) == target_pkg {
      exact.push(m)
    }
  }
  if exact.length() > 0 {
    matches = exact
  }

  // Step 2: Explicit loc inside target_pkg
  if matches.length() == 0 {
    match sym.loc {
      Some(l) =>
        if l.file.length() > 0 &&
          l.line > 0 &&
          l.col > 0 &&
          (target_pkg.length() == 0 ||
            pkg_matches_target(pkg_dir_for_relpath(l.file), target_pkg)) {
          matches.push((l.file, l.line, l.col))
        }
      None => ()
    }
  }

  // Step 3: Scoped file declaration lookup inside target_pkg ONLY
  if matches.length() == 0 {
    let candidates = if file_hint.length() > 0 &&
      host_is_file(join_path(repo, file_hint)) {
      [file_hint]
    } else {
      host_walk_files(repo)
    }
    for rel_p in candidates {
      if !rel_p.has_suffix(".mbt") ||
        rel_p.has_suffix("_test.mbt") ||
        rel_p.has_suffix("_wbtest.mbt") {
        continue
      }
      let p_pkg = pkg_dir_for_relpath(rel_p)
      if target_pkg.length() > 0 && !pkg_matches_target(p_pkg, target_pkg) {
        continue
      }
      let src = @fs.read_file_to_string(join_path(repo, rel_p)) catch { _ => "" }
      for ef in extract_functions_from_mbt(src) {
        if ef.name == bare_name {
          matches.push((rel_p, ef.line, ef.col))
        }
      }
    }
  }

  // Deduplicate
  let unique : Array[(String, Int, Int)] = []
  for m in matches {
    let mut exists = false
    for u in unique {
      if u.0 == m.0 && u.1 == m.1 && u.2 == m.2 {
        exists = true
        break
      }
    }
    if !exists {
      unique.push(m)
    }
  }

  if unique.length() == 0 {
    return Err(
      "compiler resolution failed: symbol '" +
      bare_name +
      "' not found in target package '" +
      target_pkg +
      "'",
    )
  }
  if unique.length() > 1 {
    return Err(
      "ambiguous symbol '" +
      bare_name +
      "' in package '" +
      target_pkg +
      "' (" +
      unique.length().to_string() +
      " matches)",
    )
  }

  let (def_file, def_line, init_col) = unique[0]
  let mut def_col = init_col
  let resolved_pkg = pkg_dir_for_relpath(def_file)
  let src_text = @fs.read_file_to_string(join_path(repo, def_file)) catch { _ => "" }
  let lines : Array[String] = []
  for lv in src_text.split("\n") {
    lines.push(lv.to_owned())
  }
  if def_line >= 1 && def_line <= lines.length() {
    match find_word_col_1based(lines[def_line - 1], bare_name) {
      Some(c) => def_col = c
      None => ()
    }
  }
  Ok({
    logical: if logical.length() > 0 {
      logical
    } else {
      "def:" + resolved_pkg + "/fn/" + bare_name
    },
    pkg: resolved_pkg,
    name: bare_name,
    kind: if sym.kind.length() > 0 { sym.kind } else { "fn" },
    file: def_file,
    loc: Some({ file: def_file, line: def_line, col: def_col }),
    expected_digest: sym.expected_digest,
  })
}

///|
fn build_workspace_snapshot(
  repo : String,
  logical_map? : Map[String, String] = Map([]),
  run_moon_info? : Bool = true,
) -> @edit.WorkspaceSnapshot {
  let mut mbti_sigs : Map[String, String] = Map([])
  if run_moon_info && host_is_file(join_path(repo, "moon.mod")) {
    let info = run_capture(["moon", "info"], repo)
    if info.rc == 0 {
      mbti_sigs = read_mbti_signatures(repo)
    }
  }
  let files : Map[String, String] = Map([])
  let defs : Map[String, @edit.DefState] = Map([])

  for rel in host_walk_files(repo) {
    let base = basename_posix(rel)
    let want = rel.has_suffix(".mbt") ||
      rel.has_suffix(".mbti") ||
      rel.has_suffix(".md") ||
      base == "moon.mod" ||
      base == "moon.pkg" ||
      base == "moon.work"
    if !want {
      continue
    }
    let text = @fs.read_file_to_string(join_path(repo, rel)) catch { _ => continue }
    files[rel] = text
    if rel.has_suffix(".mbt") &&
      !rel.has_suffix("_test.mbt") &&
      !rel.has_suffix("_wbtest.mbt") {
      let pkg = pkg_dir_for_relpath(rel)
      let short_pkg = @edit.short_pkg_name(pkg)
      for ef in extract_functions_from_mbt(text) {
        let logical = match logical_map.get(pkg + "\u0000" + ef.name) {
          Some(l) => l
          None =>
            match logical_map.get(short_pkg + "\u0000" + ef.name) {
              Some(l) => l
              None => "def:" + pkg + "/fn/" + ef.name
            }
        }
        if defs.contains(logical) {
          continue
        }
        let if_sig = match mbti_sigs.get(pkg + "\u0000" + ef.name) {
          Some(s) => s
          None => ef.header
        }
        defs[logical] = {
          logical,
          pkg,
          name: ef.name,
          file: rel,
          interface_digest: "if:sha256:" + @edit.sha256_utf8_hex(if_sig),
          body_digest: "body:sha256:" +
          @edit.sha256_utf8_hex(strip_comments_and_ws(ef.body)),
          deleted: false,
        }
      }
    }
  }
  { revision: git_head_revision(repo), defs, files }
}

///|
struct MoonIdeRenameReport {
  command : Array[String]
  resolved_symbol : @edit.SymbolHandle
  parsed_files : Array[@edit.MoonIdeFilePatch]
  summary : String
}

///|
fn MoonIdeRenameReport::to_json(self : MoonIdeRenameReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["command"] = Json::array(self.command.map(Json::string))
  obj["resolved_symbol"] = self.resolved_symbol.to_json()
  let pf : Array[Json] = []
  for fp in self.parsed_files {
    let fo : Map[String, Json] = Map([])
    fo["path"] = Json::string(fp.path)
    fo["removed_count"] = Json::number(fp.removed_count.to_double())
    fo["added_count"] = Json::number(fp.added_count.to_double())
    pf.push(Json::object(fo))
  }
  obj["parsed_files"] = Json::array(pf)
  obj["summary"] = Json::string(self.summary)
  Json::object(obj)
}

///|
fn apply_rename_via_moon_ide(
  repo : String,
  sym : @edit.SymbolHandle,
  new_name : String,
) -> Result[MoonIdeRenameReport, String] {
  let resolved = match resolve_symbol_in_repo(repo, sym) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let loc = match resolved.loc {
    Some(l) => l
    None => return Err("resolved symbol missing loc")
  }
  let loc_str = loc.file + ":" + loc.line.to_string() + ":" + loc.col.to_string()
  let cmd_base = ["moon", "ide", "rename", resolved.name, new_name, "--loc", loc_str]
  let preview = run_capture(cmd_base, repo)
  if preview.rc != 0 {
    return Err(
      "moon ide rename preview failed: " + preview.stdout + "\n" + preview.stderr,
    )
  }
  let parsed = match @edit.parse_moon_ide_patch(preview.stdout) {
    Ok(p) => p
    Err(e) => return Err("moon ide rename patch parse failed: " + e.message)
  }
  let repo_real = match host_realpath(repo) {
    Some(r) => r
    None => repo
  }
  // Pre-apply scope audit: refuse any edit outside repo or unrelated package
  for f_entry in parsed {
    let touched_rel = match relpath_under_root(f_entry.path, repo_real) {
      Some(r) => r
      None =>
        return Err(
          "scope violation: rename patch path '" +
          f_entry.path +
          "' escapes repository root",
        )
    }
    let touched_pkg = pkg_dir_for_relpath(touched_rel)
    if !pkg_imports_target(repo, touched_pkg, resolved.pkg) {
      return Err(
        "scope violation: rename of '" +
        resolved.logical +
        "' attempted to modify unrelated package '" +
        touched_pkg +
        "' (" +
        touched_rel +
        ")",
      )
    }
  }
  let cmd_apply = [
    "moon", "ide", "rename", resolved.name, new_name, "--loc", loc_str, "--apply",
  ]
  let applied = run_capture(cmd_apply, repo)
  if applied.rc != 0 {
    return Err(
      "moon ide rename --apply failed: " + applied.stdout + "\n" + applied.stderr,
    )
  }
  Ok({
    command: cmd_apply,
    resolved_symbol: resolved,
    parsed_files: parsed,
    summary: applied.stdout.trim().to_owned(),
  })
}

///|
struct VerifyReport {
  check_ok : Bool
  test_ok : Bool
  ok : Bool
  check_output : String
  test_output : String
}

///|
fn VerifyReport::to_json(self : VerifyReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["check_ok"] = Json::boolean(self.check_ok)
  obj["test_ok"] = Json::boolean(self.test_ok)
  obj["ok"] = Json::boolean(self.ok)
  obj["check_output"] = Json::string(self.check_output)
  obj["test_output"] = Json::string(self.test_output)
  Json::object(obj)
}

///|
fn verify_moon_workspace(repo : String) -> VerifyReport {
  let chk = run_capture(["moon", "check"], repo)
  let tst = run_capture(["moon", "test"], repo)
  {
    check_ok: chk.rc == 0,
    test_ok: tst.rc == 0,
    ok: chk.rc == 0 && tst.rc == 0,
    check_output: (chk.stdout + "\n" + chk.stderr).trim().to_owned(),
    test_output: (tst.stdout + "\n" + tst.stderr).trim().to_owned(),
  }
}

///|
struct RepoApplyResult {
  status : String
  error : String?
  candidate_id : String
  fallback_ratio : Double
  requires_full_revalidation : Bool
  modified_paths : Array[String]
  rename_affected_defs : Array[String]
  moon_ide_renames : Array[MoonIdeRenameReport]
  verification : VerifyReport?
}

///|
fn RepoApplyResult::to_json(self : RepoApplyResult) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["status"] = Json::string(self.status)
  match self.error {
    Some(e) => obj["error"] = Json::string(e)
    None => ()
  }
  obj["candidate_id"] = Json::string(self.candidate_id)
  obj["fallback_ratio"] = Json::number(self.fallback_ratio)
  obj["requires_full_revalidation"] = Json::boolean(
    self.requires_full_revalidation,
  )
  obj["modified_paths"] = Json::array(self.modified_paths.map(Json::string))
  obj["rename_affected_defs"] = Json::array(
    self.rename_affected_defs.map(Json::string),
  )
  obj["moon_ide_renames"] = Json::array(
    self.moon_ide_renames.map(fn(r) { r.to_json() }),
  )
  match self.verification {
    Some(v) => obj["verification"] = v.to_json()
    None => ()
  }
  Json::object(obj)
}

///|
fn push_unique_str(arr : Array[String], s : String) -> Unit {
  for x in arr {
    if x == s {
      return
    }
  }
  arr.push(s)
}

///|
fn apply_plan_to_repo(
  repo : String,
  plan : @edit.EditPlan,
  use_moon_ide_rename? : Bool = true,
  verify? : Bool = false,
) -> RepoApplyResult {
  let moon_ide_reports : Array[MoonIdeRenameReport] = []
  let remaining_ops : Array[@edit.EditOp] = []
  let rename_affected_defs : Array[String] = []

  let mut has_renames = false
  for op in plan.operations {
    match op {
      Rename(_, _) => has_renames = true
      _ => ()
    }
  }
  let pre_rename_bodies : Map[String, String] = Map([])
  if has_renames {
    let pre_snap = build_workspace_snapshot(repo, run_moon_info=false)
    for kv in pre_snap.defs {
      pre_rename_bodies[kv.0] = kv.1.body_digest
    }
  }

  for op in plan.operations {
    match op {
      Rename(sym, new_name) if use_moon_ide_rename =>
        match apply_rename_via_moon_ide(repo, sym, new_name) {
          Ok(rep) => moon_ide_reports.push(rep)
          Err(msg) =>
            return {
              status: "error",
              error: Some(msg),
              candidate_id: "",
              fallback_ratio: plan.fallback_ratio(),
              requires_full_revalidation: plan.requires_full_revalidation(),
              modified_paths: [],
              rename_affected_defs: [],
              moon_ide_renames: moon_ide_reports,
              verification: None,
            }
        }
      _ => remaining_ops.push(op)
    }
  }

  if has_renames {
    let post_snap = build_workspace_snapshot(repo, run_moon_info=false)
    for kv in post_snap.defs {
      match pre_rename_bodies.get(kv.0) {
        Some(prev) =>
          if prev != kv.1.body_digest {
            push_unique_str(rename_affected_defs, kv.0)
          }
        None => ()
      }
    }
  }

  let modified_paths : Array[String] = []
  for rep in moon_ide_reports {
    for fp in rep.parsed_files {
      push_unique_str(modified_paths, fp.path)
    }
  }

  if remaining_ops.length() > 0 {
    let sub_plan : @edit.EditPlan = {
      base: plan.base,
      operations: remaining_ops,
      read_set: plan.read_set,
    }
    let snap = build_workspace_snapshot(repo, run_moon_info=false)
    match @edit.apply_plan_to_files(sub_plan, snap.files) {
      Err(e) =>
        return {
          status: "error",
          error: Some(e.code + ": " + e.message),
          candidate_id: "",
          fallback_ratio: plan.fallback_ratio(),
          requires_full_revalidation: plan.requires_full_revalidation(),
          modified_paths,
          rename_affected_defs,
          moon_ide_renames: moon_ide_reports,
          verification: None,
        }
      Ok((updated_files, paths)) =>
        for rel in paths {
          match updated_files.get(rel) {
            Some(content) =>
              match write_repo_file(repo, rel, content) {
                Ok(_) => push_unique_str(modified_paths, rel)
                Err(msg) =>
                  return {
                    status: "error",
                    error: Some(msg),
                    candidate_id: "",
                    fallback_ratio: plan.fallback_ratio(),
                    requires_full_revalidation: plan.requires_full_revalidation(),
                    modified_paths,
                    rename_affected_defs,
                    moon_ide_renames: moon_ide_reports,
                    verification: None,
                  }
              }
            None => ()
          }
        }
    }
  }

  modified_paths.sort()
  rename_affected_defs.sort()
  let ver = if verify { Some(verify_moon_workspace(repo)) } else { None }
  {
    status: "applied",
    error: None,
    candidate_id: plan.candidate_id(),
    fallback_ratio: plan.fallback_ratio(),
    requires_full_revalidation: plan.requires_full_revalidation(),
    modified_paths,
    rename_affected_defs,
    moon_ide_renames: moon_ide_reports,
    verification: ver,
  }
}

///|
struct RepoReplayResult {
  outcome : @edit.ReplayOutcome
  disk_error : String?
  verification : VerifyReport?
}

///|
fn RepoReplayResult::status_str(self : RepoReplayResult) -> String {
  match self.disk_error {
    Some(_) => "error"
    None =>
      match self.outcome {
        NoReplayNeeded(_) => "no_replay_needed"
        Replayed(_) => "replayed"
        Conflict(_) => "conflict"
        Error(_) => "error"
      }
  }
}

///|
fn RepoReplayResult::to_json(self : RepoReplayResult) -> Json {
  let base_json = self.outcome.to_json()
  let obj : Map[String, Json] = match base_json {
    Object(m) => m
    _ => Map([])
  }
  match self.disk_error {
    Some(e) => {
      obj["status"] = Json::string("error")
      obj["disk_error"] = Json::string(e)
    }
    None => ()
  }
  match self.verification {
    Some(v) => obj["verification"] = v.to_json()
    None => ()
  }
  Json::object(obj)
}

///|
fn replay_plan_onto_repo(
  repo : String,
  plan : @edit.EditPlan,
  oplog : @edit.OperationLog,
  logical_map? : Map[String, String] = Map([]),
  apply_to_disk? : Bool = true,
  use_moon_ide_rename? : Bool = true,
  verify? : Bool = true,
) -> RepoReplayResult {
  let snap = build_workspace_snapshot(repo, logical_map~, run_moon_info=true)
  let engine = @edit.ReplayEngine::new(oplog)
  let outcome = engine.replay(plan, snap)
  match outcome {
    Conflict(_) | Error(_) =>
      return { outcome, disk_error: None, verification: None }
    NoReplayNeeded(plan=lifted, modified_files~, ..)
    | Replayed(lifted_plan=lifted, modified_files~, ..) => {
      if apply_to_disk {
        let mut has_rename = false
        for op in lifted.operations {
          match op {
            Rename(_, _) => has_rename = true
            _ => ()
          }
        }
        if has_rename && use_moon_ide_rename {
          let apply_res = apply_plan_to_repo(
            repo,
            lifted,
            use_moon_ide_rename=true,
            verify=false,
          )
          if apply_res.status != "applied" {
            return {
              outcome,
              disk_error: Some(
                apply_res.error.unwrap_or("failed to apply lifted rename plan"),
              ),
              verification: None,
            }
          }
        } else {
          for kv in modified_files {
            match write_repo_file(repo, kv.0, kv.1) {
              Ok(_) => ()
              Err(msg) =>
                return { outcome, disk_error: Some(msg), verification: None }
            }
          }
        }
      }
      let ver = if verify { Some(verify_moon_workspace(repo)) } else { None }
      { outcome, disk_error: None, verification: ver }
    }
  }
}
