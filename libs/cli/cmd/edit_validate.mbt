///|
/// Scoped Typed Edit Operations (pure MoonBit + `moon ide rename`, zero Python!),
/// Immutable Draft 2020-12 Evidence Store (P0-04/P0-05), Compiler-Resolved Test
/// Inventory Integrity Gate (P0-15), and Sandboxed Validation (`propose`, `validate`,
/// `status`, `evidence`).

///|
pub fn parse_symbol_ref(symbol : String) -> (String?, String?, String) {
  if symbol.has_prefix("def:") {
    let parts = split_char(substr(symbol, 4, symbol.length()), '/')
    if parts.length() >= 3 {
      let pkg_segs : Array[String] = []
      for i = 0; i < parts.length() - 2; i = i + 1 {
        pkg_segs.push(parts[i])
      }
      let full_pkg = join_strings(pkg_segs, "/")
      return (Some(full_pkg), Some(parts[parts.length() - 3]), parts[parts.length() - 1])
    }
  }
  let dot = str_find(symbol, ".")
  if dot > 0 {
    let pkg = substr(symbol, 0, dot)
    let name = substr(symbol, dot + 1, symbol.length())
    let p_segs = split_char(pkg, '/')
    return (Some(pkg), Some(p_segs[p_segs.length() - 1]), name)
  }
  (None, None, symbol)
}

///|
pub fn resolve_canonical_symbol_in_worktree(
  wt : String,
  symbol : String,
) -> Result[String, String] {
  let (full_pkg, pkg_leaf, name) = parse_symbol_ref(symbol)
  let pkgs = discover_packages(wt)
  match full_pkg {
    Some(fp) => {
      if fp == "root" {
        for p in pkgs {
          if realpath_or(p.pkg_dir) == realpath_or(wt) {
            return Ok("def:\{p.pkg_key}/fn/\{name}")
          }
        }
      }
      for p in pkgs {
        if p.pkg_key == fp {
          return Ok("def:\{p.pkg_key}/fn/\{name}")
        }
      }
    }
    None => ()
  }
  match pkg_leaf {
    Some(pl) => {
      let matches : Array[String] = []
      for p in pkgs {
        if p.pkg_leaf == pl {
          matches.push(p.pkg_key)
        }
      }
      if matches.length() == 1 {
        return Ok("def:\{matches[0]}/fn/\{name}")
      }
      if matches.length() > 1 {
        return Err("Ambiguous package leaf '\{pl}' for \{symbol}")
      }
    }
    None => ()
  }
  Ok(symbol)
}

///|
pub struct FnLocation {
  file_abs : String
  file_rel : String
  owner_pkg : String
  pkg_dir : String
  decl_start : Int
  brace_idx : Int
  end_idx : Int
  line_1based : Int
  name_col_1based : Int
}

///|
/// Locate function definition strictly inside its owning package (P1-01).
pub fn find_fn_in_worktree(
  wt : String,
  symbol : String,
) -> Result[FnLocation, String] {
  let (full_pkg, pkg_leaf, fn_name) = parse_symbol_ref(symbol)
  let pkgs = discover_packages(wt)
  let mut target_pkgs : Array[DiscoveredPkg] = []
  match full_pkg {
    Some(fp) => {
      if fp == "root" {
        for p in pkgs {
          if realpath_or(p.pkg_dir) == realpath_or(wt) {
            target_pkgs.push(p)
          }
        }
      }
      if target_pkgs.is_empty() {
        for p in pkgs {
          if p.pkg_key == fp {
            target_pkgs.push(p)
          }
        }
      }
    }
    None => ()
  }
  if target_pkgs.is_empty() {
    match pkg_leaf {
      Some(pl) => {
        let matches : Array[DiscoveredPkg] = []
        for p in pkgs {
          if p.pkg_leaf == pl {
            matches.push(p)
          }
        }
        if matches.length() > 1 {
          return Err("Ambiguous package leaf '\{pl}' for \{symbol}")
        }
        target_pkgs = matches
      }
      None => ()
    }
  }
  if target_pkgs.is_empty() {
    target_pkgs = pkgs
  }

  for p in target_pkgs {
    let files = list_dir_sorted(p.pkg_dir)
    for fname in files {
      if !fname.has_suffix(".mbt") ||
        fname.has_suffix("_test.mbt") ||
        fname.has_suffix("_wbtest.mbt") {
        continue
      }
      let full = path_join(p.pkg_dir, fname)
      if !is_reg_file_no_follow(full) {
        continue
      }
      let text = match read_file_str(full) {
        Ok(s) => s
        Err(_) => continue
      }
      let lines = split_lines(text)
      let offs : Array[Int] = [0]
      for i = 0; i < text.length(); i = i + 1 {
        if text[i] == '\n' {
          offs.push(i + 1)
        }
      }
      for li = 0; li < lines.length(); li = li + 1 {
        match parse_decl_line(lines[li]) {
          Some((_vis, kw, name, name_col)) =>
            if kw == "fn" && name == fn_name {
              let decl_start = if li < offs.length() { offs[li] } else { 0 }
              let brace_idx = str_find(text, "{", start=decl_start)
              if brace_idx < 0 {
                return Err("Could not locate body brace for \{symbol} in \{full}")
              }
              let (end_idx, _) = extract_brace_block(text, brace_idx)
              let rel = path_relative_to(full, wt).unwrap_or(fname)
              return Ok({
                file_abs: full,
                file_rel: rel,
                owner_pkg: p.pkg_key,
                pkg_dir: p.pkg_dir,
                decl_start,
                brace_idx,
                end_idx,
                line_1based: li + 1,
                name_col_1based: name_col + 1,
              })
            }
          None => ()
        }
      }
    }
  }
  Err("Symbol not found in worktree: \{symbol}")
}

///|
/// Lexical identifier rewriter that NEVER alters string literals or line comments (P1-01).
pub fn rewrite_identifiers_outside_strings(
  text : String,
  old_name : String,
  new_name : String,
) -> String {
  let out = StringBuilder(capacity=text.length())
  let n = text.length()
  let mut i = 0
  while i < n {
    let ch = text[i]
    if ch == '/' && i + 1 < n && text[i + 1] == '/' {
      let nl = str_find(text, "\n", start=i)
      let end = if nl < 0 { n } else { nl }
      out.write_string(substr(text, i, end))
      i = end
      continue
    }
    if ch == '"' {
      let mut j = i + 1
      while j < n {
        if text[j] == '\\' && j + 1 < n {
          j = j + 2
          continue
        }
        if text[j] == '"' {
          j = j + 1
          break
        }
        j = j + 1
      }
      out.write_string(substr(text, i, j))
      i = j
      continue
    }
    let ci = ch.to_int()
    if is_ident_start(ci) {
      let mut j = i + 1
      while j < n && is_ident_char(text[j].to_int()) {
        j = j + 1
      }
      let tok = substr(text, i, j)
      out.write_string(if tok == old_name { new_name } else { tok })
      i = j
      continue
    }
    out.write_char(ci.unsafe_to_char())
    i = i + 1
  }
  out.to_string()
}

///|
pub fn apply_scoped_rename_transforms(
  text : String,
  target_pkg : String,
  rename_transforms : Array[(String, String, String)],
) -> String {
  let mut out = text
  let target_leaf = path_basename(target_pkg)
  for tr in rename_transforms {
    let (r_pkg, old_name, new_name) = tr
    if r_pkg == target_pkg || path_basename(r_pkg) == target_leaf {
      out = rewrite_identifiers_outside_strings(out, old_name, new_name)
    }
  }
  out
}

///|
fn pkg_imports_target_pkg(
  wt : String,
  touched_pkg_dir : String,
  target_pkg_key : String,
  target_pkg_dir : String,
) -> Bool {
  if realpath_or(touched_pkg_dir) == realpath_or(target_pkg_dir) {
    return true
  }
  let mod_name = parse_moon_mod_name(wt)
  let pkg_file = path_join(touched_pkg_dir, "moon.pkg")
  let text = match read_file_str(pkg_file) {
    Ok(s) => s
    Err(_) => return false
  }
  let target_rel_from_wt = path_relative_to(
    realpath_or(target_pkg_dir),
    realpath_or(wt),
  ).unwrap_or(target_pkg_key)
  let full_imp = if target_rel_from_wt == "." {
    mod_name
  } else {
    mod_name + "/" + target_rel_from_wt
  }
  text.contains("\"\{full_imp}\"") || text.contains("\"\{mod_name}/\{target_pkg_key}\"")
}

///|
/// Parse `*** Update File: <path>` lines from `moon ide rename` preview patch.
fn parse_rename_patch_paths(preview_out : String) -> Array[String] {
  let paths : Array[String] = []
  let mut in_patch = false
  for ln in split_lines(preview_out) {
    if ln == "*** Begin Patch" {
      in_patch = true
      continue
    }
    if ln == "*** End Patch" {
      in_patch = false
      continue
    }
    if in_patch && ln.has_prefix("*** Update File: ") {
      let p = substr(ln, 17, ln.length()).trim().to_owned()
      if !p.is_empty() {
        paths.push(p)
      }
    }
  }
  paths
}

///|
/// Pure MoonBit compiler-resolved Rename via `moon ide rename` preview + strict package-scope
/// audit + `--apply` (P1-01, zero Python!).
fn apply_rename_via_moon_ide(
  wt : String,
  symbol : String,
  new_name : String,
) -> Result[Array[String], String] {
  let canon_sym = match resolve_canonical_symbol_in_worktree(wt, symbol) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let loc = match find_fn_in_worktree(wt, canon_sym) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let (_, _, bare_name) = parse_symbol_ref(canon_sym)
  let wt_real = realpath_or(wt)

  // Snapshot pre-rename file hashes to report exact changed files
  let pre_hashes : Map[String, String] = Map([])
  let pre_entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(wt, [".git", ".agentic", "_build", ".mooncakes"], pre_entries)
  for item in pre_entries {
    if item.2 == 1 {
      match read_file_bytes(item.0) {
        Ok(b) => pre_hashes[item.1] = sha256_bytes_hex(b)
        Err(_) => ()
      }
    }
  }

  let loc_arg = "\{loc.file_rel}:\{loc.line_1based}:\{loc.name_col_1based}"
  let env = moon_env_map()
  let preview_argv = [
    "moon",
    "ide",
    "rename",
    bare_name,
    new_name,
    "--loc",
    loc_arg,
  ]
  let preview = match exec_cmd(preview_argv, cwd=Some(wt), env~, timeout_ms=120000L) {
    Ok(r) => r
    Err(e) => return Err("moon ide rename preview failed: \{e}")
  }
  if preview.exit_code != 0 {
    return Err(
      "Scoped compiler-resolved rename failed (\{canon_sym} -> \{new_name}): \{preview.stdout}\n\{preview.stderr}",
    )
  }

  // Pre-apply scope audit: refuse any edit outside wt or outside target package & its importers!
  let patch_paths = parse_rename_patch_paths(preview.stdout)
  for raw_p in patch_paths {
    let abs_p = if raw_p.has_prefix("/") {
      realpath_or(raw_p)
    } else {
      realpath_or(path_join(wt_real, raw_p))
    }
    let rel_p = match path_relative_to(abs_p, wt_real) {
      Some(r) => r
      None =>
        return Err(
          "scope violation: rename patch path '\{raw_p}' escapes worktree root",
        )
    }
    let touched_dir = path_parent(abs_p)
    if !pkg_imports_target_pkg(wt_real, touched_dir, loc.owner_pkg, loc.pkg_dir) {
      return Err(
        "scope violation: rename of '\{canon_sym}' attempted to modify unrelated package (\{rel_p})",
      )
    }
  }

  let apply_argv = [
    "moon",
    "ide",
    "rename",
    bare_name,
    new_name,
    "--loc",
    loc_arg,
    "--apply",
  ]
  let applied = match exec_cmd(apply_argv, cwd=Some(wt), env~, timeout_ms=120000L) {
    Ok(r) => r
    Err(e) => return Err("moon ide rename --apply failed: \{e}")
  }
  if applied.exit_code != 0 {
    return Err(
      "moon ide rename --apply failed: \{applied.stdout}\n\{applied.stderr}",
    )
  }

  let changed : Array[String] = []
  let post_entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(wt, [".git", ".agentic", "_build", ".mooncakes"], post_entries)
  for item in post_entries {
    if item.2 == 1 {
      match read_file_bytes(item.0) {
        Ok(b) => {
          let h = sha256_bytes_hex(b)
          if pre_hashes.get(item.1) != Some(h) {
            changed.push(item.1)
          }
        }
        Err(_) => ()
      }
    }
  }
  Ok(dedup_sorted(changed))
}

///|
/// Apply one typed EditOp to worktree `wt`.
pub fn apply_operation(
  wt : String,
  op : Json,
  rename_transforms? : Array[(String, String, String)] = [],
) -> Result[Array[String], String] {
  let kind = {
    let k1 = jget_str_or(op, "op", "")
    if !k1.is_empty() {
      k1
    } else {
      let k2 = jget_str_or(op, "kind", "")
      if !k2.is_empty() { k2 } else { jget_str_or(op, "type", "") }
    }
  }
  if kind.is_empty() {
    return Err("Operation missing 'op' field")
  }

  if kind == "Rename" {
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
      return Err("Rename requires symbol and new_name")
    }
    return apply_rename_via_moon_ide(wt, sym, new_name)
  }

  if kind == "ReplaceBody" {
    let sym = {
      let s1 = jget_str_or(op, "symbol", "")
      if !s1.is_empty() { s1 } else { jget_str_or(op, "handle", "") }
    }
    let raw_body_opt = match jget_str(op, "new_body") {
      Some(v) => Some(v)
      None =>
        match jget_str(op, "body") {
          Some(v) => Some(v)
          None => jget_str(op, "expr_patch")
        }
    }
    let raw_body = match raw_body_opt {
      Some(b) => b
      None => return Err("ReplaceBody requires symbol and new_body")
    }
    if sym.is_empty() {
      return Err("ReplaceBody requires symbol and new_body")
    }
    let loc = match find_fn_in_worktree(wt, sym) {
      Ok(l) => l
      Err(e) => return Err(e)
    }
    let mut new_body = if rename_transforms.is_empty() {
      raw_body
    } else {
      apply_scoped_rename_transforms(raw_body, loc.owner_pkg, rename_transforms)
    }
    new_body = new_body.trim().to_owned()
    if !new_body.has_prefix("{") {
      new_body = "{\n" + new_body + "\n}"
    }
    let text = match read_file_str(loc.file_abs) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let updated = substr(text, 0, loc.brace_idx) +
      new_body +
      substr(text, loc.end_idx + 1, text.length())
    match write_file_str_atomic(loc.file_abs, updated) {
      Ok(_) => return Ok([loc.file_rel])
      Err(e) => return Err(e)
    }
  }

  if kind == "ChangeSignature" {
    let sym = {
      let s1 = jget_str_or(op, "symbol", "")
      if !s1.is_empty() { s1 } else { jget_str_or(op, "handle", "") }
    }
    let raw_sig = {
      let s1 = jget_str_or(op, "new_signature", "")
      if !s1.is_empty() { s1 } else { jget_str_or(op, "signature_patch", "") }
    }
    if sym.is_empty() || raw_sig.is_empty() {
      return Err("ChangeSignature requires symbol and new_signature")
    }
    let loc = match find_fn_in_worktree(wt, sym) {
      Ok(l) => l
      Err(e) => return Err(e)
    }
    let new_sig = if rename_transforms.is_empty() {
      raw_sig
    } else {
      apply_scoped_rename_transforms(raw_sig, loc.owner_pkg, rename_transforms)
    }
    let mut sig_clean = new_sig.trim().to_owned()
    while sig_clean.has_suffix("{") {
      sig_clean = substr(sig_clean, 0, sig_clean.length() - 1).trim().to_owned()
    }
    let text = match read_file_str(loc.file_abs) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let updated = match jget_str(op, "new_body") {
      Some(nb_raw) => {
        let nb0 = if rename_transforms.is_empty() {
          nb_raw
        } else {
          apply_scoped_rename_transforms(nb_raw, loc.owner_pkg, rename_transforms)
        }
        let nb1 = nb0.trim().to_owned()
        let nb = if nb1.has_prefix("{") { nb1 } else { "{\n" + nb1 + "\n}" }
        substr(text, 0, loc.decl_start) +
        sig_clean +
        " " +
        nb +
        substr(text, loc.end_idx + 1, text.length())
      }
      None =>
        substr(text, 0, loc.decl_start) +
        sig_clean +
        " " +
        substr(text, loc.brace_idx, text.length())
    }
    match write_file_str_atomic(loc.file_abs, updated) {
      Ok(_) => return Ok([loc.file_rel])
      Err(e) => return Err(e)
    }
  }

  if kind == "ReplaceFileRegion" {
    let rel_file = {
      let f1 = jget_str_or(op, "file", "")
      if !f1.is_empty() { f1 } else { jget_str_or(op, "file_id", "") }
    }
    let raw_repl = match jget_str(op, "replacement") {
      Some(r) => r
      None => return Err("ReplaceFileRegion requires file and replacement")
    }
    if rel_file.is_empty() {
      return Err("ReplaceFileRegion requires file and replacement")
    }
    let owner_pkg = path_parent(rel_file)
    let repl = if rename_transforms.is_empty() {
      raw_repl
    } else {
      apply_scoped_rename_transforms(raw_repl, owner_pkg, rename_transforms)
    }
    let full = path_join(wt, rel_file)
    if !is_file_follow(full) {
      if jget_bool(op, "create_if_missing").unwrap_or(false) {
        ignore(mkdir_p(path_parent(full)))
        match write_file_str_atomic(full, repl) {
          Ok(_) => return Ok([rel_file])
          Err(e) => return Err(e)
        }
      }
      return Err("File not found in worktree: \{rel_file}")
    }
    let text = match read_file_str(full) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let updated = match jget_str(op, "old_text") {
      Some(old_text) =>
        if text.contains(old_text) {
          str_replace_first(text, old_text, repl)
        } else if !rename_transforms.is_empty() {
          let old_t = apply_scoped_rename_transforms(
            old_text,
            owner_pkg,
            rename_transforms,
          )
          if text.contains(old_t) {
            str_replace_first(text, old_t, repl)
          } else {
            return Err("old_text not found in \{rel_file}")
          }
        } else {
          return Err("old_text not found in \{rel_file}")
        }
      None =>
        match (jget_str(op, "anchor_start"), jget_str(op, "anchor_end")) {
          (Some(a_start), Some(a_end)) => {
            let s_idx = str_find(text, a_start)
            if s_idx < 0 {
              return Err("anchor_start not found in \{rel_file}")
            }
            let e_idx = str_find(text, a_end, start=s_idx + a_start.length())
            if e_idx < 0 {
              return Err("anchor_end not found in \{rel_file}")
            }
            substr(text, 0, s_idx) +
            repl +
            substr(text, e_idx + a_end.length(), text.length())
          }
          _ => repl
        }
    }
    match write_file_str_atomic(full, updated) {
      Ok(_) => return Ok([rel_file])
      Err(e) => return Err(e)
    }
  }

  if kind == "ExtractFunction" {
    let rel_file = jget_str_or(op, "file", "")
    let old_expr = {
      let e1 = jget_str_or(op, "old_text", "")
      if !e1.is_empty() { e1 } else { jget_str_or(op, "expr", "") }
    }
    let call_repl = jget_str_or(op, "call_replacement", "")
    let new_fn = jget_str_or(op, "new_fn_code", "")
    if rel_file.is_empty() ||
      old_expr.is_empty() ||
      call_repl.is_empty() ||
      new_fn.is_empty() {
      return Err(
        "ExtractFunction requires file, old_text, call_replacement, new_fn_code",
      )
    }
    let full = path_join(wt, rel_file)
    let text = match read_file_str(full) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if !text.contains(old_expr) {
      return Err("ExtractFunction old_text not found in \{rel_file}")
    }
    let replaced = str_replace_first(text, old_expr, call_repl).trim_end().to_owned()
    let updated = replaced + "\n\n///|\n" + new_fn.trim().to_owned() + "\n"
    match write_file_str_atomic(full, updated) {
      Ok(_) => return Ok([rel_file])
      Err(e) => return Err(e)
    }
  }

  if kind == "AddDependency" {
    let rel_pkg = jget_str_or(op, "package_file", "")
    let dep_spec = jget_str_or(op, "dependency", "")
    let full = path_join(wt, rel_pkg)
    let text = match read_file_str(full) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if text.contains(dep_spec) {
      return Ok([])
    }
    let line = match jget_str(op, "alias") {
      Some(al) => "  \"\{dep_spec}\" @\{al},"
      None => "  \"\{dep_spec}\","
    }
    let imp_idx = str_find(text, "import")
    let updated = if imp_idx >= 0 {
      let b_idx = str_find(text, "{", start=imp_idx)
      if b_idx >= 0 {
        let (end_b, _) = extract_brace_block(text, b_idx)
        substr(text, 0, end_b) + line + "\n" + substr(text, end_b, text.length())
      } else {
        "import {\n\{line}\n}\n\n" + text
      }
    } else {
      "import {\n\{line}\n}\n\n" + text
    }
    match write_file_str_atomic(full, updated) {
      Ok(_) => return Ok([rel_pkg])
      Err(e) => return Err(e)
    }
  }

  if kind == "RemoveDependency" {
    let rel_pkg = jget_str_or(op, "package_file", "")
    let dep_spec = jget_str_or(op, "dependency", "")
    let full = path_join(wt, rel_pkg)
    let text = match read_file_str(full) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let kept : Array[String] = []
    for ln in split_lines(text) {
      if !ln.contains("\"\{dep_spec}\"") {
        kept.push(ln)
      }
    }
    match write_file_str_atomic(full, join_strings(kept, "\n") + "\n") {
      Ok(_) => return Ok([rel_pkg])
      Err(e) => return Err(e)
    }
  }

  Err("Unsupported EditOp kind: \{kind}")
}

///|
pub fn compute_worktree_closure(
  wt : String,
  tc_digest : String,
) -> (String, Map[String, Json]) {
  let pkgs = discover_packages(wt)
  let pkg_digests : Map[String, Json] = Map([])
  for p in pkgs {
    let buf : Array[Byte] = []
    for b in @utf8.encode(tc_digest) {
      buf.push(b)
    }
    let entries : Array[(String, String, Int)] = []
    walk_tree_no_follow(
      p.pkg_dir,
      [".git", ".agentic", "_build", ".mooncakes"],
      entries,
    )
    for item in entries {
      let (abs_f, _r, kind) = item
      if kind != 1 {
        continue
      }
      let base = path_basename(abs_f)
      if base.has_suffix(".mbt") ||
        base.has_suffix(".mbti") ||
        base.has_suffix(".mbtp") ||
        base == "moon.pkg" {
        let rel = path_relative_to(abs_f, wt).unwrap_or(base)
        for b in @utf8.encode(rel) {
          buf.push(b)
        }
        buf.push(b'\x00')
        match read_file_bytes(abs_f) {
          Ok(fb) =>
            for b in fb {
              buf.push(b)
            }
          Err(_) => ()
        }
        buf.push(b'\x00')
      }
    }
    pkg_digests[p.pkg_key] = jstr(
      "cl:sha256:" + sha256_bytes_hex(Bytes::from_array(buf)),
    )
  }
  let overall = "cl:sha256:" + sha256_str_hex(canonical_json(Json::object(pkg_digests)))
  (overall, pkg_digests)
}

///|
pub fn derive_candidate_definitions(
  wt : String,
  operations : Array[Json],
  changed_files : Array[String],
) -> Array[String] {
  let defs : Array[String] = []
  for op in operations {
    let sym = {
      let s1 = jget_str_or(op, "symbol", "")
      if !s1.is_empty() { s1 } else { jget_str_or(op, "handle", "") }
    }
    if !sym.is_empty() {
      match resolve_canonical_symbol_in_worktree(wt, sym) {
        Ok(canon) =>
          if canon.has_prefix("def:") && split_char(canon, '/').length() >= 3 {
            defs.push(canon)
          }
        Err(_) => ()
      }
    }
  }
  for cf in changed_files {
    let pkg_dir = path_parent(cf)
    if !pkg_dir.is_empty() && pkg_dir != "." {
      defs.push("def:\{pkg_dir}/package/\{path_stem(cf)}")
    }
  }
  if defs.is_empty() {
    defs.push("def:workspace/package/root")
  }
  dedup_sorted(defs)
}

///|
pub fn cmd_propose(
  repo : String,
  base_arg : String?,
  plan_path : String,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let plan_raw = match read_json_file(plan_path) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let base_input : String? = match base_arg {
    Some(b) =>
      if !b.is_empty() && b != "HEAD" {
        Some(b)
      } else {
        match jget_str(plan_raw, "base") {
          Some(pb) => Some(pb)
          None => Some("HEAD")
        }
      }
    None => jget_str(plan_raw, "base")
  }
  let base = normalize_rev(repo, base_input)
  let operations = jget_arr(plan_raw, "operations")
  let read_set = jget_arr(plan_raw, "read_set")

  let plan_canon = canonical_json(
    jobj([
      ("base", jstr(base)),
      ("operations", jarr(operations)),
      ("read_set", jarr(read_set)),
    ]),
  )
  let cand_id = @cli.derive_candidate_id(base, plan_canon)
  ignore(@cproofs.id_prefix_invariant(0, 12, 16, cand_id.length()))
  let wt = path_join(adir, "worktrees/\{safe_filename_id(cand_id)}")
  match extract_git_tree_to_dir(repo, base, wt) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let changed_raw : Array[String] = []
  for op in operations {
    match apply_operation(wt, op) {
      Ok(cfs) =>
        for cf in cfs {
          changed_raw.push(cf)
        }
      Err(e) => return Err(e)
    }
  }

  // Refresh `.mbti` inside private candidate worktree
  let info_args : Array[String] = ["info"]
  if path_exists_any(path_join(wt, ".mooncakes")) {
    info_args.push("--frozen")
  }
  info_args.push("--target-dir")
  info_args.push("/work/build")
  ignore(
    run_moon_in_bwrap_checked(
      wt,
      info_args,
      repo=Some(repo),
      timeout_s=120,
      writable_src=true,
    ),
  )

  let changed_files = dedup_sorted(changed_raw)
  let mbti_changed = collect_changed_mbti_paths(repo, base, wt)
  let staged_raw = changed_files.copy()
  for mp in mbti_changed {
    staged_raw.push(mp)
  }
  let staged_paths = dedup_sorted(staged_raw)

  let pkgs_raw : Array[String] = []
  for f in changed_files {
    let pd = path_parent(f)
    if !pd.is_empty() && pd != "." {
      pkgs_raw.push(pd)
    }
  }
  let changed_pkgs = dedup_sorted(pkgs_raw)
  let (overall_closure, pkg_closures) = compute_worktree_closure(wt, tc_digest)
  let validated_tree = match
    materialize_git_tree(
      repo,
      wt,
      base_ref=Some(base),
      changed_paths=Some(staged_paths),
    ) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let definitions = derive_candidate_definitions(wt, operations, changed_files)
  let vt_json = match validated_tree {
    Some(t) => jstr(t)
    None => jnull()
  }

  let cand_record = jobj([
    ("schema", jstr("moonbit-candidate/1")),
    ("candidate_id", jstr(cand_id)),
    ("base", jstr(base)),
    ("toolchain_digest", jstr(tc_digest)),
    ("closure_digest", jstr(overall_closure)),
    ("package_closures", Json::object(pkg_closures)),
    ("validated_tree", vt_json),
    ("staged_paths", jstr_arr(staged_paths)),
    ("definitions", jstr_arr(definitions)),
    ("operations", jarr(operations)),
    ("read_set", jarr(read_set)),
    ("changed_files", jstr_arr(changed_files)),
    ("changed_packages", jstr_arr(changed_pkgs)),
    ("worktree", jstr(wt)),
    ("status", jstr("proposed")),
    ("created_at_ms", jint64(now_ms())),
  ])
  let cand_file = path_join(adir, "candidates/\{safe_filename_id(cand_id)}.json")
  match write_json_atomic(cand_file, cand_record) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok(
    jobj([
      ("candidate_id", jstr(cand_id)),
      ("base", jstr(base)),
      ("closure_digest", jstr(overall_closure)),
      ("validated_tree", vt_json),
      ("changed_files", jstr_arr(changed_files)),
      ("changed_packages", jstr_arr(changed_pkgs)),
      ("operations_count", jint(operations.length())),
      ("read_set_count", jint(read_set.length())),
      ("status", jstr("proposed")),
    ]),
  )
}

///|
/// Immutable Evidence Store & Append-Only Lifecycle Events (P0-05)
pub fn append_evidence_event(repo : String, entries : Array[(String, Json)]) -> Unit {
  let adir = ensure_agentic_dir(repo)
  let m : Map[String, Json] = Map([])
  for p in entries {
    m[p.0] = p.1
  }
  if m.get("ts_ms") is None {
    m["ts_ms"] = jint64(now_ms())
  }
  ignore(
    append_file_str(
      path_join(adir, "evidence_events.jsonl"),
      canonical_json(Json::object(m)) + "\n",
    ),
  )
}

///|
pub fn load_evidence_events(
  repo : String,
) -> (Map[String, String], Map[String, String]) {
  let adir = ensure_agentic_dir(repo)
  let ev_log = path_join(adir, "evidence_events.jsonl")
  let landed : Map[String, String] = Map([])
  let superseded : Map[String, String] = Map([])
  match read_file_str(ev_log) {
    Ok(text) =>
      for ln in split_lines(text) {
        let s = ln.trim().to_owned()
        if s.is_empty() {
          continue
        }
        match parse_json_str(s) {
          Ok(e) => {
            let kind = jget_str_or(e, "event", "")
            if kind == "landed" {
              let rev = jget_str_or(e, "revision", "")
              for eid in jget_str_arr(e, "evidence_ids") {
                landed[eid] = rev
              }
            } else if kind == "superseded" {
              let by_rev = jget_str_or(e, "superseded_by", "")
              for eid in jget_str_arr(e, "evidence_ids") {
                superseded[eid] = by_rev
              }
            }
          }
          Err(_) => ()
        }
      }
    Err(_) => ()
  }
  (landed, superseded)
}

///|
pub fn verify_immutable_evidence_id(ev : Json) -> Bool {
  let ev_id = jget_str_or(ev, "evidence_id", "")
  let core = jclone_obj_without(ev, "evidence_id")
  let dig = sha256_str_hex(canonical_json(core))
  let expected = "ev:sha256:" + dig
  ev_id == expected && @cproofs.id_prefix_invariant(4, 10, dig.length(), expected.length())
}

///|
pub fn make_immutable_evidence_record(
  candidate_id : String,
  closure_digest : String,
  definitions : Array[String],
  obligation : String,
  method_name : String,
  toolchain_digest : String,
  result : String,
  timeout_s : Int,
  memory_mb : Int,
  assumptions : Array[String],
  receipt_payload : Json,
  spec_digest? : String? = None,
  cache_key? : String? = None,
) -> Result[Json, String] {
  if !is_valid_evidence_status(result) {
    return Err("Invalid Sec 8 evidence status: \{result}")
  }
  let valid_defs_raw : Array[String] = []
  for d in definitions {
    if d.has_prefix("def:") && split_char(d, '/').length() >= 3 {
      valid_defs_raw.push(d)
    }
  }
  let valid_defs = if valid_defs_raw.is_empty() {
    ["def:workspace/package/root"]
  } else {
    dedup_sorted(valid_defs_raw)
  }
  let receipt_digest = "sha256:" + sha256_str_hex(canonical_json(receipt_payload))
  let s_dig = match spec_digest {
    Some(sd) =>
      if sd.has_prefix("spec:sha256:") || sd.has_prefix("sha256:") {
        sd
      } else {
        "spec:sha256:" + sha256_str_hex(obligation)
      }
    None => "spec:sha256:" + sha256_str_hex(obligation)
  }
  let is_cacheable = result == "passed" ||
    result == "proved" ||
    result == "failed" ||
    result == "disproved" ||
    result == "counterexample"
  let core_entries : Array[(String, Json)] = [
    ("schema", jstr("moonbit-evidence/1")),
    (
      "subject",
      jobj([
        ("candidate", jstr(candidate_id)),
        ("closure_digest", jstr(closure_digest)),
        ("definitions", jstr_arr(valid_defs)),
      ]),
    ),
    (
      "claim",
      jobj([
        ("obligation", jstr(obligation)),
        ("specification_digest", jstr(s_dig)),
      ]),
    ),
    ("method", jstr(method_name)),
    ("toolchain_digest", jstr(toolchain_digest)),
    (
      "limits",
      jobj([
        ("timeout_s", jint(if timeout_s < 1 { 1 } else { timeout_s })),
        ("memory_mb", jint(if memory_mb < 1 { 1 } else { memory_mb })),
      ]),
    ),
    ("assumptions", jstr_arr(assumptions)),
    ("result", jstr(result)),
    ("receipt_digest", jstr(receipt_digest)),
    ("cacheable", jbool(is_cacheable)),
    ("superseded", jbool(false)),
    ("superseded_by", jnull()),
  ]
  match cache_key {
    Some(ck) =>
      if !ck.is_empty() {
        let full_ck = if ck.has_prefix("sha256:") { ck } else { "sha256:" + ck }
        core_entries.push(("cache_key", jstr(full_ck)))
      }
    None => ()
  }
  let core = jobj(core_entries)
  let dig = sha256_str_hex(canonical_json(core))
  let ev_id = "ev:sha256:" + dig
  ignore(@cproofs.id_prefix_invariant(4, 10, dig.length(), ev_id.length()))
  let full_entries = core_entries.copy()
  full_entries.push(("evidence_id", jstr(ev_id)))
  Ok(jobj(full_entries))
}

///|
pub fn save_immutable_evidence(repo : String, ev : Json) -> Result[Unit, String] {
  let adir = ensure_agentic_dir(repo)
  if !verify_immutable_evidence_id(ev) {
    return Err("evidence_id hash mismatch before save")
  }
  let ev_id = jget_str_or(ev, "evidence_id", "")
  let target = path_join(adir, "evidence/\{safe_filename_id(ev_id)}.json")
  if is_file_follow(target) {
    match read_json_file(target) {
      Ok(existing) =>
        if !verify_immutable_evidence_id(existing) {
          return Err("Corrupt immutable evidence file on disk: \{target}")
        } else {
          return Ok(())
        }
      Err(e) => return Err(e)
    }
  }
  write_json_atomic(target, ev)
}

///|
pub fn load_all_evidence(repo : String) -> Array[Json] {
  let adir = ensure_agentic_dir(repo)
  let ev_dir = path_join(adir, "evidence")
  let records : Array[Json] = []
  for fname in list_dir_sorted(ev_dir) {
    if fname.has_suffix(".json") {
      match read_json_file(path_join(ev_dir, fname)) {
        Ok(j) => records.push(j)
        Err(_) => ()
      }
    }
  }
  records
}

///|
pub fn cmd_evidence(repo : String, subj : String) -> Json {
  let all_ev = load_all_evidence(repo)
  let (landed_map, superseded_map) = load_evidence_events(repo)
  let matched : Array[Json] = []
  let lifecycle : Map[String, Json] = Map([])
  for rec in all_ev {
    let eid = jget_str_or(rec, "evidence_id", "")
    let s = jget(rec, "subject").unwrap_or(jobj([]))
    let landed_rev = landed_map.get(eid)
    let sup_by = superseded_map.get(eid)
    let defs = jget_str_arr(s, "definitions")
    let is_match = subj == "all" ||
      subj == "*" ||
      eid == subj ||
      jget_str_or(s, "candidate", "") == subj ||
      jget_str_or(s, "closure_digest", "") == subj ||
      landed_rev == Some(subj) ||
      array_contains_str(defs, subj)
    if is_match {
      matched.push(rec)
      lifecycle[eid] = jobj([
        (
          "landed_revision",
          match landed_rev {
            Some(r) => jstr(r)
            None => jnull()
          },
        ),
        ("superseded", jbool(sup_by is Some(_))),
        (
          "superseded_by",
          match sup_by {
            Some(r) => jstr(r)
            None => jnull()
          },
        ),
        ("immutable_hash_valid", jbool(verify_immutable_evidence_id(rec))),
      ])
    }
  }
  jobj([
    ("subject", jstr(subj)),
    ("count", jint(matched.length())),
    ("records", jarr(matched)),
    ("lifecycle", Json::object(lifecycle)),
  ])
}

///|
/// Immutable per-obligation validation contract checked at publication (P0-04).
pub fn expected_obligation_spec_digest(ob : String) -> String {
  if ob == "integrity_gate" {
    "spec:sha256:" + sha256_str_hex("integrity_gate:inventory_and_spec_preservation/1")
  } else if ob == "whole_program_check" {
    "spec:sha256:" + sha256_str_hex("whole_program_check:moon_check/1")
  } else if ob == "unit_tests" {
    "spec:sha256:" + sha256_str_hex("unit_tests:moon_test/1")
  } else {
    "spec:sha256:" + sha256_str_hex(ob)
  }
}

///|
pub fn expected_obligation_method_ok(
  ob : String,
  method_name : String,
  is_replay : Bool,
) -> Bool {
  if ob == "integrity_gate" {
    method_name == "policy-gate"
  } else if ob == "whole_program_check" {
    if is_replay { method_name == "replay-check" } else { method_name == "moon-check" }
  } else if ob == "unit_tests" {
    method_name == "moon-test"
  } else {
    true
  }
}

///|
fn normalize_outline_rel_file(
  mod_name : String,
  pkg : String,
  fname : String,
) -> String {
  if pkg == mod_name || mod_name.is_empty() {
    return fname
  }
  let prefix = mod_name + "/"
  if pkg.has_prefix(prefix) {
    let sub = strip_trailing_slashes(substr(pkg, prefix.length(), pkg.length()))
    if sub.is_empty() || sub == "." { fname } else { "\{sub}/\{fname}" }
  } else {
    fname
  }
}

///|
/// Parse one `moon test --outline` line:
/// `  1. pkg/path file.mbt:12 index=0 name="test name"`
fn parse_outline_line(line : String, mod_name : String) -> (String, String)? {
  let s = line.trim().to_owned()
  if s.is_empty() || !is_ascii_digit(s[0].to_int()) {
    return None
  }
  let dot = str_find(s, ".")
  if dot <= 0 {
    return None
  }
  for i = 0; i < dot; i = i + 1 {
    if !is_ascii_digit(s[i].to_int()) {
      return None
    }
  }
  let mut p = dot + 1
  let n = s.length()
  while p < n && is_ws(s[p].to_int()) {
    p = p + 1
  }
  let pkg_start = p
  while p < n && !is_ws(s[p].to_int()) {
    p = p + 1
  }
  if p == pkg_start {
    return None
  }
  let pkg = substr(s, pkg_start, p)
  while p < n && is_ws(s[p].to_int()) {
    p = p + 1
  }
  let file_start = p
  while p < n && !is_ws(s[p].to_int()) {
    p = p + 1
  }
  if p == file_start {
    return None
  }
  let file_loc = substr(s, file_start, p)
  let colon = str_find(file_loc, ":")
  if colon <= 0 {
    return None
  }
  let fname = substr(file_loc, 0, colon)
  let name_kw = str_find(s, "name=\"", start=p)
  if name_kw < 0 {
    return None
  }
  let name_start = name_kw + 6
  let name_end = str_find(s, "\"", start=name_start)
  if name_end < 0 {
    return None
  }
  let tname = substr(s, name_start, name_end)
  Some((normalize_outline_rel_file(mod_name, pkg, fname), tname))
}

///|
/// Run `moon test --outline` inside hermetic `bwrap` to obtain compiler-resolved test inventory (P0-15).
pub fn extract_compiler_test_inventory(
  repo : String,
  wt : String,
  timeout_s? : Int = 60,
  memory_mb? : Int = default_memory_mb,
) -> (Bool, String, Array[(String, String)], String, SandboxRun) {
  let args : Array[String] = ["test"]
  if path_exists_any(path_join(wt, ".mooncakes")) ||
    path_exists_any(path_join(repo, ".mooncakes")) {
    args.push("--frozen")
  }
  args.push("--outline")
  args.push("--target-dir")
  args.push("/work/build")
  let run = run_moon_in_bwrap_checked(
    wt,
    args,
    repo=Some(repo),
    timeout_s~,
    memory_mb~,
  )
  if run.status != "passed" || run.rc != 0 || !run.verified {
    return (
      false,
      run.status,
      [],
      "moon test --outline failed (\{run.status}, rc=\{run.rc}): \{substr(run.output, 0, 400)}",
      run,
    )
  }
  let mod_name = parse_moon_mod_name(wt)
  let seen : Map[String, (String, String)] = Map([])
  for ln in split_lines(run.output) {
    match parse_outline_line(ln, mod_name) {
      Some((rf, tn)) => seen["\{rf}\u0000\{tn}"] = (rf, tn)
      None => ()
    }
  }
  let keys : Array[String] = []
  seen.each((k, _v) => keys.push(k))
  sort_strings_lex(keys)
  let inv : Array[(String, String)] = []
  for k in keys {
    match seen.get(k) {
      Some(pair) => inv.push(pair)
      None => ()
    }
  }
  (true, "passed", inv, "", run)
}

///|
/// Parse per-test named execution outcomes & summary from `moon test -v` output (P0-15).
pub fn parse_moon_test_outcomes(
  test_out : String,
) -> (Map[String, String], (Int, Int, Int)?) {
  let outcomes : Map[String, String] = Map([])
  let mut summary : (Int, Int, Int)? = None
  for raw_ln in split_lines(test_out) {
    let s = raw_ln.trim().to_owned()
    if s.has_prefix("Total tests:") {
      // Total tests: N, passed: P, failed: F.
      let p_idx = str_find(s, "passed:")
      let f_idx = str_find(s, "failed:")
      if p_idx > 0 && f_idx > p_idx {
        let tot_s = substr(s, 12, str_find(s, ",", start=12)).trim().to_owned()
        let pas_s = substr(s, p_idx + 7, str_find(s, ",", start=p_idx)).trim().to_owned()
        let fail_end = {
          let dot = str_find(s, ".", start=f_idx)
          if dot > f_idx { dot } else { s.length() }
        }
        let fai_s = substr(s, f_idx + 7, fail_end).trim().to_owned()
        match (parse_int_opt(tot_s), parse_int_opt(pas_s), parse_int_opt(fai_s)) {
          (Some(t), Some(p), Some(f)) => summary = Some((t, p, f))
          _ => ()
        }
      }
      continue
    }
    if s.has_prefix("[") {
      let rb = str_find(s, "]")
      if rb <= 0 {
        continue
      }
      let rest = substr(s, rb + 1, s.length()).trim().to_owned()
      if !rest.has_prefix("test ") {
        continue
      }
      let after_test = substr(rest, 5, rest.length()).trim().to_owned()
      let sp1 = str_find(after_test, " ")
      if sp1 <= 0 {
        continue
      }
      let loc_tok = substr(after_test, 0, sp1)
      let colon = str_find(loc_tok, ":")
      if colon <= 0 {
        continue
      }
      let rel_file = substr(loc_tok, 0, colon)
      let line_no = substr(loc_tok, colon + 1, loc_tok.length())
      let tail = substr(after_test, sp1 + 1, after_test.length()).trim().to_owned()
      if tail.has_prefix("(\"") {
        let close_q = str_find(tail, "\") ", start=2)
        if close_q >= 2 {
          let tname = substr(tail, 2, close_q)
          let st_raw = substr(tail, close_q + 3, tail.length()).trim().to_owned()
          let st_tok = split_char(st_raw, ' ')[0]
          if st_tok == "ok" || st_tok == "failed" || st_tok == "skipped" {
            outcomes["\{rel_file}\u0000\{tname}"] = if st_tok == "ok" {
              "passed"
            } else {
              st_tok
            }
          }
        }
      } else {
        let st_tok = split_char(tail, ' ')[0]
        if st_tok == "ok" || st_tok == "failed" || st_tok == "skipped" {
          outcomes["\{rel_file}\u0000line:\{line_no}"] = if st_tok == "ok" {
            "passed"
          } else {
            st_tok
          }
        }
      }
    }
  }
  (outcomes, summary)
}

///|
fn count_word_occurrences(src : String, words : Array[String]) -> Int {
  let n = src.length()
  let mut i = 0
  let mut count = 0
  while i < n {
    if is_ident_start(src[i].to_int()) {
      let mut j = i + 1
      while j < n && is_ident_char(src[j].to_int()) {
        j = j + 1
      }
      let tok = substr(src, i, j)
      if array_contains_str(words, tok) {
        count = count + 1
      }
      i = j
    } else {
      i = i + 1
    }
  }
  count
}

///|
fn count_tautologies(src : String) -> Int {
  let n = src.length()
  let mut i = 0
  let mut count = 0
  while i < n {
    if is_ident_start(src[i].to_int()) {
      let mut j = i + 1
      while j < n && is_ident_char(src[j].to_int()) {
        j = j + 1
      }
      let tok = substr(src, i, j)
      if tok == "assert_true" || tok == "assert_false" {
        let want = if tok == "assert_true" { "true" } else { "false" }
        let mut p = j
        while p < n && is_ws(src[p].to_int()) {
          p = p + 1
        }
        if p < n && src[p] == '(' {
          p = p + 1
          while p < n && is_ws(src[p].to_int()) {
            p = p + 1
          }
          if substr(src, p, p + want.length()) == want {
            p = p + want.length()
            while p < n && is_ws(src[p].to_int()) {
              p = p + 1
            }
            if p < n && src[p] == ')' {
              count = count + 1
            }
          }
        }
      }
      i = j
    } else {
      i = i + 1
    }
  }
  count
}

///|
pub fn count_tests_and_assertions(
  root : String,
) -> (Map[String, Int], Map[String, Int], Map[String, Int], Map[String, String]) {
  let test_counts : Map[String, Int] = Map([])
  let assert_counts : Map[String, Int] = Map([])
  let taut_counts : Map[String, Int] = Map([])
  let specs : Map[String, String] = Map([])
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(
    root,
    [".git", ".agentic", "_build", ".mooncakes", "held_out_tests"],
    entries,
  )
  for item in entries {
    let (abs_f, rel, kind) = item
    if kind != 1 {
      continue
    }
    let base = path_basename(rel)
    if base.has_suffix("_test.mbt") || base.has_suffix("_wbtest.mbt") {
      match read_file_str(abs_f) {
        Ok(txt) => {
          let mut tcnt = 0
          for ln in split_lines(txt) {
            if parse_test_block_line(ln) is Some(_) {
              tcnt = tcnt + 1
            }
          }
          test_counts[rel] = tcnt
          assert_counts[rel] = count_word_occurrences(txt, [
            "assert_eq",
            "assert_true",
            "assert_false",
            "assert_not_eq",
            "inspect",
          ])
          taut_counts[rel] = count_tautologies(txt)
        }
        Err(_) => ()
      }
    } else if base.has_suffix(".mbtp") {
      match read_file_str(abs_f) {
        Ok(txt) => specs[rel] = txt
        Err(_) => ()
      }
    }
  }
  (test_counts, assert_counts, taut_counts, specs)
}

///|
pub struct IntegrityGateResult {
  passed : Bool
  inventory_status : String
  required_tests : Array[(String, String)]
  enforced_meta : SandboxRun
  gate_json : Json
}

///|
pub fn run_integrity_gate(
  repo : String,
  base_rev : String,
  wt : String,
  changed_files : Array[String],
  is_revert? : Bool = false,
  timeout_s? : Int = 60,
  memory_mb? : Int = default_memory_mb,
) -> IntegrityGateResult {
  let findings : Array[Json] = []
  for cf in changed_files {
    if is_held_out_path(cf) {
      findings.push(
        jobj([
          ("rule", jstr("held_out_test_tampering")),
          ("file", jstr(cf)),
          ("detail", jstr("Candidate attempted to modify held_out_tests/")),
        ]),
      )
    }
  }

  let (cand_ok, cand_st, cand_inv, cand_err, cand_run) = extract_compiler_test_inventory(
    repo,
    wt,
    timeout_s~,
    memory_mb~,
  )
  if !cand_ok {
    findings.push(
      jobj([
        ("rule", jstr("candidate_inventory_extraction_failed")),
        ("file", jstr("")),
        ("status", jstr(cand_st)),
        (
          "detail",
          jstr(
            if cand_err.is_empty() {
              "moon test --outline failed on candidate worktree"
            } else {
              cand_err
            },
          ),
        ),
      ]),
    )
  }

  fn req_arr_json(pairs : Array[(String, String)]) -> Json {
    let out : Array[Json] = []
    for p in pairs {
      out.push(jstr_arr([p.0, p.1]))
    }
    jarr(out)
  }

  if is_revert {
    let passed = findings.is_empty()
    let gj = jobj([
      ("passed", jbool(passed)),
      ("findings", jarr(findings)),
      ("inventory_checked", jbool(cand_ok)),
      ("inventory_status", jstr(cand_st)),
      ("base_test_inventory_count", jint(cand_inv.length())),
      ("candidate_test_inventory_count", jint(cand_inv.length())),
      ("required_tests", req_arr_json(cand_inv)),
      ("enforced_limits", cand_run.meta),
    ])
    return {
      passed,
      inventory_status: cand_st,
      required_tests: cand_inv,
      enforced_meta: cand_run,
      gate_json: gj,
    }
  }

  let base_tmp = path_join(
    repo,
    ".agentic/worktrees/_base_cmp_\{substr(sha256_str_hex(base_rev), 0, 10)}",
  )
  if !is_dir_follow(base_tmp) {
    ignore(extract_git_tree_to_dir(repo, base_rev, base_tmp))
  }
  // Ensure read-only sandbox on base_tmp can mount `.mooncakes` from repo or candidate wt!
  let base_repo_for_mc = if path_exists_any(path_join(repo, ".mooncakes")) {
    repo
  } else if path_exists_any(path_join(wt, ".mooncakes")) {
    wt
  } else {
    repo
  }

  let (base_ok, base_st, base_inv, base_err, _base_run) = extract_compiler_test_inventory(
    base_repo_for_mc,
    base_tmp,
    timeout_s~,
    memory_mb~,
  )
  let cand_inv_set : Map[String, Bool] = Map([])
  for p in cand_inv {
    cand_inv_set["\{p.0}\u0000\{p.1}"] = true
  }
  if !base_ok {
    findings.push(
      jobj([
        ("rule", jstr("base_inventory_extraction_failed")),
        ("file", jstr("")),
        ("status", jstr(base_st)),
        (
          "detail",
          jstr(
            if base_err.is_empty() {
              "moon test --outline failed on base tree"
            } else {
              base_err
            },
          ),
        ),
      ]),
    )
  } else if cand_ok {
    let mut missing_emitted = 0
    for bp in base_inv {
      if cand_inv_set.get("\{bp.0}\u0000\{bp.1}") is None {
        if missing_emitted < 25 {
          findings.push(
            jobj([
              ("rule", jstr("protected_test_removed_from_inventory")),
              ("file", jstr(bp.0)),
              (
                "detail",
                jstr("Approved compiler-resolved test missing: \{bp.0}::\{bp.1}"),
              ),
            ]),
          )
          missing_emitted = missing_emitted + 1
        }
      }
    }
  }

  let (b_tests, b_asserts, b_taut, b_specs) = count_tests_and_assertions(base_tmp)
  let (c_tests, c_asserts, c_taut, c_specs) = count_tests_and_assertions(wt)

  let b_test_keys : Array[String] = []
  b_tests.each((k, _v) => b_test_keys.push(k))
  sort_strings_lex(b_test_keys)
  for rel in b_test_keys {
    let cnt = b_tests.get(rel).unwrap_or(0)
    match c_tests.get(rel) {
      None =>
        findings.push(
          jobj([
            ("rule", jstr("test_file_deleted")),
            ("file", jstr(rel)),
            ("detail", jstr("Protected test file deleted (had \{cnt} tests)")),
          ]),
        )
      Some(ccnt) =>
        if ccnt < cnt {
          findings.push(
            jobj([
              ("rule", jstr("test_deleted")),
              ("file", jstr(rel)),
              ("detail", jstr("Test count dropped from \{cnt} to \{ccnt}")),
            ]),
          )
        } else {
          let ba = b_asserts.get(rel).unwrap_or(0)
          let ca = c_asserts.get(rel).unwrap_or(0)
          let bt = b_taut.get(rel).unwrap_or(0)
          let ct = c_taut.get(rel).unwrap_or(0)
          let b_nt = if ba > bt { ba - bt } else { 0 }
          let c_nt = if ca > ct { ca - ct } else { 0 }
          if ca < ba || c_nt < b_nt {
            findings.push(
              jobj([
                ("rule", jstr("assertion_weakened")),
                ("file", jstr(rel)),
                (
                  "detail",
                  jstr(
                    "Non-tautological assertions dropped from \{b_nt} to \{c_nt}",
                  ),
                ),
              ]),
            )
          }
        }
    }
  }

  let b_spec_keys : Array[String] = []
  b_specs.each((k, _v) => b_spec_keys.push(k))
  sort_strings_lex(b_spec_keys)
  for rel in b_spec_keys {
    let btxt = b_specs.get(rel).unwrap_or("")
    match c_specs.get(rel) {
      None =>
        findings.push(
          jobj([
            ("rule", jstr("spec_deleted")),
            ("file", jstr(rel)),
            ("detail", jstr("Protected .mbtp specification deleted")),
          ]),
        )
      Some(ctxt) => {
        let spec_kws = ["requires", "ensures", "invariant", "predicate"]
        let bc = count_word_occurrences(btxt, spec_kws)
        let cc = count_word_occurrences(ctxt, spec_kws)
        if cc < bc {
          findings.push(
            jobj([
              ("rule", jstr("spec_weakened")),
              ("file", jstr(rel)),
              ("detail", jstr("Spec clauses dropped from \{bc} to \{cc}")),
            ]),
          )
        }
      }
    }
  }

  let union_map : Map[String, (String, String)] = Map([])
  if base_ok && cand_ok {
    for p in base_inv {
      union_map["\{p.0}\u0000\{p.1}"] = p
    }
  }
  for p in cand_inv {
    union_map["\{p.0}\u0000\{p.1}"] = p
  }
  let ukeys : Array[String] = []
  union_map.each((k, _v) => ukeys.push(k))
  sort_strings_lex(ukeys)
  let required_union : Array[(String, String)] = []
  for k in ukeys {
    match union_map.get(k) {
      Some(p) => required_union.push(p)
      None => ()
    }
  }

  let passed = findings.is_empty()
  let inv_status = if base_ok && cand_ok {
    "passed"
  } else if !cand_ok {
    cand_st
  } else {
    base_st
  }
  let gj = jobj([
    ("passed", jbool(passed)),
    ("findings", jarr(findings)),
    ("inventory_checked", jbool(base_ok && cand_ok)),
    ("inventory_status", jstr(inv_status)),
    ("base_test_inventory_count", jint(base_inv.length())),
    ("candidate_test_inventory_count", jint(cand_inv.length())),
    ("required_tests", req_arr_json(required_union)),
    ("enforced_limits", cand_run.meta),
  ])
  {
    passed,
    inventory_status: inv_status,
    required_tests: required_union,
    enforced_meta: cand_run,
    gate_json: gj,
  }
}

///|
pub struct ValidationRunResult {
  state : String
  integrity_gate : Json
  cache_hits : Int
  cache_misses : Int
  validation_compute_ms : Int
  evidence : Array[Json]
  evidence_ids : Array[String]
}

///|
pub fn validate_worktree_and_emit_evidence(
  repo : String,
  cand_id : String,
  base_rev : String,
  wt : String,
  tc_digest : String,
  closure : String,
  pkg_closures : Map[String, Json],
  changed_files : Array[String],
  changed_pkgs : Array[String],
  definitions : Array[String],
  validated_tree : String?,
  timeout_s? : Int = 120,
  inject_timeout? : Bool = false,
  no_cache? : Bool = false,
  is_revert? : Bool = false,
  check_method? : String = "moon-check",
) -> Result[ValidationRunResult, String] {
  let adir = ensure_agentic_dir(repo)
  let t0 = now_ms()
  let req_mem = default_memory_mb
  let sandbox_assumps : Array[String] = [sandbox_policy_id, "pinned_toolchain"]
  match validated_tree {
    Some(vt) => if !vt.is_empty() { sandbox_assumps.push("git_tree:" + vt) }
    None => ()
  }

  let gate = run_integrity_gate(
    repo,
    base_rev,
    wt,
    changed_files,
    is_revert~,
    timeout_s=if timeout_s < 120 { timeout_s } else { 120 },
    memory_mb=req_mem,
  )
  let gate_mem_mb = gate.enforced_meta.memory_mb
  let gate_result = if gate.inventory_status == "tool-error" ||
    !gate.enforced_meta.verified {
    "tool-error"
  } else if gate.passed {
    "passed"
  } else {
    "failed"
  }

  let evidence_records : Array[Json] = []
  let mut cache_hits = 0
  let mut cache_misses = 0

  let gate_ev = match
    make_immutable_evidence_record(
      cand_id,
      closure,
      definitions,
      "integrity_gate",
      "policy-gate",
      tc_digest,
      gate_result,
      timeout_s,
      gate_mem_mb,
      sandbox_assumps,
      gate.gate_json,
      spec_digest=Some(expected_obligation_spec_digest("integrity_gate")),
    ) {
    Ok(ev) => ev
    Err(e) => return Err(e)
  }
  match save_immutable_evidence(repo, gate_ev) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  evidence_records.push(gate_ev)

  let mut state = "failed"
  if gate_result != "passed" {
    state = "failed"
  } else if inject_timeout {
    let t_ev = match
      make_immutable_evidence_record(
        cand_id,
        closure,
        definitions,
        "unit_tests",
        "moon-test",
        tc_digest,
        "timeout",
        timeout_s,
        gate_mem_mb,
        sandbox_assumps,
        jobj([
          ("timeout", jbool(true)),
          ("timeout_s", jint(timeout_s)),
          ("injected", jbool(true)),
          ("enforced_limits", gate.enforced_meta.meta),
        ]),
        spec_digest=Some(expected_obligation_spec_digest("unit_tests")),
      ) {
      Ok(ev) => ev
      Err(e) => return Err(e)
    }
    match save_immutable_evidence(repo, t_ev) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    evidence_records.push(t_ev)
    state = "failed"
  } else {
    let pkg_keys : Array[String] = []
    pkg_closures.each((k, _v) => pkg_keys.push(k))
    sort_strings_lex(pkg_keys)
    for pk in pkg_keys {
      let p_cl = match pkg_closures.get(pk) {
        Some(String(s)) => s
        _ => ""
      }
      let p_spec = "spec:sha256:" + sha256_str_hex("pkg_unit_tests:\{pk}")
      let ckey = "sha256:" +
        sha256_str_hex(
          canonical_json(
            jobj([
              ("pkg", jstr(pk)),
              ("pkg_closure", jstr(p_cl)),
              ("obligation", jstr("unit_tests")),
              ("method", jstr("moon-test")),
              ("spec_digest", jstr(p_spec)),
              ("toolchain_digest", jstr(tc_digest)),
              ("sandbox_policy", jstr(sandbox_policy_id)),
            ]),
          ),
        )
      let cfile = path_join(adir, "evidence_cache/\{safe_filename_id(ckey)}.json")
      if !no_cache && !array_contains_str(changed_pkgs, pk) && is_file_follow(cfile) {
        cache_hits = cache_hits + 1
      } else {
        cache_misses = cache_misses + 1
      }
    }

    let chk_args : Array[String] = ["check"]
    let tst_args : Array[String] = ["test"]
    if path_exists_any(path_join(wt, ".mooncakes")) ||
      path_exists_any(path_join(repo, ".mooncakes")) {
      chk_args.push("--frozen")
      tst_args.push("--frozen")
    }
    chk_args.push("--output-json")
    chk_args.push("--target-dir")
    chk_args.push("/work/build")
    tst_args.push("-v")
    tst_args.push("--target-dir")
    tst_args.push("/work/build")

    let chk_run = run_moon_in_bwrap_checked(
      wt,
      chk_args,
      repo=Some(repo),
      timeout_s~,
      memory_mb=req_mem,
    )
    let check_status = if !chk_run.verified { "tool-error" } else { chk_run.status }

    let mut test_status = "cancelled"
    let mut test_rc = -1
    let mut test_out = "skipped because whole_program_check did not pass"
    let mut tst_run = chk_run
    let mut executed_outcomes : Map[String, String] = Map([])
    let mut test_summary : (Int, Int, Int)? = None
    let unmatched_required : Array[Json] = []
    let failed_required : Array[Json] = []

    if check_status == "passed" {
      let tr = run_moon_in_bwrap_checked(
        wt,
        tst_args,
        repo=Some(repo),
        timeout_s~,
        memory_mb=req_mem,
      )
      tst_run = tr
      test_rc = tr.rc
      test_out = tr.output
      if !tr.verified {
        test_status = "tool-error"
      } else {
        test_status = tr.status
        if test_status == "passed" {
          let (eo, summ) = parse_moon_test_outcomes(test_out)
          executed_outcomes = eo
          test_summary = summ
          for req_key in gate.required_tests {
            let map_k = "\{req_key.0}\u0000\{req_key.1}"
            match executed_outcomes.get(map_k) {
              None => unmatched_required.push(jstr_arr([req_key.0, req_key.1]))
              Some(obs) =>
                if obs != "passed" {
                  failed_required.push(jstr_arr([req_key.0, req_key.1]))
                }
            }
          }
          if !unmatched_required.is_empty() || !failed_required.is_empty() {
            test_status = "failed"
          } else if !gate.required_tests.is_empty() {
            match test_summary {
              None => test_status = "failed"
              Some((_, p_cnt, f_cnt)) =>
                if f_cnt != 0 || p_cnt < gate.required_tests.length() {
                  test_status = "failed"
                }
            }
          }
        }
      }
    }

    let chk_spec = expected_obligation_spec_digest("whole_program_check")
    let tst_spec = expected_obligation_spec_digest("unit_tests")
    let chk_ckey = "sha256:" +
      sha256_str_hex(
        "wp|\{closure}|whole_program_check|\{check_method}|\{chk_spec}|\{tc_digest}|\{sandbox_policy_id}",
      )
    let tst_ckey = "sha256:" +
      sha256_str_hex(
        "ut|\{closure}|unit_tests|moon-test|\{tst_spec}|\{tc_digest}|\{sandbox_policy_id}",
      )

    let chk_ev = match
      make_immutable_evidence_record(
        cand_id,
        closure,
        definitions,
        "whole_program_check",
        check_method,
        tc_digest,
        check_status,
        chk_run.timeout_s,
        chk_run.memory_mb,
        sandbox_assumps,
        jobj([
          ("status", jstr(check_status)),
          ("rc", jint(chk_run.rc)),
          ("output_sha256", jstr(sha256_str_hex(chk_run.output))),
          ("enforced_limits", chk_run.meta),
        ]),
        spec_digest=Some(chk_spec),
        cache_key=Some(chk_ckey),
      ) {
      Ok(ev) => ev
      Err(e) => return Err(e)
    }

    let mut matched_passed = 0
    for req_key in gate.required_tests {
      if executed_outcomes.get("\{req_key.0}\u0000\{req_key.1}") == Some("passed") {
        matched_passed = matched_passed + 1
      }
    }
    let exec_keys : Array[String] = []
    executed_outcomes.each((k, _v) => exec_keys.push(k))
    sort_strings_lex(exec_keys)
    let exec_tests_arr : Array[Json] = []
    for ek in exec_keys {
      let sep = str_find(ek, "\u0000")
      let rf = if sep >= 0 { substr(ek, 0, sep) } else { ek }
      let tn = if sep >= 0 { substr(ek, sep + 1, ek.length()) } else { "" }
      exec_tests_arr.push(
        jobj([
          ("file", jstr(rf)),
          ("name", jstr(tn)),
          ("outcome", jstr(executed_outcomes.get(ek).unwrap_or(""))),
        ]),
      )
    }
    let summary_json : Json = match test_summary {
      Some((t, p, f)) =>
        jobj([("total", jint(t)), ("passed", jint(p)), ("failed", jint(f))])
      None => jnull()
    }
    let unm_slice : Array[Json] = []
    for i = 0; i < unmatched_required.length() && i < 25; i = i + 1 {
      unm_slice.push(unmatched_required[i])
    }
    let fail_slice : Array[Json] = []
    for i = 0; i < failed_required.length() && i < 25; i = i + 1 {
      fail_slice.push(failed_required[i])
    }
    let tst_ev = match
      make_immutable_evidence_record(
        cand_id,
        closure,
        definitions,
        "unit_tests",
        "moon-test",
        tc_digest,
        test_status,
        tst_run.timeout_s,
        tst_run.memory_mb,
        sandbox_assumps,
        jobj([
          ("status", jstr(test_status)),
          ("rc", jint(test_rc)),
          ("output_sha256", jstr(sha256_str_hex(test_out))),
          ("enforced_limits", tst_run.meta),
          ("required_tests_count", jint(gate.required_tests.length())),
          ("matched_passed_count", jint(matched_passed)),
          ("unmatched_required_tests", jarr(unm_slice)),
          ("failed_required_tests", jarr(fail_slice)),
          ("executed_tests", jarr(exec_tests_arr)),
          ("summary", summary_json),
        ]),
        spec_digest=Some(tst_spec),
        cache_key=Some(tst_ckey),
      ) {
      Ok(ev) => ev
      Err(e) => return Err(e)
    }
    match save_immutable_evidence(repo, chk_ev) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    match save_immutable_evidence(repo, tst_ev) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    evidence_records.push(chk_ev)
    evidence_records.push(tst_ev)

    if check_status == "passed" && test_status == "passed" {
      for pk in pkg_keys {
        let p_cl = match pkg_closures.get(pk) {
          Some(String(s)) => s
          _ => ""
        }
        let p_spec = "spec:sha256:" + sha256_str_hex("pkg_unit_tests:\{pk}")
        let ckey = "sha256:" +
          sha256_str_hex(
            canonical_json(
              jobj([
                ("pkg", jstr(pk)),
                ("pkg_closure", jstr(p_cl)),
                ("obligation", jstr("unit_tests")),
                ("method", jstr("moon-test")),
                ("spec_digest", jstr(p_spec)),
                ("toolchain_digest", jstr(tc_digest)),
                ("sandbox_policy", jstr(sandbox_policy_id)),
              ]),
            ),
          )
        let cfile = path_join(adir, "evidence_cache/\{safe_filename_id(ckey)}.json")
        ignore(
          write_json_atomic(
            cfile,
            jobj([
              ("cache_key", jstr(ckey)),
              ("package", jstr(pk)),
              ("package_closure", jstr(p_cl)),
              ("obligation", jstr("unit_tests")),
              ("method", jstr("moon-test")),
              ("specification_digest", jstr(p_spec)),
              ("toolchain_digest", jstr(tc_digest)),
              ("sandbox_policy", jstr(sandbox_policy_id)),
              ("origin_evidence_id", jstr(jget_str_or(tst_ev, "evidence_id", ""))),
              (
                "origin_receipt_digest",
                jstr(jget_str_or(tst_ev, "receipt_digest", "")),
              ),
              ("result", jstr("passed")),
            ]),
          ),
        )
      }
    }

    let mut all_ok = true
    for ev in evidence_records {
      if !is_acceptable_evidence_status(jget_str_or(ev, "result", "")) {
        all_ok = false
        break
      }
    }
    state = if all_ok { "completed" } else { "failed" }
  }

  let elapsed = (now_ms() - t0).to_int()
  let elapsed_ms = if elapsed < 1 { 1 } else { elapsed }
  emit_metric_event(
    repo,
    [
      ("event", jstr("cache")),
      ("hits", jint(cache_hits)),
      ("misses", jint(cache_misses)),
    ],
  )
  let ev_ids : Array[String] = []
  for ev in evidence_records {
    ev_ids.push(jget_str_or(ev, "evidence_id", ""))
  }
  Ok({
    state,
    integrity_gate: gate.gate_json,
    cache_hits,
    cache_misses,
    validation_compute_ms: elapsed_ms,
    evidence: evidence_records,
    evidence_ids: ev_ids,
  })
}

///|
pub fn cmd_validate(
  repo : String,
  candidate_id_arg : String,
  timeout_s : Int,
  inject_timeout : Bool,
  no_cache : Bool,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let cand_file = path_join(
    adir,
    "candidates/\{safe_filename_id(candidate_id_arg)}.json",
  )
  if !is_file_follow(cand_file) {
    return Err("Candidate not found: \{candidate_id_arg}")
  }
  let cand = match read_json_file(cand_file) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let wt = jget_str_or(cand, "worktree", "")
  let is_rev = jget_str_or(cand, "kind", "") == "revert"
  let base_for_tree = if is_rev {
    jget_str(cand, "revert_tree")
  } else {
    jget_str(cand, "base")
  }
  let cur_tree = match materialize_git_tree(repo, wt, base_ref=base_for_tree) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match (jget_str(cand, "validated_tree"), cur_tree) {
    (Some(exp_t), Some(act_t)) =>
      if !exp_t.is_empty() && exp_t != act_t {
        return Err(
          "Candidate worktree drifted from proposed tree: expected=\{exp_t}, actual=\{act_t}",
        )
      }
    _ => ()
  }
  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let cand_id = jget_str_or(cand, "candidate_id", candidate_id_arg)
  let closure = jget_str_or(cand, "closure_digest", "")
  let handle = @cli.derive_validation_handle(cand_id, closure, tc_digest)
  ignore(@cproofs.id_prefix_invariant(2, 8, 16, handle.length()))

  let defs = {
    let ds = jget_str_arr(cand, "definitions")
    if ds.is_empty() { ["def:workspace/package/root"] } else { ds }
  }
  let val_res = match
    validate_worktree_and_emit_evidence(
      repo,
      cand_id,
      jget_str_or(cand, "base", ""),
      wt,
      tc_digest,
      closure,
      jget_obj(cand, "package_closures").unwrap_or(Map([])),
      jget_str_arr(cand, "changed_files"),
      jget_str_arr(cand, "changed_packages"),
      defs,
      cur_tree,
      timeout_s~,
      inject_timeout~,
      no_cache~,
      is_revert=is_rev,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  let ct_json = match cur_tree {
    Some(t) => jstr(t)
    None => jnull()
  }
  let handle_record = jobj([
    ("schema", jstr("moonbit-validation-handle/1")),
    ("handle", jstr(handle)),
    ("candidate_id", jstr(cand_id)),
    ("closure_digest", jstr(closure)),
    ("validated_tree", ct_json),
    ("toolchain_digest", jstr(tc_digest)),
    ("state", jstr(val_res.state)),
    ("integrity_gate", val_res.integrity_gate),
    ("cache_hits", jint(val_res.cache_hits)),
    ("cache_misses", jint(val_res.cache_misses)),
    ("validation_compute_ms", jint(val_res.validation_compute_ms)),
    ("evidence_ids", jstr_arr(val_res.evidence_ids)),
    ("evidence", jarr(val_res.evidence)),
    ("updated_at_ms", jint64(now_ms())),
  ])
  let h_file = path_join(adir, "handles/\{safe_filename_id(handle)}.json")
  match write_json_atomic(h_file, handle_record) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let cand_m : Map[String, Json] = Map([])
  match cand {
    Object(m) => m.each((k, v) => cand_m[k] = v)
    _ => ()
  }
  cand_m["last_handle"] = jstr(handle)
  cand_m["validation_state"] = jstr(val_res.state)
  cand_m["validation_compute_ms"] = jint(val_res.validation_compute_ms)
  cand_m["evidence_ids"] = jstr_arr(val_res.evidence_ids)
  cand_m["toolchain_digest"] = jstr(tc_digest)
  ignore(write_json_atomic(cand_file, Json::object(cand_m)))

  Ok(
    jobj([
      ("handle", jstr(handle)),
      ("candidate_id", jstr(cand_id)),
      ("closure_digest", jstr(closure)),
      ("validated_tree", ct_json),
      ("state", jstr(val_res.state)),
      ("integrity_gate", val_res.integrity_gate),
      ("cache_hits", jint(val_res.cache_hits)),
      ("cache_misses", jint(val_res.cache_misses)),
      ("validation_compute_ms", jint(val_res.validation_compute_ms)),
      ("evidence_ids", jstr_arr(val_res.evidence_ids)),
    ]),
  )
}

///|
pub fn cmd_status(repo : String, handle_arg : String) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let hfile = path_join(adir, "handles/\{safe_filename_id(handle_arg)}.json")
  if !is_file_follow(hfile) {
    return Err("Validation handle not found: \{handle_arg}")
  }
  let rec = match read_json_file(hfile) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let refreshed : Array[Json] = []
  for ev_id in jget_str_arr(rec, "evidence_ids") {
    let ef = path_join(adir, "evidence/\{safe_filename_id(ev_id)}.json")
    if is_file_follow(ef) {
      match read_json_file(ef) {
        Ok(ej) => refreshed.push(ej)
        Err(_) => ()
      }
    }
  }
  let m : Map[String, Json] = Map([])
  match rec {
    Object(om) => om.each((k, v) => m[k] = v)
    _ => ()
  }
  m["evidence"] = jarr(refreshed)
  Ok(Json::object(m))
}
