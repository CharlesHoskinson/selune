///|
/// Scoped Typed Edit Operations (pure MoonBit + `moon ide rename`, zero Python!),
/// Immutable Draft 2020-12 Evidence Store (P0-04/P0-05), Compiler-Resolved Test
/// Inventory Integrity Gate (P0-15), and Sandboxed Validation (`propose`, `validate`,
/// `status`, `evidence`).

///|
/// Strip trailing `#<digits>` logical sequence suffix from a `LogicalDefId` stable id
/// (e.g. `"normalize_subject#1"` -> `"normalize_subject"`).
pub fn strip_logical_seq(stable : String) -> String {
  let n = stable.length()
  let mut hash_idx = -1
  for i = n - 1; i >= 0; i = i - 1 {
    if stable[i] == '#' {
      hash_idx = i
      break
    }
  }
  if hash_idx <= 0 || hash_idx + 1 >= n {
    return stable
  }
  for i = hash_idx + 1; i < n; i = i + 1 {
    if !is_ascii_digit(stable[i].to_int()) {
      return stable
    }
  }
  substr(stable, 0, hash_idx)
}

///|
/// Parse a symbol reference (`def:<pkg>/<kind>/<name>[#<seq>]`, `<pkg>.<name>`, or `<name>`)
/// into `(full_pkg, pkg_leaf, kind_opt, bare_name)`.
pub fn parse_symbol_ref_with_kind(
  symbol : String,
) -> (String?, String?, String?, String) {
  if symbol.has_prefix("def:") {
    let parts = split_char(substr(symbol, 4, symbol.length()), '/')
    if parts.length() >= 3 {
      let pkg_segs : Array[String] = []
      for i = 0; i < parts.length() - 2; i = i + 1 {
        pkg_segs.push(parts[i])
      }
      let full_pkg = join_strings(pkg_segs, "/")
      let kind = parts[parts.length() - 2]
      let bare_name = strip_logical_seq(parts[parts.length() - 1])
      return (Some(full_pkg), Some(parts[parts.length() - 3]), Some(kind), bare_name)
    }
  }
  let dot = str_find(symbol, ".")
  if dot > 0 {
    let pkg = substr(symbol, 0, dot)
    let name = strip_logical_seq(substr(symbol, dot + 1, symbol.length()))
    let p_segs = split_char(pkg, '/')
    return (Some(pkg), Some(p_segs[p_segs.length() - 1]), None, name)
  }
  (None, None, None, strip_logical_seq(symbol))
}

///|
pub fn parse_symbol_ref(symbol : String) -> (String?, String?, String) {
  let (full_pkg, pkg_leaf, _kind, bare_name) = parse_symbol_ref_with_kind(symbol)
  (full_pkg, pkg_leaf, bare_name)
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
/// Resolve whether `touched_pkg_dir` is the same package as `target_pkg_dir` or imports
/// `target_pkg_key` in its `moon.pkg` manifest, returning `(in_scope, import_alias_opt)`.
/// Returns `(true, None)` for same-package bare references, `(true, Some(alias))` for
/// cross-package importers (`@alias.sym`), and `(false, None)` for unrelated packages!
fn resolve_pkg_import_alias_in_wt(
  wt : String,
  touched_pkg_dir : String,
  target_pkg_key : String,
  target_pkg_dir : String,
) -> (Bool, String?) {
  if realpath_or(touched_pkg_dir) == realpath_or(target_pkg_dir) {
    return (true, None)
  }
  if !pkg_imports_target_pkg(wt, touched_pkg_dir, target_pkg_key, target_pkg_dir) {
    return (false, None)
  }
  let mod_name = parse_moon_mod_name(wt)
  let pkg_file = path_join(touched_pkg_dir, "moon.pkg")
  let text = match read_file_str(pkg_file) {
    Ok(s) => s
    Err(_) => return (false, None)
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
  let alt_imp = mod_name + "/" + target_pkg_key
  let default_alias = path_basename(
    if target_rel_from_wt == "." { mod_name } else { target_rel_from_wt },
  )
  for raw_ln in split_lines(text) {
    let ln = raw_ln.trim().to_owned()
    if ln.contains("\"\{full_imp}\"") || ln.contains("\"\{alt_imp}\"") {
      // Look for explicit `@alias` after the closing quote on this import line
      let at_idx = str_find(ln, "@")
      if at_idx >= 0 {
        let mut j = at_idx + 1
        while j < ln.length() && is_ident_char(ln[j].to_int()) {
          j = j + 1
        }
        if j > at_idx + 1 {
          return (true, Some(substr(ln, at_idx + 1, j)))
        }
      }
      return (true, Some(default_alias))
    }
  }
  (true, Some(default_alias))
}

///|
/// Gap 46: Apply scoped rename transforms using the real `moon.pkg` import graph
/// (`pkg_imports_target_pkg` + `@edit.rewrite_symbol_refs_scoped`).
/// - Same package: rewrites bare `old_name -> new_name` outside strings/comments/shadowed bindings.
/// - Cross-package importer: rewrites `@alias.old_name -> @alias.new_name` ONLY when `target_pkg`
///   genuinely imports `r_pkg` in `moon.pkg`.
/// - Unrelated packages (even sharing a leaf directory name): NEVER rewritten!
pub fn apply_scoped_rename_transforms(
  text : String,
  target_pkg : String,
  rename_transforms : Array[(String, String, String)],
  wt? : String? = None,
  param_names? : Array[String] = [],
) -> String {
  let mut out = text
  for tr in rename_transforms {
    let (r_pkg, old_name, new_name) = tr
    match wt {
      Some(wt_dir) => {
        let target_dir = if target_pkg.is_empty() || target_pkg == "." {
          wt_dir
        } else {
          path_join(wt_dir, target_pkg)
        }
        let r_dir = if r_pkg.is_empty() || r_pkg == "." {
          wt_dir
        } else {
          path_join(wt_dir, r_pkg)
        }
        let (in_scope, alias_opt) = resolve_pkg_import_alias_in_wt(
          wt_dir,
          target_dir,
          r_pkg,
          r_dir,
        )
        if !in_scope {
          continue
        }
        match
          @edit.rewrite_symbol_refs_scoped(
            out,
            target_pkg,
            r_pkg,
            alias_opt,
            false,
            old_name,
            new_name,
            param_names,
          ) {
          Ok((updated, _)) => out = updated
          Err(_) => ()
        }
      }
      None =>
        if r_pkg == target_pkg {
          match
            @edit.rewrite_symbol_refs_scoped(
              out,
              target_pkg,
              r_pkg,
              None,
              false,
              old_name,
              new_name,
              param_names,
            ) {
            Ok((updated, _)) => out = updated
            Err(_) => out = rewrite_identifiers_outside_strings(out, old_name, new_name)
          }
        }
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
/// Apply sequential `(pkg, old_name, new_name)` rename transforms to a target symbol name.
pub fn resolve_renamed_symbol_name(
  full_pkg : String?,
  pkg_leaf : String?,
  fn_name : String,
  rename_transforms : Array[(String, String, String)],
) -> String {
  let mut cur = fn_name
  for tr in rename_transforms {
    let (r_pkg, old_name, new_name) = tr
    if cur != old_name {
      continue
    }
    let pkg_matches = match (full_pkg, pkg_leaf) {
      (Some(fp), Some(pl)) =>
        r_pkg.is_empty() ||
        r_pkg == fp ||
        r_pkg == pl ||
        path_basename(r_pkg) == pl
      (Some(fp), None) =>
        r_pkg.is_empty() ||
        r_pkg == fp ||
        path_basename(r_pkg) == path_basename(fp)
      (None, Some(pl)) =>
        r_pkg.is_empty() || r_pkg == pl || path_basename(r_pkg) == pl
      (None, None) => true
    }
    if pkg_matches {
      cur = new_name
    }
  }
  cur
}

///|
/// Locate function in `wt`, falling back to `rename_transforms` and the persisted
/// `LogicalIdRegistry` when the target symbol was renamed at HEAD.
/// Returns `Ok((loc, resolved_via_rename))`.
pub fn find_fn_with_rename_fallback(
  wt : String,
  symbol : String,
  rename_transforms : Array[(String, String, String)],
  repo? : String? = None,
) -> Result[(FnLocation, Bool), String] {
  match find_fn_in_worktree(wt, symbol) {
    Ok(loc) => return Ok((loc, false))
    Err(orig_err) => {
      let (full_pkg, pkg_leaf, kind_opt, fn_name) = parse_symbol_ref_with_kind(
        symbol,
      )
      let kind = kind_opt.unwrap_or("fn")
      // 1. Try explicit replay rename_transforms (handles chained renames)
      if !rename_transforms.is_empty() {
        let mapped = resolve_renamed_symbol_name(
          full_pkg,
          pkg_leaf,
          fn_name,
          rename_transforms,
        )
        if mapped != fn_name {
          let candidate_sym = match full_pkg {
            Some(fp) => "def:\{fp}/\{kind}/\{mapped}"
            None =>
              match pkg_leaf {
                Some(pl) => "def:\{pl}/\{kind}/\{mapped}"
                None => mapped
              }
          }
          match find_fn_in_worktree(wt, candidate_sym) {
            Ok(loc) => return Ok((loc, true))
            Err(_) => ()
          }
        }
      }
      // 2. Try persisted LogicalIdRegistry lookup (handles stable LogicalDefId or persisted renames)
      match repo {
        Some(r) => {
          match resolve_logical_id_current_name(r, symbol) {
            Some((cur_pkg, cur_kind, cur_name)) => {
              let reg_sym = "def:\{cur_pkg}/\{cur_kind}/\{cur_name}"
              match find_fn_in_worktree(wt, reg_sym) {
                Ok(loc) => return Ok((loc, cur_name != fn_name))
                Err(_) => ()
              }
            }
            None => ()
          }
          let persisted = load_persisted_rename_transforms(r, "")
          if !persisted.is_empty() {
            let mapped = resolve_renamed_symbol_name(
              full_pkg,
              pkg_leaf,
              fn_name,
              persisted,
            )
            if mapped != fn_name {
              let candidate_sym = match full_pkg {
                Some(fp) => "def:\{fp}/\{kind}/\{mapped}"
                None =>
                  match pkg_leaf {
                    Some(pl) => "def:\{pl}/\{kind}/\{mapped}"
                    None => mapped
                  }
              }
              match find_fn_in_worktree(wt, candidate_sym) {
                Ok(loc) => return Ok((loc, true))
                Err(_) => ()
              }
            }
          }
        }
        None => ()
      }
      Err(orig_err)
    }
  }
}

///|
/// Pure MoonBit compiler-resolved Rename via `moon ide rename` preview + strict package-scope
/// audit + `--apply` (P1-01, zero Python!).
fn apply_rename_via_moon_ide(
  wt : String,
  symbol : String,
  new_name : String,
  rename_transforms? : Array[(String, String, String)] = [],
  repo? : String? = None,
  target_revision? : String? = None,
) -> Result[Array[String], String] {
  let canon_sym0 = match resolve_canonical_symbol_in_worktree(wt, symbol) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let (loc, _via_rename) = if symbol.has_prefix("def:") && symbol.contains("#") {
    match resolve_edit_fn(wt, symbol, rename_transforms, repo, target_revision) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
  } else { match
    find_fn_with_rename_fallback(wt, canon_sym0, rename_transforms, repo~) {
    Ok(pair) => pair
    Err(_) =>
      match find_fn_with_rename_fallback(wt, symbol, rename_transforms, repo~) {
        Ok(pair) => pair
        Err(e) => return Err(e)
      }
  }
  }
  let bare_name = {
    let text_opt = read_file_str(loc.file_abs)
    match text_opt {
      Ok(txt) => {
        let lns = split_lines(txt)
        if loc.line_1based >= 1 && loc.line_1based <= lns.length() {
          match parse_decl_line(lns[loc.line_1based - 1]) {
            Some((_, _, actual_name, _)) => actual_name
            None => parse_symbol_ref(canon_sym0).2
          }
        } else {
          parse_symbol_ref(canon_sym0).2
        }
      }
      Err(_) => parse_symbol_ref(canon_sym0).2
    }
  }
  let canon_sym = "def:\{loc.owner_pkg}/fn/\{bare_name}"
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
  let preview_spec = @tc.cmd_ide_rename(bare_name, new_name, loc=loc_arg, apply=false)
  let preview_argv : Array[String] = [preview_spec.program]
  for a in preview_spec.args {
    preview_argv.push(a)
  }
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
  let patch_paths_raw : Array[String] = []
  for fp in @tc.parse_rename_patch(preview.stdout) {
    if !fp.path.is_empty() {
      patch_paths_raw.push(fp.path)
    }
  }
  let patch_paths = if patch_paths_raw.is_empty() {
    parse_rename_patch_paths(preview.stdout)
  } else {
    patch_paths_raw
  }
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

  let apply_spec = @tc.cmd_ide_rename(bare_name, new_name, loc=loc_arg, apply=true)
  let apply_argv : Array[String] = [apply_spec.program]
  for a in apply_spec.args {
    apply_argv.push(a)
  }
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
fn resolve_edit_fn(
  wt : String,
  symbol : String,
  transforms : Array[(String, String, String)],
  repo : String?,
  revision : String?,
) -> Result[(FnLocation, Bool), String] {
  if !symbol.has_prefix("def:") || !symbol.contains("#") {
    return find_fn_with_rename_fallback(wt, symbol, transforms, repo~)
  }
  // A stable ID may still spell a name that now belongs to someone else.
  let r = match repo {
    Some(path) => path
    None => return Err("missing repository for logical ID " + symbol)
  }
  let snap = match load_or_publish_snapshot(r, revision~) {
    Ok(value) => value
    Err(e) => return Err("cannot resolve " + symbol + ": " + e)
  }
  for d in jget_arr(snap, "definitions") {
    if jget_str_or(d, "logical_id", "") == symbol {
      let pkg = jget_str_or(d, "package", "")
      let name = jget_str_or(d, "name", "")
      let kind = jget_str_or(d, "kind", "")
      if pkg.is_empty() || name.is_empty() || (kind != "fn" && kind != "method") {
        return Err("not a function at this revision: " + symbol)
      }
      let (_, _, old_name) = parse_symbol_ref(symbol)
      return match find_fn_in_worktree(wt, "def:\{pkg}/\{kind}/\{name}") {
        Ok(loc) if loc.owner_pkg == pkg => Ok((loc, old_name != name))
        _ => Err("cannot locate function for " + symbol)
      }
    }
  }
  Err("unknown logical ID at this revision: " + symbol)
}

///|
pub fn apply_operation(
  wt : String,
  op : Json,
  rename_transforms? : Array[(String, String, String)] = [],
  repo? : String? = None,
  rename_applied? : Ref[Bool]? = None,
  target_revision? : String? = None,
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
    return apply_rename_via_moon_ide(
      wt,
      sym,
      new_name,
      rename_transforms~,
      repo~,
      target_revision~,
    )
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
    let (loc, target_renamed) = match
      resolve_edit_fn(wt, sym, rename_transforms, repo, target_revision) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    let mut new_body = if rename_transforms.is_empty() {
      raw_body
    } else {
      apply_scoped_rename_transforms(
        raw_body,
        loc.owner_pkg,
        rename_transforms,
        wt=Some(wt),
      )
    }
    if target_renamed || new_body != raw_body {
      match rename_applied {
        Some(flag) => flag.val = true
        None => ()
      }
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
    let (loc, target_renamed) = match
      resolve_edit_fn(wt, sym, rename_transforms, repo, target_revision) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    let new_sig = if rename_transforms.is_empty() {
      raw_sig
    } else {
      apply_scoped_rename_transforms(
        raw_sig,
        loc.owner_pkg,
        rename_transforms,
        wt=Some(wt),
      )
    }
    if target_renamed || new_sig != raw_sig {
      match rename_applied {
        Some(flag) => flag.val = true
        None => ()
      }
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
          apply_scoped_rename_transforms(
            nb_raw,
            loc.owner_pkg,
            rename_transforms,
            wt=Some(wt),
          )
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
    // Gap 47: validate & apply any bundled call_site_updates atomically before/with write
    let call_updates = jget_arr(op, "call_site_updates")
    let staged_files : Map[String, String] = Map([])
    staged_files[loc.file_rel] = updated
    let modified : Array[String] = [loc.file_rel]
    for cu in call_updates {
      let cfile = jget_str_or(cu, "file", "")
      let raw_old_call = jget_str_or(cu, "old_call", "")
      let raw_new_call = jget_str_or(cu, "new_call", "")
      if cfile.is_empty() || raw_old_call.is_empty() || raw_new_call.is_empty() {
        return Err("ChangeSignature call_site_updates entry requires file, old_call, and new_call")
      }
      let c_owner_pkg = path_parent(cfile)
      let old_call = if rename_transforms.is_empty() {
        raw_old_call
      } else {
        apply_scoped_rename_transforms(raw_old_call, c_owner_pkg, rename_transforms, wt=Some(wt))
      }
      let new_call = if rename_transforms.is_empty() {
        raw_new_call
      } else {
        apply_scoped_rename_transforms(raw_new_call, c_owner_pkg, rename_transforms, wt=Some(wt))
      }
      let cur_text = match staged_files.get(cfile) {
        Some(s) => s
        None => {
          let cf_abs = path_join(wt, cfile)
          match read_file_str(cf_abs) {
            Ok(s) => s
            Err(_) => return Err("ChangeSignature call_site_updates file not found: \{cfile}")
          }
        }
      }
      if !cur_text.contains(old_call) {
        return Err("ChangeSignature call_site_updates old_call not found in \{cfile}: \{old_call}")
      }
      staged_files[cfile] = str_replace_first(cur_text, old_call, new_call)
      modified.push(cfile)
    }
    let mut write_err : String? = None
    staged_files.each((rel_p, content) => {
      if write_err is None {
        match write_file_str_atomic(path_join(wt, rel_p), content) {
          Ok(_) => ()
          Err(e) => write_err = Some(e)
        }
      }
    })
    match write_err {
      Some(e) => return Err(e)
      None => return Ok(dedup_sorted(modified))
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
      apply_scoped_rename_transforms(raw_repl, owner_pkg, rename_transforms, wt=Some(wt))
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
        if old_text.is_empty() {
          return Err("ReplaceFileRegion old_text must be non-empty in \{rel_file}")
        } else if text.contains(old_text) {
          str_replace_first(text, old_text, repl)
        } else if !rename_transforms.is_empty() {
          let old_t = apply_scoped_rename_transforms(
            old_text,
            owner_pkg,
            rename_transforms,
            wt=Some(wt),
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
            if a_start.is_empty() || a_end.is_empty() {
              return Err("ReplaceFileRegion anchor_start and anchor_end must be non-empty in \{rel_file}")
            }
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
          _ =>
            // Gap 47: fail closed instead of silently overwriting the whole existing file
            // when neither old_text nor anchor_start+anchor_end is supplied!
            if jget_bool(op, "allow_whole_file").unwrap_or(false) {
              repl
            } else {
              return Err(
                "ReplaceFileRegion on existing file \{rel_file} requires old_text, anchor_start+anchor_end, or explicit allow_whole_file=true",
              )
            }
        }
    }
    match write_file_str_atomic(full, updated) {
      Ok(_) => return Ok([rel_file])
      Err(e) => return Err(e)
    }
  }

  if kind == "ExtractFunction" {
    let rel_file = jget_str_or(op, "file", "")
    let raw_old_expr = {
      let e1 = jget_str_or(op, "old_text", "")
      if !e1.is_empty() { e1 } else { jget_str_or(op, "expr", "") }
    }
    let raw_call_repl = jget_str_or(op, "call_replacement", "")
    let raw_new_fn = jget_str_or(op, "new_fn_code", "")
    if rel_file.is_empty() ||
      raw_old_expr.is_empty() ||
      raw_call_repl.is_empty() ||
      raw_new_fn.is_empty() {
      return Err(
        "ExtractFunction requires file, old_text, call_replacement, new_fn_code",
      )
    }
    let owner_pkg = path_parent(rel_file)
    let old_expr = if rename_transforms.is_empty() {
      raw_old_expr
    } else {
      apply_scoped_rename_transforms(raw_old_expr, owner_pkg, rename_transforms, wt=Some(wt))
    }
    let call_repl = if rename_transforms.is_empty() {
      raw_call_repl
    } else {
      apply_scoped_rename_transforms(raw_call_repl, owner_pkg, rename_transforms, wt=Some(wt))
    }
    let new_fn = if rename_transforms.is_empty() {
      raw_new_fn
    } else {
      apply_scoped_rename_transforms(raw_new_fn, owner_pkg, rename_transforms, wt=Some(wt))
    }
    let full = path_join(wt, rel_file)
    let text = match read_file_str(full) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    // Gap 47: scope replacement to enclosing_symbol when supplied and reject ambiguous
    // multi-match replacements unless occurrence (1-based) is specified.
    let (region_start, region_end) = match jget_str(op, "enclosing_symbol") {
      Some(enc_sym) =>
        if !enc_sym.is_empty() {
          match resolve_edit_fn(wt, enc_sym, rename_transforms, repo, target_revision) {
            Ok((loc, _)) if loc.file_rel == rel_file => (loc.brace_idx, loc.end_idx + 1)
            Ok(_) => return Err("ExtractFunction file does not contain " + enc_sym)
            Err(e) => return Err("ExtractFunction enclosing_symbol not found: \{e}")
          }
        } else {
          (0, text.length())
        }
      None => (0, text.length())
    }
    let region = substr(text, region_start, region_end)
    let occs = @edit.find_all_occurrences(region, old_expr)
    if occs.is_empty() {
      return Err("ExtractFunction old_text not found in \{rel_file}")
    }
    let chosen_idx = match jget_int(op, "occurrence") {
      Some(occ_1based) =>
        if occ_1based < 1 || occ_1based > occs.length() {
          return Err(
            "ExtractFunction occurrence \{occ_1based} out of range (found \{occs.length()}) in \{rel_file}",
          )
        } else {
          occs[occ_1based - 1]
        }
      None =>
        if occs.length() > 1 {
          return Err(
            "ExtractFunction old_text is ambiguous (found \{occs.length()} occurrences) in \{rel_file}; specify enclosing_symbol or occurrence",
          )
        } else {
          occs[0]
        }
    }
    let abs_match = region_start + chosen_idx
    let replaced = (
      substr(text, 0, abs_match) +
      call_repl +
      substr(text, abs_match + old_expr.length(), text.length())
    ).trim_end().to_owned()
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
/// Gap S16: Return true when `rel_path` falls under a SIM-governed workflow/spec/tool path.
pub fn is_sim_governed_path(rel_path : String) -> Bool {
  let mut p = rel_path.trim().to_owned()
  while p.has_prefix("./") {
    p = substr(p, 2, p.length())
  }
  p.has_prefix("llm-wiki/") ||
  p.has_prefix("spec/") ||
  p.has_prefix("scripts/") ||
  p.has_prefix("libs/mars/") ||
  p.has_prefix("libs/cells/") ||
  p == "docs/WIKI-LLM-WORKFLOW.md"
}

///|
/// Gap QS3: Compute exact sorted `changed_files` by diffing the actual base commit
/// against the post-`moon info` materialized `validated_tree` so regenerated
/// `pkg.generated.mbti` files are ALWAYS included and match `git show --stat HEAD`.
fn compute_tree_diff_changed_files(
  repo : String,
  base_rev : String,
  validated_tree_opt : String?,
  fallback_paths : Array[String],
) -> Array[String] {
  if has_git_repo(repo) {
    match validated_tree_opt {
      Some(vt) if !vt.is_empty() => {
        let base_ref = if base_rev.has_prefix("rev:") {
          substr(base_rev, 4, base_rev.length())
        } else if base_rev.is_empty() {
          "HEAD"
        } else {
          base_rev
        }
        match git_run_ok(repo, ["diff", "--name-only", base_ref, vt]) {
          Ok(diff_out) => {
            let out : Array[String] = []
            for ln in split_lines(diff_out) {
              let t = ln.trim().to_owned()
              if !t.is_empty() {
                out.push(t)
              }
            }
            if !out.is_empty() {
              return dedup_sorted(out)
            }
          }
          Err(_) => ()
        }
      }
      _ => ()
    }
  }
  dedup_sorted(fallback_paths)
}

///|
pub fn cmd_propose(
  repo : String,
  base_arg : String?,
  plan_path : String,
  sim_id? : String? = None,
  require_sim_id? : Bool? = None,
  cell_hub? : String? = None,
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
  let eff_sim_id : String? = match sim_id {
    Some(s) => {
      let t = s.trim().to_owned()
      if t.is_empty() { None } else { Some(t) }
    }
    None =>
      match jget_str(plan_raw, "sim_id") {
        Some(s) => {
          let t = s.trim().to_owned()
          if t.is_empty() { None } else { Some(t) }
        }
        None => None
      }
  }
  let enforce_sim_id = match require_sim_id {
    Some(b) => b
    None => get_env_or("SELUNE_REQUIRE_SIM_ID", "").trim().to_owned() == "1"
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
  let eff_cell_hub = resolve_cell_hub(repo, cell_hub)
  let mut provisioned_cell : CellProvisioned? = None
  let wt = match eff_cell_hub {
    Some(hub) if has_git_repo(repo) =>
      match provision_worktree_cell(repo, hub, cand_id, base) {
        Ok(cp) => {
          provisioned_cell = Some(cp)
          cp.cell_path
        }
        Err(e) => return Err(e)
      }
    _ => {
      let plain_wt = path_join(adir, "worktrees/\{safe_filename_id(cand_id)}")
      match extract_git_tree_to_dir(repo, base, plain_wt) {
        Ok(_) => plain_wt
        Err(e) => return Err(e)
      }
    }
  }

  let changed_raw : Array[String] = []
  for op in operations {
    match apply_operation(wt, op, repo=Some(repo), target_revision=Some(base)) {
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
  let sim_governed_files : Array[String] = []
  for cf in changed_files {
    if is_sim_governed_path(cf) {
      sim_governed_files.push(cf)
    }
  }
  if !sim_governed_files.is_empty() && eff_sim_id is None && enforce_sim_id {
    match provisioned_cell {
      Some(cp) => abandon_and_reclaim_cell(cp.hub_dir, cp.cell_id, "sim_id_required")
      None => ignore(rmtree(wt))
    }
    return Err(
      "sim_id_required: editing SIM-governed paths (" +
      join_strings(sim_governed_files, ", ") +
      ") requires --sim-id <id|new> when SELUNE_REQUIRE_SIM_ID=1",
    )
  }
  let sim_warning : String? = if !sim_governed_files.is_empty() &&
    eff_sim_id is None {
    Some(
      "Editing SIM-governed paths (" +
      join_strings(sim_governed_files, ", ") +
      ") without --sim-id <id|new>",
    )
  } else {
    None
  }
  let mbti_changed = collect_changed_mbti_paths(repo, base, wt)
  let staged_raw = changed_files.copy()
  for mp in mbti_changed {
    staged_raw.push(mp)
  }
  let staged_paths = dedup_sorted(staged_raw)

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
  // Gap QS3: Compute `changed_files` from actual git diff against post-`moon info` validated_tree!
  let final_changed_files = compute_tree_diff_changed_files(
    repo,
    base,
    validated_tree,
    staged_paths,
  )
  // Keep `changed_pkgs` scoped to semantically edited packages so untouched packages hit evidence_cache!
  let pkgs_raw : Array[String] = []
  for f in changed_files {
    let pd = path_parent(f)
    if !pd.is_empty() && pd != "." {
      pkgs_raw.push(pd)
    }
  }
  let changed_pkgs = dedup_sorted(pkgs_raw)
  let cell_commit_opt : String? = match provisioned_cell {
    Some(cp) =>
      match commit_cell_changes(cp.hub_dir, cp.cell_path, "selune propose \{cand_id}") {
        Ok(coid) => Some(coid)
        Err(e) => {
          abandon_and_reclaim_cell(cp.hub_dir, cp.cell_id, "propose_commit_failed")
          return Err(e)
        }
      }
    None => None
  }
  let definitions = derive_candidate_definitions(wt, operations, final_changed_files)
  let vt_json = match validated_tree {
    Some(t) => jstr(t)
    None => jnull()
  }

  let cand_fields : Array[(String, Json)] = [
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
    ("changed_files", jstr_arr(final_changed_files)),
    ("changed_packages", jstr_arr(changed_pkgs)),
    ("worktree", jstr(wt)),
    ("status", jstr("proposed")),
    ("created_at_ms", jint64(now_ms())),
  ]
  match jget(plan_raw, "reviewer_token") {
    Some(rt) => cand_fields.push(("reviewer_token", rt))
    None => ()
  }
  match provisioned_cell {
    Some(cp) => {
      cand_fields.push(("cell_hub", jstr(cp.hub_dir)))
      cand_fields.push(("cell_id", jstr(cp.cell_id)))
      cand_fields.push(("cell_state", jstr("created")))
      match cell_commit_opt {
        Some(coid) => cand_fields.push(("cell_commit", jstr(coid)))
        None => ()
      }
    }
    None => ()
  }
  match eff_sim_id {
    Some(sid) => cand_fields.push(("sim_id", jstr(sid)))
    None => ()
  }
  if !sim_governed_files.is_empty() {
    cand_fields.push(("sim_governed_paths", jstr_arr(sim_governed_files)))
  }
  match sim_warning {
    Some(w) => cand_fields.push(("sim_warning", jstr(w)))
    None => ()
  }
  let cand_record = jobj(cand_fields)
  match sqlite_save_candidate(repo, cand_record) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let out_fields : Array[(String, Json)] = [
    ("candidate_id", jstr(cand_id)),
    ("base", jstr(base)),
    ("closure_digest", jstr(overall_closure)),
    ("validated_tree", vt_json),
    ("changed_files", jstr_arr(final_changed_files)),
    ("changed_packages", jstr_arr(changed_pkgs)),
    ("operations_count", jint(operations.length())),
    ("read_set_count", jint(read_set.length())),
    ("status", jstr("proposed")),
  ]
  match provisioned_cell {
    Some(cp) => {
      out_fields.push(("cell_hub", jstr(cp.hub_dir)))
      out_fields.push(("cell_id", jstr(cp.cell_id)))
      out_fields.push(("cell_state", jstr("created")))
      out_fields.push(("worktree", jstr(cp.cell_path)))
    }
    None => ()
  }
  match eff_sim_id {
    Some(sid) => out_fields.push(("sim_id", jstr(sid)))
    None => ()
  }
  if !sim_governed_files.is_empty() {
    out_fields.push(("sim_governed_paths", jstr_arr(sim_governed_files)))
  }
  match sim_warning {
    Some(w) => out_fields.push(("sim_warning", jstr(w)))
    None => ()
  }
  Ok(jobj(out_fields))
}

///|
/// Immutable Evidence Store & Append-Only Lifecycle Events in SQLite (P0-05, Gap 13 / D4)
pub fn append_evidence_event(repo : String, entries : Array[(String, Json)]) -> Unit {
  ignore(ensure_agentic_dir(repo))
  let m : Map[String, Json] = Map([])
  for p in entries {
    m[p.0] = p.1
  }
  if m.get("ts_ms") is None {
    m["ts_ms"] = jint64(now_ms())
  }
  sqlite_append_evidence_event(repo, Json::object(m))
}

///|
pub fn load_evidence_events(
  repo : String,
) -> (Map[String, String], Map[String, String]) {
  load_evidence_events_mode(repo, false)
}

///|
fn load_evidence_events_mode(
  repo : String,
  read_only : Bool,
) -> (Map[String, String], Map[String, String]) {
  if !read_only {
    ignore(ensure_agentic_dir(repo))
  }
  let landed : Map[String, String] = Map([])
  let superseded : Map[String, String] = Map([])
  for e in sqlite_list_evidence_events_mode(repo, read_only) {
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
  (landed, superseded)
}

///|
/// Pure-MoonBit RFC 2104 HMAC-SHA256 for CLI evidence attestations (Gap 56),
/// matching `libs/evidence/crypto_util.mbt`.
fn hmac_sha256_bytes_cli(key : Bytes, message : Bytes) -> FixedArray[Byte] {
  let block_size = 64
  let key_block : FixedArray[Byte] = FixedArray::make(block_size, b'\x00')
  if key.length() > block_size {
    let kh = @crypto.sha256(key)
    for i = 0; i < kh.length(); i = i + 1 {
      key_block[i] = kh[i]
    }
  } else {
    for i = 0; i < key.length(); i = i + 1 {
      key_block[i] = key[i]
    }
  }
  let inner_buf : Array[Byte] = Array(capacity=block_size + message.length())
  for i = 0; i < block_size; i = i + 1 {
    inner_buf.push((key_block[i].to_int() ^ 0x36).to_byte())
  }
  for i = 0; i < message.length(); i = i + 1 {
    inner_buf.push(message[i])
  }
  let inner_hash = @crypto.sha256(Bytes::from_array(inner_buf))
  let outer_buf : Array[Byte] = Array(capacity=block_size + inner_hash.length())
  for i = 0; i < block_size; i = i + 1 {
    outer_buf.push((key_block[i].to_int() ^ 0x5c).to_byte())
  }
  for i = 0; i < inner_hash.length(); i = i + 1 {
    outer_buf.push(inner_hash[i])
  }
  @crypto.sha256(Bytes::from_array(outer_buf))
}

///|
fn constant_time_eq_str(a : String, b : String) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Resolve the symmetric HMAC-SHA256 signing key for local CLI evidence attestations (Gap 56).
/// Prefers `AGENTIC_EVIDENCE_HMAC_KEY`, then `<repo>/.agentic/keys/evidence_hmac.key`
/// (auto-provisioned if absent), falling back to a deterministic local key when stateless.
pub fn resolve_evidence_hmac_key(repo : String?) -> Bytes {
  resolve_evidence_hmac_key_mode(repo, false)
}

///|
fn resolve_evidence_hmac_key_mode(repo : String?, read_only : Bool) -> Bytes {
  let env_key = get_env_or("AGENTIC_EVIDENCE_HMAC_KEY", "").trim().to_owned()
  if !env_key.is_empty() {
    return @utf8.encode(env_key)
  }
  match repo {
    Some(r) =>
      if !r.is_empty() {
        let key_file = if read_only {
          path_join(r, ".agentic/keys/evidence_hmac.key")
        } else {
          let adir = ensure_agentic_dir(r)
          let keys_dir = path_join(adir, "keys")
          ignore(mkdir_p(keys_dir))
          path_join(keys_dir, "evidence_hmac.key")
        }
        if is_file_follow(key_file) {
          match read_file_str(key_file) {
            Ok(s) => {
              let trimmed = s.trim().to_owned()
              if !trimmed.is_empty() {
                return @utf8.encode(trimmed)
              }
            }
            Err(_) => ()
          }
        }
        if read_only {
          return @utf8.encode("selune-local-evidence-mac/v1")
        }
        let generated = sha256_str_hex(
          "selune-evidence-key/v1|" +
          realpath_or(r) +
          "|" +
          now_ns().to_string() +
          "|" +
          get_pid().to_string(),
        )
        ignore(write_file_str_atomic(key_file, generated + "\n"))
        return @utf8.encode(generated)
      }
    None => ()
  }
  @utf8.encode("selune-local-evidence-mac/v1")
}

///|
/// Gap 10: Extract the exact 9-field canonical `moonbit-evidence/1` core object whose
/// sorted-key JSON SHA-256 matches `libs/evidence::EvidenceRecord::verify_integrity` byte-for-byte:
/// assumptions, claim, limits, method, receipt_digest, result, schema, subject, toolchain_digest.
pub fn evidence_core_object(ev : Json) -> Json {
  let core_keys = [
    "assumptions",
    "claim",
    "limits",
    "method",
    "receipt_digest",
    "result",
    "schema",
    "subject",
    "toolchain_digest",
  ]
  let entries : Array[(String, Json)] = []
  match ev {
    Object(m) =>
      for k in core_keys {
        match m.get(k) {
          Some(v) =>
            if k == "limits" {
              // Omit null memory_mb so canonical JSON matches libs/evidence::EvidenceLimits::to_canonical_json
              match v {
                Object(lm) => {
                  let lim_entries : Array[(String, Json)] = []
                  lm.each((lk, lv) => {
                    if lk == "memory_mb" && lv is Null {
                      ()
                    } else {
                      lim_entries.push((lk, lv))
                    }
                  })
                  entries.push((k, jobj(lim_entries)))
                }
                _ => entries.push((k, v))
              }
            } else {
              entries.push((k, v))
            }
          None => ()
        }
      }
    _ => ()
  }
  jobj(entries)
}

///|
/// Compute schema-compliant keyed HMAC-SHA256 `attestation` object for an evidence record (Gap 56).
pub fn sign_evidence_attestation(
  ev_core : Json,
  ev_id : String,
  key : Bytes,
) -> Json {
  let statement_digest = "sha256:" +
    sha256_str_hex("in-toto/slsa/v1|" + ev_id + "|" + canonical_json(ev_core))
  let pae = @utf8.encode("DSSEv1|" + ev_id + "|" + statement_digest)
  let sig_hex = @crypto.bytes_to_hex_string(hmac_sha256_bytes_cli(key, pae))
  jobj([
    ("predicate_type", jstr("https://slsa.dev/provenance/v1")),
    ("builder_id", jstr("https://moonbit.agentic/bwrap-sandbox/v1")),
    ("digest", jstr(statement_digest)),
    ("signature_hex", jstr(sig_hex)),
  ])
}

///|
/// Verify the keyed HMAC-SHA256 `attestation` MAC on an evidence record in constant time (Gap 56).
pub fn verify_evidence_attestation_mac(repo : String, ev : Json) -> Bool {
  verify_evidence_attestation_mac_mode(repo, ev, false)
}

///|
fn verify_evidence_attestation_mac_mode(
  repo : String,
  ev : Json,
  read_only : Bool,
) -> Bool {
  let ev_id = jget_str_or(ev, "evidence_id", "")
  if ev_id.is_empty() {
    return false
  }
  let att = match jget(ev, "attestation") {
    Some(Object(a)) => Json::object(a)
    _ => return false
  }
  let got_digest = jget_str_or(att, "digest", "")
  let got_sig = jget_str_or(att, "signature_hex", "")
  if got_digest.is_empty() || got_sig.is_empty() {
    return false
  }
  let core = evidence_core_object(ev)
  let expected_digest = "sha256:" +
    sha256_str_hex("in-toto/slsa/v1|" + ev_id + "|" + canonical_json(core))
  if !constant_time_eq_str(got_digest, expected_digest) {
    return false
  }
  let key = resolve_evidence_hmac_key_mode(Some(repo), read_only)
  let pae = @utf8.encode("DSSEv1|" + ev_id + "|" + expected_digest)
  let expected_sig = @crypto.bytes_to_hex_string(hmac_sha256_bytes_cli(key, pae))
  constant_time_eq_str(got_sig, expected_sig)
}

///|
pub fn verify_immutable_evidence_id(ev : Json) -> Bool {
  let ev_id = jget_str_or(ev, "evidence_id", "")
  let core = evidence_core_object(ev)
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
  repo? : String? = None,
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
  // Exact 9-field core matching `libs/evidence::EvidenceRecord::verify_integrity` (Gap 10)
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
  ]
  let core = jobj(core_entries)
  let dig = sha256_str_hex(canonical_json(core))
  let ev_id = "ev:sha256:" + dig
  ignore(@cproofs.id_prefix_invariant(4, 10, dig.length(), ev_id.length()))
  let full_entries = core_entries.copy()
  full_entries.push(("evidence_id", jstr(ev_id)))
  full_entries.push(("cacheable", jbool(is_cacheable)))
  full_entries.push(("superseded", jbool(false)))
  full_entries.push(("superseded_by", jnull()))
  match cache_key {
    Some(ck) =>
      if !ck.is_empty() {
        let full_ck = if ck.has_prefix("sha256:") { ck } else { "sha256:" + ck }
        full_entries.push(("cache_key", jstr(full_ck)))
      }
    None => ()
  }
  let att = sign_evidence_attestation(core, ev_id, resolve_evidence_hmac_key(repo))
  full_entries.push(("attestation", att))
  Ok(jobj(full_entries))
}

///|
pub fn save_immutable_evidence(repo : String, ev : Json) -> Result[Unit, String] {
  ignore(ensure_agentic_dir(repo))
  if !verify_immutable_evidence_id(ev) {
    return Err("evidence_id hash mismatch before save")
  }
  let ev_id = jget_str_or(ev, "evidence_id", "")
  let to_save = match jget(ev, "attestation") {
    Some(Object(_)) => ev
    _ => {
      let m : Map[String, Json] = Map([])
      match ev {
        Object(om) => om.each((k, v) => m[k] = v)
        _ => ()
      }
      m["attestation"] = sign_evidence_attestation(
        evidence_core_object(ev),
        ev_id,
        resolve_evidence_hmac_key(Some(repo)),
      )
      Json::object(m)
    }
  }
  sqlite_save_evidence(repo, to_save)
}

///|
pub fn load_all_evidence(repo : String) -> Array[Json] {
  ignore(ensure_agentic_dir(repo))
  sqlite_load_all_evidence(repo)
}

///|
pub fn cmd_evidence(repo : String, subj : String) -> Json {
  cmd_evidence_mode(repo, subj, false)
}

///|
fn cmd_evidence_mode(repo : String, subj : String, read_only : Bool) -> Json {
  let all_ev = if read_only {
    sqlite_load_all_evidence_mode(repo, true)
  } else {
    load_all_evidence(repo)
  }
  let (landed_map, superseded_map) = load_evidence_events_mode(repo, read_only)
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
        (
          "attestation_mac_valid",
          jbool(verify_evidence_attestation_mac_mode(repo, rec, read_only)),
        ),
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
) -> (Map[String, String], (Int, Int, Int, Int)?) {
  let outcomes : Map[String, String] = Map([])
  let mut summary : (Int, Int, Int, Int)? = None
  for raw_ln in split_lines(test_out) {
    let s = raw_ln.trim().to_owned()
    if s.has_prefix("Total tests:") {
      // Total tests: N, passed: P, failed: F. (rc1)
      // Total tests: N, passed: P, failed: F, unsupported: U (rc2).
      // Unsupported is reported in the summary, never counted as passed.
      let p_idx = str_find(s, "passed:")
      let f_idx = str_find(s, "failed:")
      let u_idx = str_find(s, "unsupported:")
      if p_idx > 0 && f_idx > p_idx {
        let tot_s = substr(s, 12, str_find(s, ",", start=12)).trim().to_owned()
        let pas_s = substr(s, p_idx + 7, str_find(s, ",", start=p_idx)).trim().to_owned()
        let fail_end = if u_idx > f_idx {
          str_find(s, ",", start=f_idx)
        } else {
          let dot = str_find(s, ".", start=f_idx)
          if dot > f_idx { dot } else { s.length() }
        }
        let fai_s = substr(s, f_idx + 7, fail_end).trim().to_owned()
        let uns_s = if u_idx > f_idx {
          let u_end = {
            let dot = str_find(s, ".", start=u_idx)
            if dot > u_idx { dot } else { s.length() }
          }
          substr(s, u_idx + 12, u_end).trim().to_owned()
        } else {
          "0"
        }
        match (
          parse_int_opt(tot_s),
          parse_int_opt(pas_s),
          parse_int_opt(fai_s),
          parse_int_opt(uns_s),
        ) {
          (Some(t), Some(p), Some(f), Some(u)) => summary = Some((t, p, f, u))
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
          if st_tok == "ok" || st_tok == "failed" || st_tok == "skipped" || st_tok == "unsupported" {
            outcomes["\{rel_file}\u0000\{tname}"] = if st_tok == "ok" {
              "passed"
            } else {
              st_tok
            }
          }
        }
      } else {
        let st_tok = split_char(tail, ' ')[0]
        if st_tok == "ok" || st_tok == "failed" || st_tok == "skipped" || st_tok == "unsupported" {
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
/// Collect all `.mars` ledger files (`obligations.mars`, `*.mars`) in `root`.
fn collect_mars_files(root : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(
    root,
    [".git", ".agentic", "_build", ".mooncakes", "held_out_tests"],
    entries,
  )
  for item in entries {
    let (abs_f, rel, kind) = item
    if kind == 1 && (rel.has_suffix(".mars") || path_basename(rel) == "obligations.mars") {
      match read_file_str(abs_f) {
        Ok(txt) => out[rel] = txt
        Err(_) => ()
      }
    }
  }
  out
}

///|
/// Block kinds of a MARS 1.0 ledger that carry normative content and must not be
/// deleted, renamed or replaced by another kind.
fn is_mars1_protected_kind(kind : String) -> Bool {
  kind == "requirement" ||
  kind == "statement" ||
  kind == "assumption" ||
  kind == "policy"
}

///|
/// Rank of a MARS 1.0 `priority` value. Anything other than `MAY` or `SHOULD`
/// ranks as `MUST`, which is also the checker default when the field is absent.
fn mars_priority_rank(p : String) -> Int {
  match p {
    "MAY" => 1
    "SHOULD" => 2
    _ => 3
  }
}

///|
fn mars_priority_name(rank : Int) -> String {
  match rank {
    1 => "MAY"
    2 => "SHOULD"
    _ => "MUST"
  }
}

///|
/// Weakest `priority` declared in a parsed MARS 1.0 block (MUST when absent).
fn mars1_block_priority(b : @marsyn.Block) -> Int {
  let mut rank = 3
  for f in b.fields {
    if f.key == "priority" && f.raw_args.length() > 0 {
      let r = mars_priority_rank(f.raw_args[0])
      if r < rank {
        rank = r
      }
    }
  }
  rank
}

///|
/// Field kinds that state what a MARS 1.0 block claims or proves: the EARS and
/// policy clauses, laws, structure fields, dependency rebinds, subjects, conclusions, Lean and cited
/// propositions, the instantiation, scope and fidelity. Removing or changing
/// one changes the obligation. Notes, owners and other metadata are not listed.
fn is_mars1_clause_key(key : String) -> Bool {
  match key {
    "THE" | "LAW" | "BY" | "FIELD" | "rebinds" | "subject" | "conclusion" | "lean"
    | "cites" | "instantiation" | "scope" | "fidelity" => true
    _ => false
  }
}

///|
/// Field kinds that add hypotheses or trusted base to a MARS 1.0 block. Adding,
/// removing or changing one changes what the obligation assumes.
fn is_mars1_premise_key(key : String) -> Bool {
  match key {
    "WHERE" | "GIVEN" | "USES" | "USING" | "trust" | "drop" => true
    _ => false
  }
}

///|
/// Proof-relevant fields of a parsed block as (key, argument list) pairs. The
/// argument lists are compared element by element, never joined into one string.
fn mars1_fields_where(
  b : @marsyn.Block,
  pred : (String) -> Bool,
) -> Array[(String, Array[String])] {
  let out : Array[(String, Array[String])] = []
  for f in b.fields {
    if pred(f.key) {
      out.push((f.key, f.raw_args))
    }
  }
  out
}

///|
fn mars1_field_text(f : (String, Array[String])) -> String {
  let (key, args) = f
  let sb = StringBuilder()
  sb.write_string(key)
  sb.write_string(" [")
  for i, a in args {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string("\"\{a}\"")
  }
  sb.write_string("]")
  sb.to_string()
}

///|
/// Remove one structurally equal copy of `f` from `pool`; false when absent.
fn mars1_take_field(
  pool : Array[(String, Array[String])],
  f : (String, Array[String]),
) -> Bool {
  let (key, args) = f
  for i, p in pool {
    let (pk, pa) = p
    if pk == key && pa == args {
      ignore(pool.remove(i))
      return true
    }
  }
  false
}

///|
fn mars1_status(b : @marsyn.Block) -> Array[String] {
  for f in b.fields {
    if f.key == "status" {
      return f.raw_args
    }
  }
  []
}

///|
/// First parse error of a MARS 1.0 document, or "" when it parses cleanly.
fn mars1_parse_error(doc : @marsyn.MarsDocument) -> String {
  if doc.lang_version != "1.0" {
    return "not a MARS 1.0 ledger"
  }
  for d in doc.diagnostics {
    if d.severity == "error" {
      return "\{d.code} at line \{d.span.line}: \{d.message}"
    }
  }
  ""
}

///|
fn mars1_finding(rule : String, rel : String, detail : String) -> Json {
  jobj([("rule", jstr(rule)), ("file", jstr(rel)), ("detail", jstr(detail))])
}

///|
/// Compare a MARS 1.0 ledger with its candidate through the MARS parser, so the
/// gate sees the same blocks as `mars check` whatever the layout (indentation,
/// tabs, trailing `--` comments). Fails closed when the candidate does not
/// parse. Each protected block in the base must survive with the same kind and
/// ID and status, without a weaker priority, with every clause it had, and with
/// the same premises.
/// Legacy (non-MARS-1.0) ledgers are left to `inspect_mars_ledger`.
fn check_mars1_ledger(
  rel : String,
  btxt : String,
  ctxt : String,
  findings : Array[Json],
) -> Unit {
  if btxt == ctxt {
    return
  }
  let bdoc = @marsyn.parse_mars(rel, btxt)
  if bdoc.lang_version != "1.0" {
    return
  }
  let cdoc = @marsyn.parse_mars(rel, ctxt)
  let parse_error = mars1_parse_error(cdoc)
  if !parse_error.is_empty() {
    findings.push(
      mars1_finding(
        "mars_parse_failed",
        rel,
        "Candidate MARS ledger does not parse; the gate fails closed: \{parse_error}",
      ),
    )
  }
  for b in bdoc.blocks {
    if !is_mars1_protected_kind(b.kind) {
      continue
    }
    let same_id = cdoc.blocks.filter(c => c.id == b.id)
    if same_id.is_empty() {
      findings.push(
        mars1_finding(
          "mars_obligation_deleted",
          rel,
          "Protected MARS \{b.kind} removed: \{b.id}",
        ),
      )
      continue
    }
    let b_rank = mars1_block_priority(b)
    let b_clauses = mars1_fields_where(b, is_mars1_clause_key)
    let b_premises = mars1_fields_where(b, is_mars1_premise_key)
    let b_status = mars1_status(b)
    for c in same_id {
      if c.kind != b.kind {
        findings.push(
          mars1_finding(
            "mars_spec_weakened",
            rel,
            "MARS block \{b.id} changed kind from \{b.kind} to \{c.kind}",
          ),
        )
        continue
      }
      if mars1_status(c) != b_status {
        findings.push(
          mars1_finding(
            "mars_status_tampering",
            rel,
            "MARS \{b.kind} \{b.id} status changed by hand",
          ),
        )
      }
      let c_rank = mars1_block_priority(c)
      if c_rank < b_rank {
        findings.push(
          mars1_finding(
            "mars_spec_weakened",
            rel,
            "MARS requirement \{b.id} priority downgraded from \{mars_priority_name(b_rank)} to \{mars_priority_name(c_rank)}",
          ),
        )
      }
      let c_clauses = mars1_fields_where(c, is_mars1_clause_key)
      for cl in b_clauses {
        if !mars1_take_field(c_clauses, cl) {
          findings.push(
            mars1_finding(
              "mars_spec_weakened",
              rel,
              "MARS \{b.kind} \{b.id} lost or changed clause: \{mars1_field_text(cl)}",
            ),
          )
        }
      }
      // Quantifier order is part of the proposition (ALL x SOME y differs from
      // SOME y ALL x), so FOR clauses are compared as an ordered sequence.
      if mars1_fields_where(c, k => k == "FOR") !=
        mars1_fields_where(b, k => k == "FOR") {
        findings.push(
          mars1_finding(
            "mars_spec_weakened",
            rel,
            "MARS \{b.kind} \{b.id} changed its FOR quantifiers or their order",
          ),
        )
      }
      let c_premises = mars1_fields_where(c, is_mars1_premise_key)
      for pr in b_premises {
        if !mars1_take_field(c_premises, pr) {
          findings.push(
            mars1_finding(
              "mars_spec_weakened",
              rel,
              "MARS \{b.kind} \{b.id} lost or changed premise: \{mars1_field_text(pr)}",
            ),
          )
        }
      }
      for pr in c_premises {
        findings.push(
          mars1_finding(
            "mars_spec_weakened",
            rel,
            "MARS \{b.kind} \{b.id} gained premise: \{mars1_field_text(pr)}",
          ),
        )
      }
    }
  }
}

///|
/// Parsed check for a ledger the candidate adds: a MARS 1.0 ledger must parse,
/// and none of its blocks may carry a hand-authored terminal status, whatever
/// the layout.
fn check_new_mars1_ledger(
  rel : String,
  ctxt : String,
  findings : Array[Json],
) -> Unit {
  let doc = @marsyn.parse_mars(rel, ctxt)
  // A file that opens with `mars` but no version is a broken MARS 1.0 ledger,
  // not a legacy one.
  if doc.lang_version == "" &&
    !doc.diagnostics.iter().any(d => d.code == "E_PARSE_MISSING_VERSION") {
    return
  }
  let parse_error = mars1_parse_error(doc)
  if !parse_error.is_empty() {
    findings.push(
      mars1_finding(
        "mars_parse_failed",
        rel,
        "New MARS ledger does not parse; the gate fails closed: \{parse_error}",
      ),
    )
  }
  for b in doc.blocks {
    let st = mars1_status(b)
    if st.contains("proved") || st.contains("passed") {
      findings.push(
        mars1_finding(
          "mars_status_tampering",
          rel,
          "New MARS ledger contains hand-authored terminal status in \{b.kind} \{b.id}",
        ),
      )
      break
    }
  }
}

///|
/// Parse obligation IDs and protected status/verdict lines from a `.mars` ledger.
/// Recognises the legacy `obligation`/`row`/`theorem` openers; MARS 1.0
/// blocks are compared through the MARS parser in `check_mars1_ledger`.
fn inspect_mars_ledger(src : String) -> (Array[String], Array[String], Int) {
  let obs : Array[String] = []
  let status_lines : Array[String] = []
  let mut scope = "<root>"
  for raw_ln in split_lines(src) {
    let ln = raw_ln.trim().to_owned()
    if ln.is_empty() || ln.has_prefix("#") || ln.has_prefix("//") {
      continue
    }
    let toks : Array[String] = []
    for p in split_char(ln, ' ') {
      let t = p.trim().to_owned()
      if !t.is_empty() {
        toks.push(t)
      }
    }
    if toks.length() >= 2 &&
      (toks[0] == "obligation" || toks[0] == "row" || toks[0] == "theorem") {
      let id_raw = toks[1]
      let id_clean = if id_raw.has_suffix("{") || id_raw.has_suffix(":") {
        substr(id_raw, 0, id_raw.length() - 1)
      } else {
        id_raw
      }
      if !id_clean.is_empty() {
        scope = id_clean
        obs.push(id_clean)
      }
    }
    if ln.has_prefix("status ") ||
      ln.has_prefix("status:") ||
      ln.has_prefix("status=") ||
      ln.has_prefix("verdict ") ||
      ln.has_prefix("verdict:") ||
      ln.has_prefix("verdict=") ||
      ln.contains("x-moonprove.status") ||
      ln.contains("verdict:") ||
      ln.contains("status:") {
      status_lines.push("\{scope}::\{ln}")
    }
  }
  let clause_count = count_word_occurrences(src, [
    "obligation",
    "property",
    "invariant",
    "requires",
    "ensures",
    "theorem",
  ])
  (dedup_sorted(obs), status_lines, clause_count)
}

///|
/// Gap 57: Enforce `obligations.mars` / `*.mars` tamper & weakening rules in `run_integrity_gate`:
/// blocks ledger deletion, obligation deletion, hand-editing of `status`/`verdict`/`x-moonprove.status`
/// fields, and weakening of specification clauses.
fn check_mars_ledger_integrity(
  base_root : String,
  cand_root : String,
  findings : Array[Json],
) -> Unit {
  let b_mars = collect_mars_files(base_root)
  let c_mars = collect_mars_files(cand_root)
  let b_keys : Array[String] = []
  b_mars.each((k, _v) => b_keys.push(k))
  sort_strings_lex(b_keys)
  for rel in b_keys {
    let btxt = b_mars.get(rel).unwrap_or("")
    match c_mars.get(rel) {
      None =>
        findings.push(
          jobj([
            ("rule", jstr("mars_ledger_deleted")),
            ("file", jstr(rel)),
            ("detail", jstr("Protected MARS obligation ledger deleted")),
          ]),
        )
      Some(ctxt) => {
        let (b_obs, b_status, b_clauses) = inspect_mars_ledger(btxt)
        let (c_obs, c_status, c_clauses) = inspect_mars_ledger(ctxt)
        for ob_id in b_obs {
          if !array_contains_str(c_obs, ob_id) {
            findings.push(
              jobj([
                ("rule", jstr("mars_obligation_deleted")),
                ("file", jstr(rel)),
                ("detail", jstr("Protected MARS obligation removed: \{ob_id}")),
              ]),
            )
          }
        }
        if b_status != c_status {
          findings.push(
            jobj([
              ("rule", jstr("mars_status_tampering")),
              ("file", jstr(rel)),
              (
                "detail",
                jstr(
                  "Candidate hand-edited protected status/verdict fields in MARS ledger",
                ),
              ),
            ]),
          )
        }
        check_mars1_ledger(rel, btxt, ctxt, findings)
        if c_clauses < b_clauses {
          findings.push(
            jobj([
              ("rule", jstr("mars_spec_weakened")),
              ("file", jstr(rel)),
              (
                "detail",
                jstr(
                  "MARS obligation/specification clauses dropped from \{b_clauses} to \{c_clauses}",
                ),
              ),
            ]),
          )
        }
      }
    }
  }
  // Also block newly added .mars files carrying hand-authored terminal proof verdicts
  let c_keys : Array[String] = []
  c_mars.each((k, _v) => c_keys.push(k))
  sort_strings_lex(c_keys)
  for rel in c_keys {
    if b_mars.get(rel) is None {
      let ctxt = c_mars.get(rel).unwrap_or("")
      check_new_mars1_ledger(rel, ctxt, findings)
      let (_, c_status, _) = inspect_mars_ledger(ctxt)
      for st_ln in c_status {
        if st_ln.contains("proved") || st_ln.contains("passed") {
          findings.push(
            jobj([
              ("rule", jstr("mars_status_tampering")),
              ("file", jstr(rel)),
              (
                "detail",
                jstr(
                  "New MARS ledger contains hand-authored terminal status/verdict field",
                ),
              ),
            ]),
          )
          break
        }
      }
    }
  }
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
/// Gap 12: Parse a spec-only reviewer token from inline JSON string, file path, or candidate JSON.
fn parse_policy_review_token_json(j : Json) -> @pol.ReviewToken? {
  match j {
    Object(_) => {
      let reviewer_id = jget_str_or(j, "reviewer_id", "")
      let scope_paths = jget_str_arr(j, "scope_paths")
      let spec_diff_digest = jget_str_or(j, "spec_diff_digest", "")
      let saw_implementation_diff = jget_bool(j, "saw_implementation_diff").unwrap_or(
        true,
      )
      let approved_weakening = jget_bool(j, "approved_weakening").unwrap_or(
        false,
      )
      let signature = jget_str_or(j, "signature", "")
      Some({
        reviewer_id,
        scope_paths,
        spec_diff_digest,
        saw_implementation_diff,
        approved_weakening,
        signature,
      })
    }
    _ => None
  }
}

///|
fn load_policy_review_token(
  raw_opt : String?,
  cand_token_opt : Json?,
) -> Result[@pol.ReviewToken?, String] {
  match raw_opt {
    Some(s) if !s.trim().is_empty() => {
      let t = s.trim().to_owned()
      let raw_json_str = if t.has_prefix("{") {
        t
      } else {
        match read_file_str(t) {
          Ok(fc) => fc
          Err(e) => return Err("Cannot read --reviewer-token \{t}: \{e}")
        }
      }
      let j = match parse_json_str(raw_json_str) {
        Ok(v) => v
        Err(e) => return Err("Invalid --reviewer-token JSON: \{e}")
      }
      match parse_policy_review_token_json(j) {
        Some(tok) => Ok(Some(tok))
        None => Err("Invalid --reviewer-token object")
      }
    }
    _ =>
      match cand_token_opt {
        Some(j) =>
          match parse_policy_review_token_json(j) {
            Some(tok) => Ok(Some(tok))
            None => Err("Invalid reviewer_token in candidate plan metadata")
          }
        None => Ok(None)
      }
  }
}

///|
fn load_policy_reviewer_trust(
  repo : String,
  keyring_opt : String?,
) -> @pol.ReviewerTrustConfig {
  let path_str = match keyring_opt {
    Some(p) if !p.trim().is_empty() => p.trim().to_owned()
    _ => {
      let env_p = get_env_or("SELUNE_REVIEWER_KEYRING_FILE", "").trim().to_owned()
      if !env_p.is_empty() {
        env_p
      } else {
        path_join(ensure_agentic_dir(repo), "keys/reviewer_keyring.json")
      }
    }
  }
  if path_str.is_empty() || !is_file_follow(path_str) {
    return { allowed_reviewers: [] }
  }
  let j = match read_json_file(path_str) {
    Ok(v) => v
    Err(_) => return { allowed_reviewers: [] }
  }
  let rev_obj : Map[String, Json] = match j {
    Object(root) =>
      match root.get("reviewers") {
        Some(Object(sub)) => sub
        _ => root
      }
    _ => return { allowed_reviewers: [] }
  }
  let allowed : Array[(String, String)] = []
  rev_obj.each((rid, v) => match v {
    String(sec) => if !rid.is_empty() && !sec.is_empty() { allowed.push((rid, sec)) }
    _ => ()
  })
  { allowed_reviewers: allowed }
}

///|
fn policy_violation_code(vk : @pol.ViolationKind) -> String {
  match vk {
    HeldOutProtected => "policy_held_out_protected"
    DeletedTest => "policy_deleted_test"
    SkippedTest => "policy_skipped_test"
    BroadenedSnapshot => "policy_broadened_snapshot"
    AddedProofAxiomatized => "policy_added_proof_axiomatized"
    ProofDisabled => "policy_proof_disabled"
    WeakenedContract => "policy_weakened_contract"
    OperatorOverloadCheat => "policy_operator_overload_cheat"
    WeakenedQuickcheck => "policy_weakened_quickcheck"
    ProtectedManifestModified => "policy_protected_manifest_modified"
    TestInventoryViolation => "policy_test_inventory_violation"
    UnauthorizedProtectedPath => "policy_unauthorized_protected_path"
    InvalidReviewAuthorization => "policy_invalid_review_authorization"
    WeakeningNotApproved => "policy_weakening_not_approved"
  }
}

///|
/// Gap 12: Run `libs/policy::evaluate_edit` across all modified files between `base_tmp` and `wt`.
fn run_policy_engine_checks(
  repo : String,
  base_tmp : String,
  wt : String,
  changed_files : Array[String],
  reviewer_token : @pol.ReviewToken?,
  trust : @pol.ReviewerTrustConfig,
  findings : Array[Json],
) -> Array[Json] {
  let decisions_out : Array[Json] = []
  // Unconditionally reject a tainted reviewer token (`saw_implementation_diff == true`)!
  match reviewer_token {
    Some(tok) =>
      if tok.saw_implementation_diff {
        findings.push(
          jobj([
            ("rule", jstr("policy_invalid_review_authorization")),
            ("file", jstr("")),
            (
              "detail",
              jstr(
                "Tainted reviewer token rejected: saw_implementation_diff=true violates spec-only review boundary",
              ),
            ),
          ]),
        )
      }
    None => ()
  }
  let require_spec_review = reviewer_token is Some(_) ||
    get_env_or("SELUNE_REQUIRE_SPEC_REVIEW", "").trim().to_owned() == "1"

  // Collect changed_files plus any modified source/test/spec/manifest files between base_tmp and wt
  let candidate_paths : Array[String] = changed_files.copy()
  for dir_root in [base_tmp, wt] {
    let ents : Array[(String, String, Int)] = []
    walk_tree_no_follow(
      dir_root,
      [".git", ".agentic", "_build", ".mooncakes"],
      ents,
    )
    for item in ents {
      if item.2 == 1 {
        let rel = item.1
        if rel.has_suffix(".mbt") ||
          rel.has_suffix(".mbtp") ||
          rel.has_suffix(".qnt") ||
          rel.has_suffix("moon.pkg") ||
          rel.has_suffix("moon.mod") ||
          rel.contains("__snapshot__") {
          candidate_paths.push(rel)
        }
      }
    }
  }
  let check_paths = dedup_sorted(candidate_paths)
  for rel in check_paths {
    let b_abs = path_join(base_tmp, rel)
    let c_abs = path_join(wt, rel)
    let b_txt = if is_file_follow(b_abs) {
      read_file_str(b_abs).unwrap_or("")
    } else {
      ""
    }
    let c_txt = if is_file_follow(c_abs) {
      read_file_str(c_abs).unwrap_or("")
    } else {
      ""
    }
    if b_txt == c_txt {
      continue
    }
    let dec = @pol.evaluate_edit(
      rel,
      b_txt,
      c_txt,
      token=reviewer_token,
      trust~,
      allow_additive_tests=true,
    )
    let viol_codes : Array[String] = []
    let mut blocked = false
    for v in dec.violations {
      let code = policy_violation_code(v.kind)
      match v.kind {
        UnauthorizedProtectedPath | ProtectedManifestModified =>
          if require_spec_review {
            blocked = true
            viol_codes.push(code)
            findings.push(
              jobj([
                ("rule", jstr(code)),
                ("file", jstr(rel)),
                ("detail", jstr(v.detail)),
              ]),
            )
          }
        _ => {
          blocked = true
          viol_codes.push(code)
          findings.push(
            jobj([
              ("rule", jstr(code)),
              ("file", jstr(rel)),
              ("detail", jstr(v.detail)),
            ]),
          )
        }
      }
    }
    decisions_out.push(
      jobj([
        ("file", jstr(rel)),
        ("allowed", jbool(!blocked)),
        ("protected", jbool(dec.classification.is_protected)),
        ("auth_status", jstr(dec.auth_status)),
        ("violations", jstr_arr(viol_codes)),
      ]),
    )
  }
  ignore(repo)
  decisions_out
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
  reviewer_token? : @pol.ReviewToken? = None,
  reviewer_trust? : @pol.ReviewerTrustConfig = { allowed_reviewers: [] },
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

  // Gap 45: isolate base/parent snapshot into a fresh private temp directory cleaned up after gate!
  let base_tmp = match mkdtemp(scratch_tmp_root(), "selune-base-cmp-") {
    Ok(d) => d
    Err(_) =>
      path_join(
        repo,
        ".agentic/worktrees/_base_cmp_\{substr(sha256_str_hex(base_rev), 0, 10)}_\{now_ns()}",
      )
  }
  ignore(extract_git_tree_to_dir(repo, base_rev, base_tmp))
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

  // Gap 57: check obligations.mars / *.mars files for deletion, weakening, or status/verdict tampering
  check_mars_ledger_integrity(base_tmp, wt, findings)
  // Gap 12: Invoke `libs/policy::evaluate_edit` across all modified files (checks #skip injection,
  // contract weakening, snapshot broadening, proof_axiomatized, operator cheats, spec-only reviewer tokens)!
  let policy_decisions = run_policy_engine_checks(
    repo,
    base_tmp,
    wt,
    changed_files,
    reviewer_token,
    reviewer_trust,
    findings,
  )
  ignore(rmtree(base_tmp))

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
    ("policy_engine", jstr("hoskinson/agentic_policy")),
    ("policy_decisions", jarr(policy_decisions)),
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
/// Gap 11: Deterministic >=1% seeded cache-hit sampling decision matching
/// `libs/cache::should_sample_hit` byte-for-byte.
pub fn should_sample_cache_hit(
  seed : Int64,
  hit_index : Int,
  cache_key : String,
  sample_rate_bps : Int,
) -> Bool {
  let eff_bps = if sample_rate_bps < 100 { 100 } else { sample_rate_bps }
  if eff_bps >= 10000 {
    return true
  }
  let preimage = @utf8.encode(
    seed.to_string() + ":" + hit_index.to_string() + ":" + cache_key,
  )
  let digest = @crypto.sha256(preimage)
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = (acc << 8) | digest[i].to_uint64()
  }
  (acc % 10000UL) < eff_bps.to_uint64()
}

///|
fn parse_int_or(raw : String, fallback : Int) -> Int {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return fallback
  }
  let mut neg = false
  let mut i = 0
  if s[0] == '-' {
    neg = true
    i = 1
  }
  if i >= s.length() {
    return fallback
  }
  let mut acc = 0
  while i < s.length() {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return fallback
    }
    acc = acc * 10 + (c - 48)
    i = i + 1
  }
  if neg { -acc } else { acc }
}

///|
fn parse_int64_or(raw : String, fallback : Int64) -> Int64 {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return fallback
  }
  let mut neg = false
  let mut i = 0
  if s[0] == '-' {
    neg = true
    i = 1
  }
  if i >= s.length() {
    return fallback
  }
  let mut acc = 0L
  while i < s.length() {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return fallback
    }
    acc = acc * 10L + (c - 48).to_int64()
    i = i + 1
  }
  if neg { -acc } else { acc }
}

///|
fn next_cache_sample_hit_index(repo : String) -> Int {
  sqlite_next_cache_sample_hit_index(repo)
}

///|
fn test_file_pkg_key(rel_file : String) -> String {
  let pd = path_parent(rel_file)
  if pd.is_empty() { "." } else { pd }
}

///|
/// Compute transitive package import map for `wt` (`pkg_key -> sorted imported pkg_keys`).
fn compute_wt_pkg_dep_graph(wt : String) -> Map[String, Array[String]] {
  let out : Map[String, Array[String]] = Map([])
  let mod_name = parse_moon_mod_name(wt)
  let pkgs = discover_packages(wt)
  for p in pkgs {
    let direct : Array[String] = []
    for imp in parse_pkg_imports(p.pkg_dir, mod_name) {
      direct.push(imp.0)
    }
    out[p.pkg_key] = dedup_sorted(direct)
  }
  out
}

///|
fn transitive_imported_pkgs(
  pkg_graph : Map[String, Array[String]],
  start_pkg : String,
) -> Array[String] {
  let visited : Map[String, Bool] = Map([])
  let queue : Array[String] = [start_pkg]
  visited[start_pkg] = true
  let mut qi = 0
  while qi < queue.length() {
    let cur = queue[qi]
    qi = qi + 1
    match pkg_graph.get(cur) {
      Some(deps) =>
        for d in deps {
          if visited.get(d) is None {
            visited[d] = true
            queue.push(d)
          }
        }
      None => ()
    }
  }
  let res : Array[String] = []
  visited.each((k, _v) => res.push(k))
  dedup_sorted(res)
}

///|
/// Gaps 3 & G4: Build before/after `@id.SymbolHandle` maps and run
/// `@id.compute_invalidation_plan` (and `@id.classify_change`) on the production
/// `agentic validate` / replay path to classify interface vs body-only edits and
/// select the exact set of affected test obligations!
pub fn compute_candidate_invalidation_plan(
  repo : String,
  base_rev : String,
  wt : String,
  changed_files : Array[String],
  changed_pkgs : Array[String],
  pkg_keys : Array[String],
) -> (Json, Array[String]) {
  let pkg_graph = compute_wt_pkg_dep_graph(wt)
  let fallback_affected = pkg_keys.copy()
  let base_snap = match load_or_publish_snapshot(repo, revision=Some(base_rev)) {
    Ok(s) => s
    Err(_) =>
      return (
        jobj([
          ("computed", jbool(false)),
          ("changed_interfaces", jarr([])),
          ("changed_bodies", jarr([])),
          ("recheck_dependents", jarr([])),
          ("unaffected_dependents", jarr([])),
          ("rerun_obligations", jstr_arr(fallback_affected)),
          ("unaffected_obligations", jarr([])),
        ]),
        fallback_affected,
      )
  }

  let before_map : Map[String, @id.SymbolHandle] = Map([])
  let defs_by_pkg : Map[String, Array[@id.LogicalDefId]] = Map([])
  for d in jget_arr(base_snap, "definitions") {
    let lid_s = jget_str_or(d, "logical_id", "")
    let if_s = jget_str_or(d, "interface_digest", "")
    let body_s = jget_str_or(d, "body_digest", "")
    let pk = jget_str_or(d, "package", ".")
    match
      (
        @id.LogicalDefId::parse(lid_s),
        @id.InterfaceDigest::parse(if_s),
        @id.BodyDigest::parse(body_s),
      ) {
      (Some(lid), Some(ifd), Some(bd)) => {
        before_map[lid.to_string()] = { logical: lid, interface: ifd, body: bd }
        match defs_by_pkg.get(pk) {
          Some(arr) => arr.push(lid)
          None => defs_by_pkg[pk] = [lid]
        }
      }
      _ => ()
    }
  }

  let reg_state = load_logical_id_registry(repo)
  let after_map : Map[String, @id.SymbolHandle] = Map([])
  let pkg_key_by_rel_dir : Map[String, String] = Map([])
  let wt_real = realpath_or(wt)
  for p in discover_packages(wt) {
    let rdir = path_relative_to(realpath_or(p.pkg_dir), wt_real).unwrap_or(".")
    pkg_key_by_rel_dir[rdir] = p.pkg_key
    let mbti_path = path_join(p.pkg_dir, "pkg.generated.mbti")
    let (mbti_entries, pkg_impls) = parse_mbti_entries(mbti_path)
    let mbti_sigs : Map[String, (String, String, String)] = Map([])
    let mbti_if_entries : Map[String, String] = Map([])
    mbti_entries.each((name, tuple) => {
      mbti_sigs[name] = (tuple.0, tuple.1, tuple.2)
      mbti_if_entries[name] = tuple.3
    })
    let (defs, _tspecs) = extract_mbt_definitions(
      wt,
      p.pkg_key,
      p.pkg_leaf,
      p.pkg_dir,
      mbti_sigs,
      registry=Some(reg_state.registry),
      trait_coherence_set=pkg_impls,
      mbti_if_entries~,
    )
    for d in defs {
      match
        (
          @id.LogicalDefId::parse(d.logical_id),
          @id.InterfaceDigest::parse(d.interface_digest),
          @id.BodyDigest::parse(d.body_digest),
        ) {
        (Some(lid), Some(ifd), Some(bd)) => {
          after_map[lid.to_string()] = { logical: lid, interface: ifd, body: bd }
          match defs_by_pkg.get(p.pkg_key) {
            Some(arr) => arr.push(lid)
            None => defs_by_pkg[p.pkg_key] = [lid]
          }
        }
        _ => ()
      }
    }
  }

  // Build reverse dependency map (dst -> [src]) from base_snap edges
  let rev_deps : Map[String, Array[@id.LogicalDefId]] = Map([])
  for e in jget_arr(base_snap, "edges") {
    let et = jget_str_or(e, "edge_type", "")
    if et == "CALLS" || et == "DEPENDS_ON" {
      let src_s = jget_str_or(e, "src", "")
      let dst_s = jget_str_or(e, "dst", "")
      match @id.LogicalDefId::parse(src_s) {
        Some(src_id) =>
          match rev_deps.get(dst_s) {
            Some(arr) => arr.push(src_id)
            None => rev_deps[dst_s] = [src_id]
          }
        None => ()
      }
    }
  }

  // Build one ObligationRef per package with its transitive package closure of LogicalDefIds
  let obligations : Array[@id.ObligationRef] = []
  for pk in pkg_keys {
    let closure_ids : Array[@id.LogicalDefId] = []
    let seen_lids : Map[String, Bool] = Map([])
    for dep_pk in transitive_imported_pkgs(pkg_graph, pk) {
      match defs_by_pkg.get(dep_pk) {
        Some(lids) =>
          for lid in lids {
            let ls = lid.to_string()
            if seen_lids.get(ls) is None {
              seen_lids[ls] = true
              closure_ids.push(lid)
            }
          }
        None => ()
      }
    }
    obligations.push({ id: pk, closure: closure_ids })
  }

  let plan = @id.compute_invalidation_plan(
    before_map,
    after_map,
    rev_deps,
    obligations,
  )

  // Conservative safety net: root moon.mod/moon.work changes invalidate all packages;
  // direct test/manifest/spec edits inside a package invalidate that package + its importers.
  let affected_map : Map[String, Bool] = Map([])
  for ob_pk in plan.rerun_obligations {
    affected_map[ob_pk] = true
  }
  let mut root_manifest_changed = false
  let non_def_changed_pkgs : Map[String, Bool] = Map([])
  for cf in changed_files {
    let base = path_basename(cf)
    let rel_d = test_file_pkg_key(cf)
    let pk = pkg_key_by_rel_dir.get(rel_d).unwrap_or(rel_d)
    if (base == "moon.mod" || base == "moon.work") && rel_d == "." {
      root_manifest_changed = true
    } else if base.has_suffix("_test.mbt") ||
      base.has_suffix("_wbtest.mbt") ||
      base.has_suffix(".mbtp") ||
      base == "moon.pkg" {
      non_def_changed_pkgs[pk] = true
      affected_map[pk] = true
    }
  }
  // If a package's moon.pkg or manifest changed, any package transitively importing it is affected
  for pk in pkg_keys {
    if root_manifest_changed {
      affected_map[pk] = true
    } else {
      for dep_pk in transitive_imported_pkgs(pkg_graph, pk) {
        if non_def_changed_pkgs.get(dep_pk) == Some(true) {
          affected_map[pk] = true
          break
        }
      }
    }
  }
  // If changed_pkgs has entries whose files weren't parsed into before/after defs, mark them affected
  if before_map.is_empty() && after_map.is_empty() {
    for cp in changed_pkgs {
      affected_map[cp] = true
    }
  }

  let affected_pkgs : Array[String] = []
  for pk in pkg_keys {
    if affected_map.get(pk) == Some(true) {
      affected_pkgs.push(pk)
    }
  }
  let to_str_arr = fn(ids : Array[@id.LogicalDefId]) -> Array[String] {
    let out : Array[String] = []
    for id in ids {
      out.push(id.to_string())
    }
    out
  }
  let plan_json = jobj([
    ("computed", jbool(true)),
    ("changed_interfaces", jstr_arr(to_str_arr(plan.changed_interfaces))),
    ("changed_bodies", jstr_arr(to_str_arr(plan.changed_bodies))),
    ("recheck_dependents", jstr_arr(to_str_arr(plan.recheck_dependents))),
    ("unaffected_dependents", jstr_arr(to_str_arr(plan.unaffected_dependents))),
    ("rerun_obligations", jstr_arr(plan.rerun_obligations)),
    ("unaffected_obligations", jstr_arr(plan.unaffected_obligations)),
    ("affected_packages", jstr_arr(affected_pkgs)),
  ])
  (plan_json, affected_pkgs)
}

///|
/// Gap 28: Discover packages inside `wt` that contain MoonBit proofs
/// (`proof_enabled = true` in `moon.pkg` or `.mbtp` specification files).
pub fn discover_proof_packages(wt : String) -> Array[String] {
  let found : Array[String] = []
  let wt_real = realpath_or(wt)
  for p in discover_packages(wt) {
    let mut has_proof = false
    match read_file_str(path_join(p.pkg_dir, "moon.pkg")) {
      Ok(txt) =>
        for raw_ln in split_lines(txt) {
          let ln = raw_ln.trim().to_owned()
          if ln.contains("proof_enabled") && ln.contains("true") {
            has_proof = true
            break
          }
        }
      Err(_) => ()
    }
    if !has_proof {
      for fname in list_dir_sorted(p.pkg_dir) {
        if fname.has_suffix(".mbtp") {
          has_proof = true
          break
        }
      }
    }
    if has_proof {
      let rel_dir = path_relative_to(realpath_or(p.pkg_dir), wt_real).unwrap_or(".")
      found.push(rel_dir)
    }
  }
  dedup_sorted(found)
}

///|
/// Gap 28: Run `moon prove` inside hermetic `bwrap` (with read-only `/opt/solvers`)
/// and map output strictly into the 10-verdict vocabulary without ever upgrading!
pub fn run_sandboxed_moon_prove(
  repo : String,
  wt : String,
  pkg_path : String?,
  timeout_s? : Int = 120,
  memory_mb? : Int = default_memory_mb,
) -> (String, SandboxRun) {
  let has_mc = path_exists_any(path_join(wt, ".mooncakes")) ||
    path_exists_any(path_join(repo, ".mooncakes"))
  let target_arg : String? = match pkg_path {
    Some(p) => if p.is_empty() || p == "." { None } else { Some(p) }
    None => None
  }
  let prove_spec = @tc.cmd_prove(
    frozen=has_mc,
    output_json=false,
    target_dir="/work/build",
    path?=target_arg,
  )
  let run = run_moon_in_bwrap_checked(
    wt,
    prove_spec.args,
    repo=Some(repo),
    timeout_s~,
    memory_mb~,
  )
  if !run.verified {
    return ("tool-error", run)
  }
  if run.status == "timeout" {
    return ("timeout", run)
  }
  let parsed_status = try {
    let pr = @tc.parse_prove_output(run.rc, run.output)
    match pr.status {
      @tc.ProveStatus::Proved => "proved"
      @tc.ProveStatus::MissingSolver(_) => "unsupported"
      @tc.ProveStatus::Failed =>
        if run.output.contains("counterexample") ||
          run.output.contains("Counterexample") {
          "counterexample"
        } else {
          "failed"
        }
      @tc.ProveStatus::ToolError(_) => "tool-error"
    }
  } catch {
    _ =>
      if run.output.contains("failed to locate any SMT solver") {
        "unsupported"
      } else if run.rc == 0 {
        "proved"
      } else {
        "tool-error"
      }
  }
  (parsed_status, run)
}

///|
fn load_verified_pkg_cache(
  repo : String,
  expected_ckey : String,
  pk : String,
  p_cl : String,
  tc_digest : String,
  required_for_pkg : Array[(String, String)],
) -> Map[String, String]? {
  let cj = match sqlite_get_evidence_cache(repo, expected_ckey) {
    Some(j) => j
    None => return None
  }
  if jget_str_or(cj, "cache_key", "") != expected_ckey ||
    jget_str_or(cj, "package", "") != pk ||
    jget_str_or(cj, "package_closure", "") != p_cl ||
    jget_str_or(cj, "toolchain_digest", "") != tc_digest ||
    jget_str_or(cj, "sandbox_policy", "") != sandbox_policy_id ||
    jget_str_or(cj, "result", "") != "passed" {
    return None
  }
  // Verify origin evidence record exists in SQLite `evidence_records` and passes content-addressed integrity!
  let origin_id = jget_str_or(cj, "origin_evidence_id", "")
  if origin_id.is_empty() {
    return None
  }
  match sqlite_load_evidence(repo, origin_id) {
    Ok(oev) =>
      if !verify_immutable_evidence_id(oev) ||
        jget_str_or(oev, "result", "") != "passed" {
        return None
      }
    Err(_) => return None
  }
  let cached_outcomes : Map[String, String] = Map([])
  for entry in jget_arr(cj, "executed_tests") {
    let f = jget_str_or(entry, "file", "")
    let tn = jget_str_or(entry, "name", "")
    let oc = jget_str_or(entry, "outcome", "")
    if !f.is_empty() && !tn.is_empty() && oc == "passed" {
      cached_outcomes["\{f}\u0000\{tn}"] = "passed"
    }
  }
  // Every required test in `pk` MUST be covered by verified cached outcomes
  for req in required_for_pkg {
    if cached_outcomes.get("\{req.0}\u0000\{req.1}") != Some("passed") {
      return None
    }
  }
  Some(cached_outcomes)
}

///|
pub struct ValidationRunResult {
  state : String
  integrity_gate : Json
  cache_hits : Int
  cache_misses : Int
  sampled_reruns : Int
  drift_detected : Int
  scoped_test_packages : Array[String]
  cached_test_packages : Array[String]
  invalidation_plan : Json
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
  reviewer_token? : @pol.ReviewToken? = None,
  reviewer_trust? : @pol.ReviewerTrustConfig = { allowed_reviewers: [] },
  run_mutation_gate? : Bool = false,
  max_mutants? : Int = 4,
) -> Result[ValidationRunResult, String] {
  ignore(ensure_agentic_dir(repo))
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
    reviewer_token~,
    reviewer_trust~,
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
  let mut sampled_reruns = 0
  let mut drift_detected = 0
  let scoped_test_packages : Array[String] = []
  let cached_test_packages : Array[String] = []
  let mut invalidation_plan_json = jobj([("computed", jbool(false))])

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
      repo=Some(repo),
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
        repo=Some(repo),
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

    // Gaps 3 & G4: compute exact invalidation plan via libs/identity::compute_invalidation_plan
    let (inv_json, affected_pkgs) = compute_candidate_invalidation_plan(
      repo,
      base_rev,
      wt,
      changed_files,
      changed_pkgs,
      pkg_keys,
    )
    invalidation_plan_json = inv_json

    // Map each package to its real relative directory, transitive package closure, and required tests
    let wt_real = realpath_or(wt)
    let pkg_rel_dir_by_key : Map[String, String] = Map([])
    let pkg_key_by_rel_dir : Map[String, String] = Map([])
    for p in discover_packages(wt) {
      let rdir = path_relative_to(realpath_or(p.pkg_dir), wt_real).unwrap_or(".")
      pkg_rel_dir_by_key[p.pkg_key] = rdir
      pkg_key_by_rel_dir[rdir] = p.pkg_key
    }
    let pkg_graph = compute_wt_pkg_dep_graph(wt)
    let required_by_pkg : Map[String, Array[(String, String)]] = Map([])
    for req_key in gate.required_tests {
      let rdir = test_file_pkg_key(req_key.0)
      let rpk = pkg_key_by_rel_dir.get(rdir).unwrap_or(rdir)
      match required_by_pkg.get(rpk) {
        Some(arr) => arr.push(req_key)
        None => required_by_pkg[rpk] = [req_key]
      }
    }

    let sample_rate_bps = {
      let raw = get_env_or("AGENTIC_CACHE_SAMPLE_RATE_BPS", "100")
      let v = parse_int_or(raw, 100)
      if v < 100 { 100 } else { v }
    }
    let sample_seed = parse_int64_or(
      get_env_or("AGENTIC_CACHE_SAMPLE_SEED", "1"),
      1L,
    )

    let pkg_ckey_map : Map[String, String] = Map([])
    let pkg_trans_cl_map : Map[String, String] = Map([])
    let pkgs_to_run : Array[String] = []
    let sampled_pkgs : Map[String, String] = Map([])
    let cached_outcomes : Map[String, String] = Map([])

    for pk in pkg_keys {
      let dep_cl_entries : Array[(String, Json)] = []
      for dpk in transitive_imported_pkgs(pkg_graph, pk) {
        let dcl = match pkg_closures.get(dpk) {
          Some(String(s)) => s
          _ => ""
        }
        dep_cl_entries.push((dpk, jstr(dcl)))
      }
      let p_cl = "cl:sha256:" + sha256_str_hex(canonical_json(jobj(dep_cl_entries)))
      pkg_trans_cl_map[pk] = p_cl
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
      pkg_ckey_map[pk] = ckey
      let req_for_pk = required_by_pkg.get(pk).unwrap_or([])
      let is_affected = array_contains_str(affected_pkgs, pk) ||
        array_contains_str(changed_pkgs, pk)
      let verified_hit = if !no_cache && !is_affected {
        load_verified_pkg_cache(
          repo,
          ckey,
          pk,
          p_cl,
          tc_digest,
          req_for_pk,
        )
      } else {
        None
      }
      match verified_hit {
        Some(hit_outcomes) => {
          cache_hits = cache_hits + 1
          let hit_idx = next_cache_sample_hit_index(repo)
          // Gap 11: >=1% deterministic sampled re-run for drift detection!
          if should_sample_cache_hit(sample_seed, hit_idx, ckey, sample_rate_bps) {
            sampled_reruns = sampled_reruns + 1
            sampled_pkgs[pk] = ckey
            pkgs_to_run.push(pk)
            scoped_test_packages.push(pk)
          } else {
            cached_test_packages.push(pk)
            hit_outcomes.each((k, v) => cached_outcomes[k] = v)
          }
        }
        None => {
          cache_misses = cache_misses + 1
          pkgs_to_run.push(pk)
          scoped_test_packages.push(pk)
        }
      }
    }

    let has_mc = path_exists_any(path_join(wt, ".mooncakes")) ||
      path_exists_any(path_join(repo, ".mooncakes"))
    let chk_spec_cmd = @tc.cmd_check(
      frozen=has_mc,
      output_json=true,
      target_dir="/work/build",
    )
    let chk_run = run_moon_in_bwrap_checked(
      wt,
      chk_spec_cmd.args,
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
    let mut test_summary : (Int, Int, Int, Int)? = None
    let unmatched_required : Array[Json] = []
    let failed_required : Array[Json] = []
    let mut drift_reason : String? = None

    if check_status == "passed" {
      // Gap 6: skip moon test completely when 100% of packages are verified unsampled cache hits,
      // or scope moon test strictly to affected/missed/sampled packages!
      let use_full_cache_skip = pkgs_to_run.is_empty() && !pkg_keys.is_empty()
      if use_full_cache_skip {
        test_status = "passed"
        test_rc = 0
        test_out = "verified_cache_hit_all_packages"
        cached_outcomes.each((k, v) => executed_outcomes[k] = v)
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
        } else {
          let cnt = gate.required_tests.length()
          test_summary = Some((cnt, cnt, 0, 0))
        }
      } else {
        let tst_args : Array[String] = ["test"]
        if has_mc {
          tst_args.push("--frozen")
        }
        tst_args.push("-v")
        tst_args.push("--target-dir")
        tst_args.push("/work/build")
        let scoped_dirs : Array[String] = []
        let mut can_scope_dirs = !pkgs_to_run.is_empty() &&
          pkgs_to_run.length() < pkg_keys.length()
        if can_scope_dirs {
          for pk in pkgs_to_run {
            let rdir = pkg_rel_dir_by_key.get(pk).unwrap_or(pk)
            if rdir.is_empty() || rdir == "." || !is_dir_follow(path_join(wt, rdir)) {
              can_scope_dirs = false
              break
            }
            scoped_dirs.push(rdir)
          }
        }
        let is_scoped_subset = can_scope_dirs && !scoped_dirs.is_empty()
        if is_scoped_subset {
          for sd in scoped_dirs {
            tst_args.push(sd)
          }
        }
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
          let (eo, summ) = parse_moon_test_outcomes(test_out)
          executed_outcomes = eo
          test_summary = summ
          // Merge verified skipped cached package outcomes alongside fresh executed outcomes
          let combined_outcomes : Map[String, String] = Map([])
          cached_outcomes.each((k, v) => combined_outcomes[k] = v)
          executed_outcomes.each((k, v) => combined_outcomes[k] = v)

          // Gap 11: Fail closed if any sampled cache-hit package drifted from cached "passed"!
          if !sampled_pkgs.is_empty() && test_status != "passed" {
            sampled_pkgs.each((spk, scfile) => {
              let mut spk_failed = test_status != "passed"
              for req_key in required_by_pkg.get(spk).unwrap_or([]) {
                if executed_outcomes.get("\{req_key.0}\u0000\{req_key.1}") == Some("passed") {
                  spk_failed = false
                } else {
                  spk_failed = true
                  break
                }
              }
              if spk_failed {
                drift_detected = drift_detected + 1
                sqlite_delete_evidence_cache(repo, scfile)
                drift_reason = Some("cache_drift_detected:\{spk}")
              }
            })
            if drift_detected > 0 {
              test_status = "failed"
            }
          }

          if test_status == "passed" {
            let mut exec_required_count = 0
            for req_key in gate.required_tests {
              let rdir = test_file_pkg_key(req_key.0)
              let rpk = pkg_key_by_rel_dir.get(rdir).unwrap_or(rdir)
              let map_k = "\{req_key.0}\u0000\{req_key.1}"
              if !is_scoped_subset || array_contains_str(pkgs_to_run, rpk) {
                exec_required_count = exec_required_count + 1
                match executed_outcomes.get(map_k) {
                  None => unmatched_required.push(jstr_arr([req_key.0, req_key.1]))
                  Some(obs) =>
                    if obs != "passed" {
                      failed_required.push(jstr_arr([req_key.0, req_key.1]))
                    }
                }
              } else {
                match combined_outcomes.get(map_k) {
                  None => unmatched_required.push(jstr_arr([req_key.0, req_key.1]))
                  Some(obs) =>
                    if obs != "passed" {
                      failed_required.push(jstr_arr([req_key.0, req_key.1]))
                    }
                }
              }
            }
            if !unmatched_required.is_empty() || !failed_required.is_empty() {
              test_status = "failed"
            } else if exec_required_count > 0 {
              match test_summary {
                None => test_status = "failed"
                Some((_, p_cnt, f_cnt, _u_cnt)) =>
                  if f_cnt != 0 || p_cnt < exec_required_count {
                    test_status = "failed"
                  }
              }
            }
            // Expose combined outcomes (fresh + verified cached) for receipt & cache refresh
            executed_outcomes = combined_outcomes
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
          ("invalidation_plan", invalidation_plan_json),
        ]),
        spec_digest=Some(chk_spec),
        cache_key=Some(chk_ckey),
        repo=Some(repo),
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
    let exec_tests_by_pkg : Map[String, Array[Json]] = Map([])
    for ek in exec_keys {
      let sep = str_find(ek, "\u0000")
      let rf = if sep >= 0 { substr(ek, 0, sep) } else { ek }
      let tn = if sep >= 0 { substr(ek, sep + 1, ek.length()) } else { "" }
      let oc = executed_outcomes.get(ek).unwrap_or("")
      let rec_j = jobj([
        ("file", jstr(rf)),
        ("name", jstr(tn)),
        ("outcome", jstr(oc)),
      ])
      exec_tests_arr.push(rec_j)
      let ed = test_file_pkg_key(rf)
      let epk = pkg_key_by_rel_dir.get(ed).unwrap_or(ed)
      match exec_tests_by_pkg.get(epk) {
        Some(arr) => arr.push(rec_j)
        None => exec_tests_by_pkg[epk] = [rec_j]
      }
    }
    let summary_json : Json = match test_summary {
      Some((t, p, f, u)) =>
        jobj([
          ("total", jint(t)),
          ("passed", jint(p)),
          ("failed", jint(f)),
          ("unsupported", jint(u)),
        ])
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
          ("scoped_test_packages", jstr_arr(scoped_test_packages)),
          ("cached_test_packages", jstr_arr(cached_test_packages)),
          ("sampled_reruns", jint(sampled_reruns)),
          ("drift_detected", jint(drift_detected)),
          (
            "drift_reason",
            match drift_reason {
              Some(dr) => jstr(dr)
              None => jnull()
            },
          ),
          ("summary", summary_json),
        ]),
        spec_digest=Some(tst_spec),
        cache_key=Some(tst_ckey),
        repo=Some(repo),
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

    // Gap 28: When proof packages (`proof_enabled = true` or `.mbtp`) exist, run sandboxed
    // `moon prove` and emit an advisory (or strict-gate-checked) `moon-prove` evidence record!
    let proof_pkgs = discover_proof_packages(wt)
    if check_status == "passed" && !proof_pkgs.is_empty() {
      let mut overall_proof_status = "proved"
      let proof_pkg_results : Array[Json] = []
      let mut last_pr_run = chk_run
      for ppk in proof_pkgs {
        let (pst, prun) = run_sandboxed_moon_prove(
          repo,
          wt,
          Some(ppk),
          timeout_s~,
          memory_mb=req_mem,
        )
        last_pr_run = prun
        proof_pkg_results.push(
          jobj([
            ("package", jstr(ppk)),
            ("status", jstr(pst)),
            ("rc", jint(prun.rc)),
            ("output_sha256", jstr(sha256_str_hex(prun.output))),
          ]),
        )
        if pst != "proved" {
          if overall_proof_status == "proved" || pst == "counterexample" || pst == "disproved" {
            overall_proof_status = pst
          }
        }
      }
      let pr_ev = match
        make_immutable_evidence_record(
          cand_id,
          closure,
          definitions,
          "proof_contracts",
          "moon-prove",
          tc_digest,
          overall_proof_status,
          last_pr_run.timeout_s,
          last_pr_run.memory_mb,
          sandbox_assumps,
          jobj([
            ("status", jstr(overall_proof_status)),
            ("proof_packages", jstr_arr(proof_pkgs)),
            ("results", jarr(proof_pkg_results)),
            ("enforced_limits", last_pr_run.meta),
          ]),
          spec_digest=Some(expected_obligation_spec_digest("proof_contracts")),
          repo=Some(repo),
        ) {
        Ok(ev) => ev
        Err(e) => return Err(e)
      }
      match save_immutable_evidence(repo, pr_ev) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      evidence_records.push(pr_ev)
    }

    if check_status == "passed" && test_status == "passed" {
      for pk in pkg_keys {
        let p_cl = pkg_trans_cl_map.get(pk).unwrap_or("")
        let p_spec = "spec:sha256:" + sha256_str_hex("pkg_unit_tests:\{pk}")
        let ckey = pkg_ckey_map.get(pk).unwrap_or("")
        if ckey.is_empty() {
          continue
        }
        let pk_exec_tests = exec_tests_by_pkg.get(pk).unwrap_or([])
        ignore(
          sqlite_put_evidence_cache(
            repo,
            ckey,
            Some(p_cl),
            "passed",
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
              ("executed_tests", jarr(pk_exec_tests)),
              ("result", jstr("passed")),
            ]),
          ),
        )
      }
    }

    // Gap 12: Optional scoped `bwrap` mutation gate via `libs/policy::generate_scoped_mutants`
    if run_mutation_gate && check_status == "passed" && test_status == "passed" {
      let mut killed = 0
      let mut survived = 0
      let mut m_timeouts = 0
      let mut m_tool_errors = 0
      let mut m_compile_errors = 0
      let mutant_reports : Array[Json] = []
      let cap = if max_mutants < 1 { 4 } else { max_mutants }
      let mut ran = 0
      for cf in changed_files {
        if ran >= cap {
          break
        }
        if !cf.has_suffix(".mbt") ||
          cf.has_suffix("_test.mbt") ||
          cf.has_suffix("_wbtest.mbt") {
          continue
        }
        let abs_cf = path_join(wt, cf)
        let src_txt = match read_file_str(abs_cf) {
          Ok(s) => s
          Err(_) => continue
        }
        let mutants = @pol.generate_scoped_mutants(src_txt, [])
        for mu in mutants {
          if ran >= cap {
            break
          }
          ran = ran + 1
          let m_tmp = match mkdtemp(scratch_tmp_root(), "selune-mut-") {
            Ok(d) => d
            Err(_) => {
              m_tool_errors = m_tool_errors + 1
              continue
            }
          }
          match copy_tree_filtered(wt, m_tmp, [".git", ".agentic", "_build"]) {
            Ok(_) => ()
            Err(_) => {
              ignore(rmtree(m_tmp))
              m_tool_errors = m_tool_errors + 1
              continue
            }
          }
          let m_target = path_join(m_tmp, cf)
          ignore(write_file_str_atomic(m_target, mu.mutated_source))
          let mt_spec = @tc.cmd_test(
            frozen=has_mc,
            target_dir="/work/build",
          )
          let m_run = run_moon_in_bwrap_checked(
            m_tmp,
            mt_spec.args,
            repo=Some(repo),
            timeout_s=if timeout_s < 45 { timeout_s } else { 45 },
            memory_mb=req_mem,
          )
          ignore(rmtree(m_tmp))
          let mst = @pol.classify_mutant_outcome(
            m_run.rc,
            m_run.output,
            "",
            m_run.status == "timeout",
            !m_run.verified || m_run.status == "tool-error",
          )
          let mst_str = match mst {
            Killed => { killed = killed + 1; "killed" }
            Survived => { survived = survived + 1; "survived" }
            CompileError => { m_compile_errors = m_compile_errors + 1; "compile_error" }
            Timeout => { m_timeouts = m_timeouts + 1; "timeout" }
            ToolError => { m_tool_errors = m_tool_errors + 1; "tool-error" }
          }
          mutant_reports.push(
            jobj([
              ("id", jstr(mu.id)),
              ("file", jstr(cf)),
              ("function", jstr(mu.function_name)),
              ("line", jint(mu.line)),
              ("kind", jstr(mu.kind)),
              ("status", jstr(mst_str)),
            ]),
          )
        }
      }
      let (_mg_ok, mg_verdict) = @pol.classify_mutation_gate(
        killed,
        survived,
        m_timeouts,
        m_tool_errors,
      )
      let mut_ev = match
        make_immutable_evidence_record(
          cand_id,
          closure,
          definitions,
          "mutation_gate",
          "policy-bwrap-mutation",
          tc_digest,
          mg_verdict,
          timeout_s,
          req_mem,
          sandbox_assumps,
          jobj([
            ("status", jstr(mg_verdict)),
            ("killed", jint(killed)),
            ("survived", jint(survived)),
            ("compile_errors", jint(m_compile_errors)),
            ("timeouts", jint(m_timeouts)),
            ("tool_errors", jint(m_tool_errors)),
            ("mutants", jarr(mutant_reports)),
          ]),
          spec_digest=Some("spec:sha256:" + sha256_str_hex("mutation_gate")),
          repo=Some(repo),
        ) {
        Ok(ev) => ev
        Err(e) => return Err(e)
      }
      match save_immutable_evidence(repo, mut_ev) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      evidence_records.push(mut_ev)
    }

    let mut all_ok = true
    for ev in evidence_records {
      let ob = jget_str_or(jget(ev, "claim").unwrap_or(jobj([])), "obligation", "")
      // V2-5 / O1: Advisory proof_contracts allows ONLY proved/unknown/unsupported/timeout
      // without hard-blocking; refutations (`failed`, `disproved`, `counterexample`) and
      // execution faults (`cancelled`, `tool-error`) ALWAYS fail validation!
      if ob == "proof_contracts" {
        let r = jget_str_or(ev, "result", "")
        if r == "proved" || r == "unknown" || r == "unsupported" || r == "timeout" {
          continue
        }
        all_ok = false
        break
      }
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
      ("sampled_reruns", jint(sampled_reruns)),
      ("drift_detected", jint(drift_detected)),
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
    sampled_reruns,
    drift_detected,
    scoped_test_packages,
    cached_test_packages,
    invalidation_plan: invalidation_plan_json,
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
  reviewer_token_raw? : String? = None,
  reviewer_keyring? : String? = None,
  run_mutation_gate? : Bool = false,
  max_mutants? : Int = 4,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let cand = match sqlite_load_candidate(repo, candidate_id_arg) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let initial_status = jget_str_or(cand, "status", "")
  let cid_early = jget_str_or(cand, "candidate_id", candidate_id_arg)
  if initial_status == "cancelled" {
    return Err("candidate_cancelled:\{cid_early}")
  }
  if initial_status == "committed" {
    return Err("candidate_committed:\{cid_early}")
  }
  let reviewer_token = match
    load_policy_review_token(reviewer_token_raw, jget(cand, "reviewer_token")) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let reviewer_trust = load_policy_reviewer_trust(repo, reviewer_keyring)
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
  // Gap V2-1 / O2: When the candidate resides in a `libs/cells` worktree cell,
  // execute a supervised cell-sandbox verification inside the cell's `bwrap --unshare-all`
  // environment before full evidence emission, then submit `refs/candidates/<cell_id>` on pass.
  let cell_hub_opt = jget_str(cand, "cell_hub")
  let cell_id_opt = jget_str(cand, "cell_id")
  let mut cell_sandbox_verified = false
  match (cell_hub_opt, cell_id_opt) {
    (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() =>
      match run_in_cell_sandbox(chub, cid_cell, ["sh", "-c", "test -d ."], timeout_ms=timeout_s * 1000) {
        Ok(_) => cell_sandbox_verified = true
        Err(e) => return Err("cells sandbox run failed for \{cid_cell}: \{e}")
      }
    _ => ()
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
      reviewer_token~,
      reviewer_trust~,
      run_mutation_gate~,
      max_mutants~,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let mut cell_cand_ref : String? = jget_str(cand, "cell_candidate_ref")
  let mut cell_state_out : String? = jget_str(cand, "cell_state")
  if val_res.state == "completed" {
    match (cell_hub_opt, cell_id_opt) {
      (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() =>
        if cell_state_out != Some("submitted") {
          match submit_worktree_cell(chub, cid_cell, "agentic_validate") {
            Ok(cref) => {
              cell_cand_ref = Some(cref)
              cell_state_out = Some("submitted")
            }
            Err(e) => return Err(e)
          }
        }
      _ => ()
    }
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
    ("sampled_reruns", jint(val_res.sampled_reruns)),
    ("drift_detected", jint(val_res.drift_detected)),
    ("scoped_test_packages", jstr_arr(val_res.scoped_test_packages)),
    ("cached_test_packages", jstr_arr(val_res.cached_test_packages)),
    ("invalidation_plan", val_res.invalidation_plan),
    ("validation_compute_ms", jint(val_res.validation_compute_ms)),
    ("evidence_ids", jstr_arr(val_res.evidence_ids)),
    ("evidence", jarr(val_res.evidence)),
    ("updated_at_ms", jint64(now_ms())),
  ])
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
  match cell_state_out {
    Some(cs) => cand_m["cell_state"] = jstr(cs)
    None => ()
  }
  match cell_cand_ref {
    Some(cr) => cand_m["cell_candidate_ref"] = jstr(cr)
    None => ()
  }
  // P1 #1: Save candidate atomically BEFORE writing handle file; NEVER resurrect a cancelled/committed candidate!
  match sqlite_save_candidate(repo, Json::object(cand_m)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let h_file = path_join(adir, "handles/\{safe_filename_id(handle)}.json")
  match write_json_atomic(h_file, handle_record) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let val_out : Array[(String, Json)] = [
    ("handle", jstr(handle)),
    ("candidate_id", jstr(cand_id)),
    ("closure_digest", jstr(closure)),
    ("validated_tree", ct_json),
    ("state", jstr(val_res.state)),
    ("integrity_gate", val_res.integrity_gate),
    ("cache_hits", jint(val_res.cache_hits)),
    ("cache_misses", jint(val_res.cache_misses)),
    ("sampled_reruns", jint(val_res.sampled_reruns)),
    ("drift_detected", jint(val_res.drift_detected)),
    ("scoped_test_packages", jstr_arr(val_res.scoped_test_packages)),
    ("cached_test_packages", jstr_arr(val_res.cached_test_packages)),
    ("invalidation_plan", val_res.invalidation_plan),
    ("validation_compute_ms", jint(val_res.validation_compute_ms)),
    ("evidence_ids", jstr_arr(val_res.evidence_ids)),
  ]
  match (cell_hub_opt, cell_id_opt) {
    (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() => {
      val_out.push(("cell_hub", jstr(chub)))
      val_out.push(("cell_id", jstr(cid_cell)))
      val_out.push(("cell_sandbox_verified", jbool(cell_sandbox_verified)))
      match cell_state_out {
        Some(cs) => val_out.push(("cell_state", jstr(cs)))
        None => ()
      }
      match cell_cand_ref {
        Some(cr) => val_out.push(("cell_candidate_ref", jstr(cr)))
        None => ()
      }
    }
    _ => ()
  }
  Ok(jobj(val_out))
}

///|
fn is_canonical_10_verdict(s : String) -> Bool {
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
let workspace_cmd_built_bins : Map[String, (String, String)] = Map([])

///|
let workspace_cmd_owned_tmpdirs : Array[String] = []

///|
fn cleanup_workspace_cmd_built_bins() -> Unit {
  for d in workspace_cmd_owned_tmpdirs {
    ignore(rmtree(d))
  }
  workspace_cmd_owned_tmpdirs.clear()
  workspace_cmd_built_bins.clear()
}

///|
fn hash_workspace_module_tree(
  base_dir : String,
  rel_prefix : String,
  sb : StringBuilder,
) -> Unit {
  let cur_dir = if rel_prefix.is_empty() {
    base_dir
  } else {
    path_join(base_dir, rel_prefix)
  }
  let entries = list_dir_sorted(cur_dir)
  for name in entries {
    if name == "_build" ||
      name == ".git" ||
      name == ".mooncakes" ||
      name == "target" ||
      name == ".agentic" {
      continue
    }
    let rel = if rel_prefix.is_empty() { name } else { "\{rel_prefix}/\{name}" }
    let full = path_join(cur_dir, name)
    let kind = lstat_kind(full)
    if kind == 2 {
      hash_workspace_module_tree(base_dir, rel, sb)
    } else if kind == 1 {
      let digest = match read_file_bytes(full) {
        Ok(b) => sha256_bytes_hex(b)
        Err(_) => "unreadable"
      }
      sb.write_string(rel)
      sb.write_char('\u0000')
      sb.write_string(digest)
      sb.write_char('\n')
    }
  }
}

///|
fn workspace_module_source_hash(mod_dir : String) -> String {
  let sb = StringBuilder(capacity=512)
  hash_workspace_module_tree(mod_dir, "", sb)
  sha256_str_hex(sb.to_string())
}

///|
fn workspace_cmd_scope_tag(
  cache_prefix : String,
  root : String,
  mod_dir : String,
) -> String {
  let scope_material = realpath_or(root) +
    "\u0000" +
    workspace_module_source_hash(mod_dir)
  let scope_hash = substr(sha256_str_hex(scope_material), 0, 16)
  "\{cache_prefix}-\{get_uid().to_string()}-\{scope_hash}"
}

///|
fn ensure_verified_workspace_cmd_build(
  label : String,
  mod_name : String,
  scope_tag : String,
  mod_dir : String,
  scratch_root : String,
) -> Result[(String, String), String] {
  let cache_key = "\{scope_tag}|\{realpath_or(scratch_root)}"
  match workspace_cmd_built_bins.get(cache_key) {
    Some((cached_bin, expected_sha)) =>
      if is_owned_exec_file(cached_bin) {
        match read_file_bytes(cached_bin) {
          Ok(b) if sha256_bytes_hex(b) == expected_sha =>
            return Ok((cached_bin, expected_sha))
          _ => ()
        }
      }
    None => ()
  }
  let private_build_dir = match mkdtemp(scratch_root, "\{scope_tag}-") {
    Ok(d) => d
    Err(e) =>
      return Err(
        "\{label} failed [workspace-bin-unverified]: cannot allocate private scratch build dir in \{scratch_root}: \{e}",
      )
  }
  let moon_exe = match resolved_moon_home() {
    Some(mh) => path_join(mh, "bin/moon")
    None =>
      match which_bin("moon") {
        Some(m) => m
        None => "moon"
      }
  }
  let env = moon_env_map()
  env["TMPDIR"] = scratch_root
  env["SELUNE_RELEASE_BUILD"] = "1"
  let build_res = exec_cmd(
    [
      moon_exe,
      "build",
      "--frozen",
      "--target",
      "native",
      "--release",
      "--target-dir",
      private_build_dir,
      "cmd",
    ],
    cwd=Some(mod_dir),
    env~,
    timeout_ms=120000L,
  )
  match build_res {
    Ok(r) if r.exit_code == 0 => {
      let built_bins = [
        path_join(
          private_build_dir,
          "native/release/build/\{mod_name}/cmd/cmd.exe",
        ),
        path_join(private_build_dir, "native/release/build/cmd/cmd.exe"),
      ]
      for built in built_bins {
        if is_owned_exec_file(built) {
          match read_file_bytes(built) {
            Ok(b) => {
              let real_built = realpath_or(built)
              let built_sha = sha256_bytes_hex(b)
              workspace_cmd_owned_tmpdirs.push(private_build_dir)
              workspace_cmd_built_bins[cache_key] = (real_built, built_sha)
              return Ok((real_built, built_sha))
            }
            Err(_) => ()
          }
        }
      }
      ignore(rmtree(private_build_dir))
      Err(
        "\{label} failed [workspace-bin-unverified]: workspace build succeeded but executable binary was not found under \{private_build_dir}",
      )
    }
    Ok(r) => {
      ignore(rmtree(private_build_dir))
      Err(
        "\{label} failed [workspace-bin-unverified]: workspace build failed (exit=\{r.exit_code}): stdout=\{r.stdout.trim().to_owned()} stderr=\{r.stderr.trim().to_owned()}",
      )
    }
    Err(e) => {
      ignore(rmtree(private_build_dir))
      Err(
        "\{label} failed [workspace-bin-unverified]: workspace build exec failed: \{e}",
      )
    }
  }
}

///|
fn verify_candidate_matches_workspace_sha(
  label : String,
  kind_label : String,
  cand : String,
  verified_sha : String,
  scope_tag : String,
) -> Result[String, String] {
  if !is_executable_file(cand) {
    return Err(
      "\{label} \{kind_label} '\{cand}' rejected [workspace-bin-unverified]: not an executable regular file",
    )
  }
  match read_file_bytes(cand) {
    Ok(b) => {
      let actual_sha = sha256_bytes_hex(b)
      if actual_sha == verified_sha {
        Ok(realpath_or(cand))
      } else {
        Err(
          "\{label} \{kind_label} '\{cand}' rejected [workspace-bin-unverified]: binary sha256=\{actual_sha} does not match workspace-built sha256=\{verified_sha} (scope=\{scope_tag})",
        )
      }
    }
    Err(e) =>
      Err(
        "\{label} \{kind_label} '\{cand}' rejected [workspace-bin-unverified]: unreadable binary: \{e}",
      )
  }
}

///|
fn resolve_workspace_cmd_bin(
  label : String,
  lib_rel : String,
  mod_name : String,
  cache_prefix : String,
  root : String,
  env_bin : String?,
  scratch_root : String,
) -> Result[String, String] {
  // SF90-13 (fu): Require the intended workspace module and verify the workspace
  // source hash + private build digest BEFORE any env override or conventional
  // `_build` candidate may be selected or executed.
  let mod_dir = path_join(root, lib_rel)
  let mod_file = path_join(mod_dir, "moon.mod")
  if !is_file_follow(mod_file) {
    return Err(
      "\{label} binary not found [workspace-bin-unverified]: missing workspace module manifest '\{mod_file}'; cannot verify executable against intended workspace",
    )
  }
  let scope_tag = workspace_cmd_scope_tag(cache_prefix, root, mod_dir)
  let (verified_bin, verified_sha) = match
    ensure_verified_workspace_cmd_build(
      label, mod_name, scope_tag, mod_dir, scratch_root,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // 1. Explicit env override MUST be executable AND byte-identical to the
  //    verified binary built from this checkout; any mismatch fails closed
  //    BEFORE execution.
  match env_bin {
    Some(raw_p) => {
      let p = raw_p.trim().to_owned()
      if !p.is_empty() {
        return verify_candidate_matches_workspace_sha(
          label, "override", p, verified_sha, scope_tag,
        )
      }
    }
    None => ()
  }
  // 2. Conventional `_build` candidates under the workspace MUST also be
  //    executable AND byte-identical to the verified workspace build; any
  //    unrelated, stale, or inert file placed there fails closed BEFORE
  //    execution (and pre-existing `_build` directories are never deleted).
  let rc2_rel_bin = path_join(
    root,
    "\{lib_rel}/_build/native/release/build/\{mod_name}/cmd/cmd.exe",
  )
  let rc2_dbg_bin = path_join(
    root,
    "\{lib_rel}/_build/native/debug/build/\{mod_name}/cmd/cmd.exe",
  )
  let legacy_rel_bin = path_join(
    root,
    "\{lib_rel}/_build/native/release/build/cmd/cmd.exe",
  )
  let legacy_dbg_bin = path_join(
    root,
    "\{lib_rel}/_build/native/debug/build/cmd/cmd.exe",
  )
  let candidates = [rc2_rel_bin, rc2_dbg_bin, legacy_rel_bin, legacy_dbg_bin]
  for cand in candidates {
    if path_exists_any(cand) {
      return verify_candidate_matches_workspace_sha(
        label, "conventional build candidate", cand, verified_sha, scope_tag,
      )
    }
  }
  // 3. No override and no conventional candidate: run the private verified
  //    workspace build directly.
  Ok(verified_bin)
}

///|
fn resolve_adapter_runner_bin_with(
  root : String,
  env_bin : String?,
  scratch_root : String,
) -> Result[String, String] {
  resolve_workspace_cmd_bin(
    "adapter runner",
    "libs/adapter",
    "hoskinson/agentic_adapter",
    "selune-adapter-bin-cache",
    root,
    env_bin,
    scratch_root,
  )
}

///|
fn resolve_adapter_runner_bin() -> Result[String, String] {
  resolve_adapter_runner_bin_with(
    discover_platform_root(),
    get_env_opt("SELUNE_ADAPTER_BIN"),
    scratch_tmp_root(),
  )
}

///|
/// Gap V2-2 / O3: Execute a `selune-language-adapter/1` manifest's declared
/// `check_cmd` and `test_cmd` inside hermetic `bwrap --unshare-all` via the
/// pure-MoonBit `libs/adapter` runner, map results onto the exact 10 canonical
/// verdicts without silent upgrades, and persist HMAC-SHA256 signed
/// `moonbit-evidence/1` records under `.agentic/evidence/`.
pub fn cmd_validate_adapter(
  repo : String,
  manifest_path : String,
  candidate_id_opt : String?,
  timeout_s : Int,
) -> Result[Json, String] {
  ignore(ensure_agentic_dir(repo))
  let manifest_abs = realpath_or(manifest_path)
  if !is_file_follow(manifest_abs) {
    return Err("Adapter manifest not found: \{manifest_path}")
  }
  let manifest_raw = match read_file_str(manifest_abs) {
    Ok(s) => s
    Err(e) => return Err("Cannot read adapter manifest \{manifest_path}: \{e}")
  }
  let adapter_bin = match resolve_adapter_runner_bin() {
    Ok(b) => b
    Err(e) => return Err(e)
  }

  let mut target_dir = repo
  let mut subj_cand = "cand:repo:" + get_head_revision(repo)
  let mut closure = "cl:sha256:" +
    sha256_str_hex("adapter:" + manifest_abs + "|" + get_head_revision(repo))
  let mut defs : Array[String] = ["def:workspace/package/root"]
  let mut tree_tag : String? = None
  match candidate_id_opt {
    Some(cid_arg) if !cid_arg.is_empty() => {
      let cand = match sqlite_load_candidate(repo, cid_arg) {
        Ok(j) => j
        Err(e) => return Err(e)
      }
      let wt = jget_str_or(cand, "worktree", "")
      if !wt.is_empty() && is_dir_follow(wt) {
        target_dir = wt
      }
      subj_cand = jget_str_or(cand, "candidate_id", cid_arg)
      let c_cl = jget_str_or(cand, "closure_digest", "")
      if !c_cl.is_empty() {
        closure = c_cl
      }
      let ds = jget_str_arr(cand, "definitions")
      if !ds.is_empty() {
        defs = ds
      }
      tree_tag = jget_str(cand, "validated_tree")
    }
    _ => ()
  }

  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(_) => "tc:sha256:" + sha256_str_hex("adapter:" + manifest_raw)
  }
  let eff_timeout = if timeout_s < 1 { 60 } else { timeout_s }
  let run_res = match
    exec_cmd(
      [
        adapter_bin,
        "run-checks",
        manifest_abs,
        "--repo",
        target_dir,
        "--timeout-s",
        eff_timeout.to_string(),
        "--json",
      ],
      timeout_ms=(eff_timeout.to_int64() + 15L) * 1000L,
    ) {
    Ok(r) => r
    Err(e) => return Err("adapter runner exec failed: \{e}")
  }

  let report_json = match parse_json_str(run_res.stdout.trim().to_owned()) {
    Ok(j) => j
    Err(e) =>
      return Err(
        "adapter runner returned invalid JSON (exit=\{run_res.exit_code}): \{e}; stderr=\{run_res.stderr}",
      )
  }
  match jget_str(report_json, "error") {
    Some(err_str) if !err_str.is_empty() => return Err(err_str)
    _ => ()
  }

  let adapter_id = jget_str_or(report_json, "adapter_id", "lang:unknown")
  let language = jget_str_or(report_json, "language", "unknown")
  let manifest_digest = jget_str_or(
    report_json,
    "manifest_digest",
    "sha256:" + sha256_str_hex(manifest_raw),
  )
  let sb_policy = jget_str_or(report_json, "sandbox_policy", "direct_fallback")
  let raw_overall = jget_str_or(report_json, "result", "tool-error")
  let overall_result = if is_canonical_10_verdict(raw_overall) {
    raw_overall
  } else {
    "tool-error"
  }
  let checks_arr = jget_arr(report_json, "checks")

  let base_assumps : Array[String] = [
    sb_policy,
    "adapter:" + adapter_id,
    "manifest_digest:" + manifest_digest,
  ]
  match tree_tag {
    Some(t) if !t.is_empty() => base_assumps.push("git_tree:" + t)
    _ => ()
  }

  let evidence_records : Array[Json] = []
  let evidence_ids : Array[String] = []
  for ck in checks_arr {
    let ob = jget_str_or(ck, "obligation", "adapter_check")
    let raw_st = jget_str_or(ck, "result", "tool-error")
    let st = if is_canonical_10_verdict(raw_st) { raw_st } else { "tool-error" }
    let meth = "adapter:" + language
    let spec_dig = "spec:sha256:" +
      sha256_str_hex("\{adapter_id}|\{manifest_digest}|\{ob}")
    let ev = match
      make_immutable_evidence_record(
        subj_cand,
        closure,
        defs,
        ob,
        meth,
        tc_digest,
        st,
        eff_timeout,
        default_memory_mb,
        base_assumps,
        ck,
        spec_digest=Some(spec_dig),
        repo=Some(repo),
      ) {
      Ok(e) => e
      Err(e) => return Err(e)
    }
    match save_immutable_evidence(repo, ev) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    evidence_records.push(ev)
    evidence_ids.push(jget_str_or(ev, "evidence_id", ""))
  }

  let summary_spec_dig = "spec:sha256:" +
    sha256_str_hex("\{adapter_id}|\{manifest_digest}|adapter_validation")
  let summary_ev = match
    make_immutable_evidence_record(
      subj_cand,
      closure,
      defs,
      "adapter_validation",
      "adapter:" + language,
      tc_digest,
      overall_result,
      eff_timeout,
      default_memory_mb,
      base_assumps,
      report_json,
      spec_digest=Some(summary_spec_dig),
      repo=Some(repo),
    ) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match save_immutable_evidence(repo, summary_ev) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  evidence_records.push(summary_ev)
  evidence_ids.push(jget_str_or(summary_ev, "evidence_id", ""))

  let state = if overall_result == "passed" { "completed" } else { "failed" }
  Ok(
    jobj([
      ("schema", jstr("moonbit-adapter-validation/1")),
      ("adapter_id", jstr(adapter_id)),
      ("language", jstr(language)),
      ("manifest_path", jstr(manifest_abs)),
      ("manifest_digest", jstr(manifest_digest)),
      ("sandbox_policy", jstr(sb_policy)),
      ("candidate_id", jstr(subj_cand)),
      ("closure_digest", jstr(closure)),
      ("state", jstr(state)),
      ("result", jstr(overall_result)),
      ("checks", jarr(checks_arr)),
      ("evidence_ids", jstr_arr(evidence_ids)),
      ("evidence", jarr(evidence_records)),
    ]),
  )
}

///|
pub fn cmd_status(repo : String, handle_arg : String) -> Result[Json, String] {
  cmd_status_mode(repo, handle_arg, false)
}

///|
fn cmd_status_mode(
  repo : String,
  handle_arg : String,
  read_only : Bool,
) -> Result[Json, String] {
  let adir = if read_only {
    path_join(repo, ".agentic")
  } else {
    ensure_agentic_dir(repo)
  }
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
    match sqlite_load_evidence_mode(repo, ev_id, read_only) {
      Ok(ej) => refreshed.push(ej)
      Err(_) => ()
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

///|
/// Gap 73: Atomically cancel a candidate inside `.agentic/fact_store/index.sqlite`
/// (`candidate_overlays.status = 'cancelled'`, refusing already-`'committed'` candidates)
/// and clean up any active handle files and worktree/cell cleanly.
pub fn cmd_cancel(
  repo : String,
  candidate_id_opt : String?,
  handle_opt : String?,
  reason_opt : String?,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  let mut resolved_cand = match candidate_id_opt {
    Some(c) if !c.trim().is_empty() => c.trim().to_owned()
    _ => ""
  }
  let resolved_handle : String? = match handle_opt {
    Some(h) if !h.trim().is_empty() => Some(h.trim().to_owned())
    _ => None
  }
  match resolved_handle {
    Some(hid) => {
      let hfile = path_join(adir, "handles/\{safe_filename_id(hid)}.json")
      if !is_file_follow(hfile) {
        if resolved_cand.is_empty() {
          return Err("Validation handle not found: \{hid}")
        }
      } else {
        match read_json_file(hfile) {
          Ok(hdoc) => {
            let hcand = jget_str_or(hdoc, "candidate_id", "")
            if resolved_cand.is_empty() {
              resolved_cand = hcand
            } else if !hcand.is_empty() && hcand != resolved_cand {
              return Err(
                "handle_candidate_mismatch: handle \{hid} belongs to \{hcand}, not \{resolved_cand}",
              )
            }
          }
          Err(e) =>
            if resolved_cand.is_empty() {
              return Err(e)
            }
        }
      }
    }
    None => ()
  }
  if resolved_cand.is_empty() {
    return Err("cancel requires --candidate <id> or --handle <id>")
  }

  let (updated_cand, prev_status) = match
    sqlite_cancel_candidate(repo, resolved_cand, reason_opt) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let cancel_ts = match jget(updated_cand, "cancelled_at_unix_s") {
    Some(Number(n, ..)) => n.to_int64()
    _ => cli_sql_now_unix_s()
  }
  let eff_reason = jget_str_or(updated_cand, "cancel_reason", "cancelled_by_cli")

  // Update matching handle JSON files under `.agentic/handles/` atomically
  let updated_handles : Array[String] = []
  let hdir = path_join(adir, "handles")
  for fname in list_dir_sorted(hdir) {
    if !fname.has_suffix(".json") {
      continue
    }
    let hf = path_join(hdir, fname)
    match read_json_file(hf) {
      Ok(Object(hm)) => {
        let h_id = jget_str_or(Json::object(hm), "handle", "")
        let h_cand = jget_str_or(Json::object(hm), "candidate_id", "")
        let matches = h_cand == resolved_cand ||
          (match resolved_handle {
            Some(rh) => rh == h_id
            None => false
          })
        if matches {
          let out_m : Map[String, Json] = Map([])
          hm.each((k, v) => out_m[k] = v)
          out_m["state"] = jstr("cancelled")
          out_m["cancelled_at_unix_s"] = jint64(cancel_ts)
          out_m["cancel_reason"] = jstr(eff_reason)
          out_m["updated_at_ms"] = jint64(now_ms())
          ignore(write_json_atomic(hf, Json::object(out_m)))
          if !h_id.is_empty() {
            updated_handles.push(h_id)
          }
        }
      }
      _ => ()
    }
  }

  // Clean up any active worktree or libs/cells cell safely
  let mut wt_cleaned = false
  match (jget_str(updated_cand, "cell_hub"), jget_str(updated_cand, "cell_id")) {
    (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() => {
      abandon_and_reclaim_cell(chub, cid_cell, eff_reason)
      wt_cleaned = true
    }
    _ => {
      let wt = jget_str_or(updated_cand, "worktree", "")
      if !wt.is_empty() && is_dir_follow(wt) {
        let wt_root = realpath_or(path_join(adir, "worktrees"))
        let wt_real = realpath_or(wt)
        if path_relative_to(wt_real, wt_root) is Some(_) && wt_real != wt_root {
          if rmtree(wt_real) {
            wt_cleaned = true
          }
        }
      }
    }
  }

  // Append audit event to append-only SQLite `evidence_events` (D4)
  append_evidence_event(
    repo,
    [
      ("event", jstr("cancelled")),
      ("candidate_id", jstr(resolved_cand)),
      ("cancel_reason", jstr(eff_reason)),
      ("previous_status", jstr(prev_status)),
    ],
  )

  Ok(
    jobj([
      ("schema", jstr("moonbit-cancel-result/1")),
      ("candidate_id", jstr(resolved_cand)),
      (
        "handle",
        match resolved_handle {
          Some(h) => jstr(h)
          None =>
            match jget_str(updated_cand, "last_handle") {
              Some(lh) if !lh.is_empty() => jstr(lh)
              _ => jnull()
            }
        },
      ),
      ("status", jstr("cancelled")),
      ("previous_status", jstr(prev_status)),
      ("cancelled_at_unix_s", jint64(cancel_ts)),
      ("cancel_reason", jstr(eff_reason)),
      ("worktree_cleaned", jbool(wt_cleaned)),
      ("handles_updated", jstr_arr(updated_handles)),
      ("cancelTransport", jstr("agentic_cli_sqlite_v1")),
    ]),
  )
}
