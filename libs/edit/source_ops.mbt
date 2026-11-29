///|
/// Located function span inside a MoonBit source file.
#derive(Eq, @debug.Debug)
pub(all) struct FnSpan {
  decl_start : Int
  name_start : Int
  name_end : Int
  open_brace : Int
  close_brace : Int
  param_names : Array[String]
}

///|
/// Parses parameter names from a MoonBit parameter list `(a : Int, b~ : String)`.
fn parse_param_names_from_tokens(
  tokens : Array[LexToken],
  lparen : Int,
  rparen : Int,
) -> Array[String] {
  let names : Array[String] = []
  let mut depth = 0
  let mut expect_param = true
  let mut i = lparen + 1
  while i < rparen {
    let tok = tokens[i]
    match tok.kind {
      Whitespace | Comment => {
        i = i + 1
        continue
      }
      Symbol => {
        if tok.text == "(" || tok.text == "[" || tok.text == "{" {
          depth = depth + 1
        } else if tok.text == ")" || tok.text == "]" || tok.text == "}" {
          depth = depth - 1
        } else if tok.text == "," && depth == 0 {
          expect_param = true
        }
      }
      Ident => {
        if depth == 0 && expect_param {
          if tok.text != "_" {
            names.push(tok.text)
          }
          expect_param = false
        }
      }
      _ => ()
    }
    i = i + 1
  }
  names
}

///|
/// Locates a top-level function declaration by name (supports `foo` and `Type::foo`)
/// using token-accurate brace matching (ignoring strings and comments).
pub fn find_fn_definition(source : String, fn_name : String) -> FnSpan? {
  let tokens = lex_moonbit(source)
  let n = tokens.length()
  let mut brace_depth = 0
  let mut i = 0
  while i < n {
    let tok = tokens[i]
    if tok.kind == Symbol {
      if tok.text == "{" {
        brace_depth = brace_depth + 1
      } else if tok.text == "}" {
        if brace_depth > 0 {
          brace_depth = brace_depth - 1
        }
      }
      i = i + 1
      continue
    }
    if brace_depth == 0 && tok.kind == Ident && tok.text == "fn" {
      // Walk backward to include visibility / async modifiers on the same declaration.
      let mut decl_idx = i
      let mut back = prev_non_ws(tokens, i - 1)
      while back >= 0 {
        let bt = tokens[back]
        if bt.kind == Ident &&
          (bt.text == "pub" || bt.text == "priv" || bt.text == "async") {
          decl_idx = back
          back = prev_non_ws(tokens, back - 1)
        } else if bt.kind == Symbol && bt.text == ")" {
          // Handle pub(all) / pub(open)
          let mut k = back - 1
          while k >= 0 && !(tokens[k].kind == Symbol && tokens[k].text == "(") {
            k = k - 1
          }
          let before_lp = prev_non_ws(tokens, k - 1)
          if before_lp >= 0 &&
            tokens[before_lp].kind == Ident &&
            tokens[before_lp].text == "pub" {
            decl_idx = before_lp
            back = prev_non_ws(tokens, before_lp - 1)
          } else {
            break
          }
        } else {
          break
        }
      }

      // Skip optional generic type parameter list `[T, U]` right after `fn`.
      let mut j = next_non_ws(tokens, i + 1)
      if j >= 0 && tokens[j].kind == Symbol && tokens[j].text == "[" {
        let mut gdepth = 1
        j = j + 1
        while j < n && gdepth > 0 {
          if tokens[j].kind == Symbol && tokens[j].text == "[" {
            gdepth = gdepth + 1
          } else if tokens[j].kind == Symbol && tokens[j].text == "]" {
            gdepth = gdepth - 1
          }
          j = j + 1
        }
        j = next_non_ws(tokens, j)
      }

      if j < 0 || tokens[j].kind != Ident {
        i = i + 1
        continue
      }

      // Read function name: either `name` or `Type::method`.
      let name_start_tok = j
      let mut name_end_tok = j
      let mut full_name = tokens[j].text
      let after_first = next_non_ws(tokens, j + 1)
      if after_first >= 0 &&
        tokens[after_first].kind == Symbol &&
        tokens[after_first].text == "::" {
        let meth_tok = next_non_ws(tokens, after_first + 1)
        if meth_tok >= 0 && tokens[meth_tok].kind == Ident {
          full_name = full_name + "::" + tokens[meth_tok].text
          name_end_tok = meth_tok
        }
      }

      if full_name == fn_name {
        // Find parameter list (...) and opening brace {
        let mut scan = next_non_ws(tokens, name_end_tok + 1)
        let mut param_names : Array[String] = []
        if scan >= 0 && tokens[scan].kind == Symbol && tokens[scan].text == "(" {
          let lp = scan
          let mut pdepth = 1
          scan = scan + 1
          while scan < n && pdepth > 0 {
            if tokens[scan].kind == Symbol && tokens[scan].text == "(" {
              pdepth = pdepth + 1
            } else if tokens[scan].kind == Symbol && tokens[scan].text == ")" {
              pdepth = pdepth - 1
            }
            scan = scan + 1
          }
          let rp = scan - 1
          param_names = parse_param_names_from_tokens(tokens, lp, rp)
        }
        // Advance to opening brace `{` of body.
        while scan >= 0 && scan < n {
          if tokens[scan].kind == Symbol && tokens[scan].text == "{" {
            break
          }
          scan = scan + 1
        }
        if scan < n && tokens[scan].kind == Symbol && tokens[scan].text == "{" {
          let open_b = tokens[scan].start
          let mut bdepth = 1
          let mut k = scan + 1
          while k < n && bdepth > 0 {
            if tokens[k].kind == Symbol && tokens[k].text == "{" {
              bdepth = bdepth + 1
            } else if tokens[k].kind == Symbol && tokens[k].text == "}" {
              bdepth = bdepth - 1
            }
            if bdepth == 0 {
              return Some({
                decl_start: tokens[decl_idx].start,
                name_start: tokens[name_start_tok].start,
                name_end: tokens[name_end_tok].end,
                open_brace: open_b,
                close_brace: tokens[k].start,
                param_names,
              })
            }
            k = k + 1
          }
        }
      }
    }
    i = i + 1
  }
  None
}

///|
/// Replaces a char-index range `[start, end)` in a string.
fn replace_char_range(
  source : String,
  start : Int,
  end : Int,
  replacement : String,
) -> String {
  let chars = source.to_array()
  let buf = StringBuilder::StringBuilder()
  for i = 0; i < start; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.write_string(replacement)
  for i = end; i < chars.length(); i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Finds all char-index occurrences of `needle` inside `haystack`.
pub fn find_all_occurrences(haystack : String, needle : String) -> Array[Int] {
  let hc = haystack.to_array()
  let nc = needle.to_array()
  let out : Array[Int] = []
  if nc.is_empty() || nc.length() > hc.length() {
    return out
  }
  let limit = hc.length() - nc.length()
  let mut i = 0
  while i <= limit {
    let mut matched = true
    for j = 0; j < nc.length(); j = j + 1 {
      if hc[i + j] != nc[j] {
        matched = false
        break
      }
    }
    if matched {
      out.push(i)
      i = i + nc.length()
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn format_params(params : Array[ParamSpec]) -> String {
  let buf = StringBuilder::StringBuilder()
  for i = 0; i < params.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(", ")
    }
    let p = params[i]
    buf.write_string(p.name)
    buf.write_string(" : ")
    buf.write_string(p.type_expr)
    match p.default_value {
      Some(dv) => {
        buf.write_string(" = ")
        buf.write_string(dv)
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
fn format_fn_header(
  visibility : String?,
  is_async : Bool,
  name : String,
  params : Array[ParamSpec],
  return_type : String,
  raise_clause : String?,
) -> String {
  let buf = StringBuilder::StringBuilder()
  match visibility {
    Some(v) =>
      // In MoonBit 1.0 RC1, private functions omit `priv` (bare `fn`).
      if v != "" && v != "priv" {
        buf.write_string(v)
        buf.write_string(" ")
      }
    None => ()
  }
  if is_async {
    buf.write_string("async ")
  }
  buf.write_string("fn ")
  buf.write_string(name)
  buf.write_string("(")
  buf.write_string(format_params(params))
  buf.write_string(") -> ")
  buf.write_string(return_type)
  match raise_clause {
    Some(rc) =>
      if rc != "" {
        buf.write_string(" ")
        buf.write_string(rc)
      }
    None => ()
  }
  buf.write_string(" ")
  buf.to_string()
}

///|
/// Infers the MoonBit package name for a file path relative to the workspace.
pub fn infer_pkg_for_file(file : FileId) -> PackageId {
  let parts : Array[StringView] = file.split("/").collect()
  if parts.length() <= 1 {
    return "root"
  }
  let buf = StringBuilder::StringBuilder()
  for i = 0; i < parts.length() - 1; i = i + 1 {
    if i > 0 {
      buf.write_string("/")
    }
    buf.write_string(parts[i].to_owned())
  }
  buf.to_string()
}

///|
/// Clones a workspace file map so edits are atomic (rollback on any failure).
pub fn clone_files(files : Map[FileId, String]) -> Map[FileId, String] {
  let copy : Map[FileId, String] = Map([])
  files.each(fn(k, v) { copy[k] = v })
  copy
}

///|
/// Package import resolution status derived from `moon.pkg`.
priv enum PkgImportStatus {
  SamePackage
  ImportedAs(String)
  NotImported
  NoManifest
}

///|
/// Resolves and validates `(target_pkg, bare_name)` from a `SymbolHandle`,
/// refusing to silently discard a conflicting package qualifier (`@pkg.sym` or `pkg.sym`)
/// or a mismatched `sym.file` package path.
pub fn resolve_symbol_identity(
  sym : SymbolHandle,
) -> Result[(PackageId, String), EditError] {
  let mut bare_name = sym.name
  let mut name_qual : String? = None
  if sym.name.has_prefix("@") {
    match sym.name.split_once(".") {
      Some((q, rest)) => {
        name_qual = Some(q.clamped_view(start=1).to_owned())
        bare_name = rest.to_owned()
      }
      None => ()
    }
  } else if sym.name.contains(".") {
    match sym.name.split_once(".") {
      Some((q, rest)) => {
        name_qual = Some(q.to_owned())
        bare_name = rest.to_owned()
      }
      None => ()
    }
  }
  let target_pkg = if sym.pkg != "" {
    sym.pkg
  } else if sym.file != "" {
    infer_pkg_for_file(sym.file)
  } else {
    "root"
  }
  match name_qual {
    Some(q) =>
      if q != target_pkg && q != short_pkg_name(target_pkg) {
        return Err({
          code: "EDIT003",
          message: "symbol package qualifier conflicts with target package",
          expected: Some(target_pkg),
          actual: Some(q),
          logical: Some(sym.logical),
        })
      }
    None => ()
  }
  if sym.file != "" {
    let file_pkg = infer_pkg_for_file(sym.file)
    let root_compat = file_pkg == "root" && !target_pkg.contains("/")
    if file_pkg != target_pkg && !root_compat {
      return Err({
        code: "EDIT003",
        message: "symbol file path belongs to a different package than SymbolHandle.pkg",
        expected: Some(target_pkg),
        actual: Some(file_pkg),
        logical: Some(sym.logical),
      })
    }
  }
  Ok((target_pkg, bare_name))
}

///|
/// Inspects `caller_pkg`'s `moon.pkg` inside `files` to verify whether it imports `target_pkg`,
/// returning the exact local `@alias` (or `NotImported` when `moon.pkg` exists without importing it).
fn resolve_pkg_import_alias(
  files : Map[FileId, String],
  caller_pkg : PackageId,
  target_pkg : PackageId,
) -> PkgImportStatus {
  if caller_pkg == target_pkg {
    return SamePackage
  }
  let pkg_manifest_path = if caller_pkg == "root" {
    "moon.pkg"
  } else {
    caller_pkg + "/moon.pkg"
  }
  let manifest = match files.get(pkg_manifest_path) {
    Some(m) => m
    None => return NoManifest
  }
  let lines : Array[String] = manifest.split("\n").map(fn(v) { v.to_owned() }).collect()
  let mut in_import = false
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("import") && trimmed.contains("{") {
      in_import = true
      continue
    }
    if in_import {
      if trimmed.has_prefix("}") {
        in_import = false
        continue
      }
      // Match `"mod/path/to/pkg"` or `"mod/path/to/pkg" @alias`
      match trimmed.split_once("\"") {
        Some((_, after_first)) =>
          match after_first.split_once("\"") {
            Some((import_path_view, rest_view)) => {
              let import_path = import_path_view.to_owned()
              let matches_target = import_path == target_pkg ||
                import_path.has_suffix("/" + target_pkg)
              if matches_target {
                let rest = rest_view.trim().to_owned()
                if rest.has_prefix("@") {
                  let al_part = match rest.clamped_view(start=1).to_owned().split_once(",") {
                    Some((a, _)) => a.trim().to_owned()
                    None => rest.clamped_view(start=1).trim().to_owned()
                  }
                  return ImportedAs(al_part)
                }
                return ImportedAs(short_pkg_name(import_path))
              }
            }
            None => ()
          }
        None => ()
      }
    }
  }
  NotImported
}

///|
/// Applies a single `EditOp` to `files` in place, returning touched file paths or an `EditError`.
pub fn apply_single_op(
  op : EditOp,
  files : Map[FileId, String],
) -> Result[Array[FileId], EditError] {
  match op {
    Rename(sym, new_name) => {
      let (target_pkg, bare_name) = match resolve_symbol_identity(sym) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let check_ident = match new_name.split_once("::") {
        Some((_, meth)) => meth.to_owned()
        None => new_name
      }
      if !is_valid_ident(check_ident) {
        return Err({
          code: "EDIT001",
          message: "invalid rename target identifier",
          expected: Some("valid MoonBit identifier"),
          actual: Some(new_name),
          logical: Some(sym.logical),
        })
      }
      match files.get(sym.file) {
        None =>
          return Err({
            code: "EDIT003",
            message: "target file not found for Rename",
            expected: Some(sym.file),
            actual: None,
            logical: Some(sym.logical),
          })
        Some(src) => {
          if find_fn_definition(src, bare_name) is None {
            return Err({
              code: "EDIT003",
              message: "symbol definition not found for Rename",
              expected: Some(bare_name),
              actual: Some(sym.file),
              logical: Some(sym.logical),
            })
          }
          if new_name != bare_name && find_fn_definition(src, new_name) is Some(_) {
            return Err({
              code: "EDIT007",
              message: "rename target collides with an existing definition in the same file",
              expected: Some("unused symbol name"),
              actual: Some(new_name),
              logical: Some(sym.logical),
            })
          }
        }
      }
      let touched : Array[FileId] = []
      let keys : Array[FileId] = []
      files.each(fn(k, _) { keys.push(k) })
      keys.sort()
      for path in keys {
        if !path.has_suffix(".mbt") {
          continue
        }
        let raw_file_pkg = infer_pkg_for_file(path)
        let file_pkg = if raw_file_pkg == "root" && !target_pkg.contains("/") {
          target_pkg
        } else {
          raw_file_pkg
        }
        let (import_alias, allow_unverified) = match
          resolve_pkg_import_alias(files, file_pkg, target_pkg) {
          SamePackage => (None, false)
          ImportedAs(al) => (Some(al), false)
          NotImported => continue
          NoManifest => (None, true)
        }
        let content = files[path]
        match
          rewrite_symbol_refs_scoped(
            content,
            file_pkg,
            target_pkg,
            import_alias,
            allow_unverified,
            bare_name,
            new_name,
            [],
          ) {
          Err(msg) =>
            return Err({
              code: "EDIT007",
              message: msg,
              expected: Some(new_name),
              actual: Some(path),
              logical: Some(sym.logical),
            })
          Ok((updated, count)) =>
            if count > 0 {
              files[path] = updated
              touched.push(path)
            }
        }
      }
      Ok(touched)
    }

    ReplaceBody(sym, expr_patch) => {
      match files.get(sym.file) {
        None =>
          return Err({
            code: "EDIT003",
            message: "target file not found for ReplaceBody",
            expected: Some(sym.file),
            actual: None,
            logical: Some(sym.logical),
          })
        Some(src) => {
          match find_fn_definition(src, sym.name) {
            None =>
              return Err({
                code: "EDIT003",
                message: "target function not found for ReplaceBody",
                expected: Some(sym.name),
                actual: Some(sym.file),
                logical: Some(sym.logical),
              })
            Some(span) => {
              let chars = src.to_array()
              let current_body = slice_chars(
                chars,
                span.open_brace + 1,
                span.close_brace,
              )
              let next_body = match expr_patch {
                WholeBody(raw) => "\n" + raw + "\n"
                ReplaceSnippet(old~, new~) => {
                  let occs = find_all_occurrences(current_body, old)
                  if occs.length() != 1 {
                    return Err({
                      code: "EDIT004",
                      message: "ReplaceSnippet requires a unique match inside target body",
                      expected: Some("1 occurrence of '" + old + "'"),
                      actual: Some(occs.length().to_string() + " occurrences"),
                      logical: Some(sym.logical),
                    })
                  }
                  let idx = occs[0]
                  replace_char_range(
                    current_body,
                    idx,
                    idx + old.to_array().length(),
                    new,
                  )
                }
              }
              let updated = replace_char_range(
                src,
                span.open_brace + 1,
                span.close_brace,
                next_body,
              )
              match check_balanced_delimiters(updated) {
                Err(msg) =>
                  return Err({
                    code: "EDIT006",
                    message: "ReplaceBody produced malformed delimiters: " + msg,
                    expected: Some("balanced MoonBit source"),
                    actual: Some(sym.file),
                    logical: Some(sym.logical),
                  })
                Ok(_) => {
                  files[sym.file] = updated
                  Ok([sym.file])
                }
              }
            }
          }
        }
      }
    }

    ChangeSignature(sym, sig_patch) => {
      match files.get(sym.file) {
        None =>
          return Err({
            code: "EDIT003",
            message: "target file not found for ChangeSignature",
            expected: Some(sym.file),
            actual: None,
            logical: Some(sym.logical),
          })
        Some(src) => {
          match find_fn_definition(src, sym.name) {
            None =>
              return Err({
                code: "EDIT003",
                message: "target function not found for ChangeSignature",
                expected: Some(sym.name),
                actual: Some(sym.file),
                logical: Some(sym.logical),
              })
            Some(span) => {
              let effective_name = match sig_patch.new_name {
                Some(nm) => nm
                None => sym.name
              }
              let new_header = format_fn_header(
                sig_patch.visibility,
                sig_patch.is_async,
                effective_name,
                sig_patch.params,
                sig_patch.return_type,
                sig_patch.raise_clause,
              )
              let updated = replace_char_range(
                src,
                span.decl_start,
                span.open_brace,
                new_header,
              )
              match check_balanced_delimiters(updated) {
                Err(msg) =>
                  return Err({
                    code: "EDIT006",
                    message: "ChangeSignature produced malformed header: " + msg,
                    expected: Some("balanced MoonBit source"),
                    actual: Some(sym.file),
                    logical: Some(sym.logical),
                  })
                Ok(_) => ()
              }
              files[sym.file] = updated
              let touched : Array[FileId] = [sym.file]
              let seen_file : Map[String, Bool] = Map([])
              seen_file[sym.file] = true
              for cu in sig_patch.call_site_updates {
                match files.get(cu.file) {
                  None =>
                    return Err({
                      code: "EDIT003",
                      message: "call-site file not found during ChangeSignature",
                      expected: Some(cu.file),
                      actual: None,
                      logical: Some(cu.caller),
                    })
                  Some(csrc) => {
                    let occs = find_all_occurrences(csrc, cu.old_call)
                    if occs.length() != 1 {
                      return Err({
                        code: "EDIT004",
                        message: "ChangeSignature call-site update requires unique match",
                        expected: Some("1 occurrence of '" + cu.old_call + "'"),
                        actual: Some(occs.length().to_string() + " occurrences"),
                        logical: Some(cu.caller),
                      })
                    }
                    let idx = occs[0]
                    let cupdated = replace_char_range(
                      csrc,
                      idx,
                      idx + cu.old_call.to_array().length(),
                      cu.new_call,
                    )
                    files[cu.file] = cupdated
                    if !seen_file.contains(cu.file) {
                      seen_file[cu.file] = true
                      touched.push(cu.file)
                    }
                  }
                }
              }
              Ok(touched)
            }
          }
        }
      }
    }

    ExtractFunction(eh, spec) => {
      if !is_valid_ident(spec.new_fn_name) {
        return Err({
          code: "EDIT001",
          message: "invalid extracted function name",
          expected: Some("valid MoonBit identifier"),
          actual: Some(spec.new_fn_name),
          logical: Some(spec.new_logical_id),
        })
      }
      match files.get(eh.enclosing.file) {
        None =>
          return Err({
            code: "EDIT003",
            message: "enclosing file not found for ExtractFunction",
            expected: Some(eh.enclosing.file),
            actual: None,
            logical: Some(eh.enclosing.logical),
          })
        Some(src) => {
          if find_fn_definition(src, spec.new_fn_name) is Some(_) {
            return Err({
              code: "EDIT007",
              message: "extracted function name already exists in file",
              expected: Some("unique function name"),
              actual: Some(spec.new_fn_name),
              logical: Some(spec.new_logical_id),
            })
          }
          match find_fn_definition(src, eh.enclosing.name) {
            None =>
              return Err({
                code: "EDIT003",
                message: "enclosing function not found for ExtractFunction",
                expected: Some(eh.enclosing.name),
                actual: Some(eh.enclosing.file),
                logical: Some(eh.enclosing.logical),
              })
            Some(span) => {
              let chars = src.to_array()
              let body = slice_chars(chars, span.open_brace + 1, span.close_brace)
              let occs = find_all_occurrences(body, eh.expr_text)
              let target_idx = if eh.occurrence == 0 {
                if occs.length() != 1 {
                  return Err({
                    code: "EDIT004",
                    message: "ExtractFunction expression must match uniquely inside enclosing body",
                    expected: Some("1 occurrence of '" + eh.expr_text + "'"),
                    actual: Some(occs.length().to_string() + " occurrences"),
                    logical: Some(eh.enclosing.logical),
                  })
                }
                occs[0]
              } else {
                if eh.occurrence < 1 || eh.occurrence > occs.length() {
                  return Err({
                    code: "EDIT004",
                    message: "ExtractFunction occurrence index out of bounds",
                    expected: Some("occurrence 1.." + occs.length().to_string()),
                    actual: Some(eh.occurrence.to_string()),
                    logical: Some(eh.enclosing.logical),
                  })
                }
                occs[eh.occurrence - 1]
              }
              let args_buf = StringBuilder::StringBuilder()
              for i = 0; i < spec.call_args.length(); i = i + 1 {
                if i > 0 {
                  args_buf.write_string(", ")
                }
                args_buf.write_string(spec.call_args[i])
              }
              let call_expr = spec.new_fn_name + "(" + args_buf.to_string() + ")"
              let new_body = replace_char_range(
                body,
                target_idx,
                target_idx + eh.expr_text.to_array().length(),
                call_expr,
              )
              let vis_opt = if spec.visibility == "" {
                None
              } else {
                Some(spec.visibility)
              }
              let new_fn_header = format_fn_header(
                vis_opt,
                false,
                spec.new_fn_name,
                spec.params,
                spec.return_type,
                None,
              )
              let extracted_decl = "\n\n///|\n" +
                new_fn_header +
                "{\n  " +
                eh.expr_text +
                "\n}"
              let with_body = replace_char_range(
                src,
                span.open_brace + 1,
                span.close_brace,
                new_body,
              )
              let delta = new_body.to_array().length() - body.to_array().length()
              let insert_at = span.close_brace + 1 + delta
              let final_src = replace_char_range(
                with_body,
                insert_at,
                insert_at,
                extracted_decl,
              )
              match check_balanced_delimiters(final_src) {
                Err(msg) =>
                  return Err({
                    code: "EDIT006",
                    message: "ExtractFunction produced malformed source: " + msg,
                    expected: Some("balanced MoonBit source"),
                    actual: Some(eh.enclosing.file),
                    logical: Some(spec.new_logical_id),
                  })
                Ok(_) => {
                  files[eh.enclosing.file] = final_src
                  Ok([eh.enclosing.file])
                }
              }
            }
          }
        }
      }
    }

    AddDependency(pkg_id, constraint) => {
      // Primary MoonBit 1.0 RC1 manifest: moon.mod DSL
      let dep_spec = if constraint == "" {
        "\"" + pkg_id + "\""
      } else if constraint.has_prefix("@") {
        "\"" + pkg_id + constraint + "\""
      } else {
        "\"" + pkg_id + "@" + constraint + "\""
      }
      match files.get("moon.mod") {
        Some(content) => {
          let updated = add_dep_to_moon_mod(content, pkg_id, dep_spec)
          files["moon.mod"] = updated
          Ok(["moon.mod"])
        }
        None =>
          Err({
            code: "EDIT003",
            message: "moon.mod manifest not found for AddDependency",
            expected: Some("moon.mod"),
            actual: None,
            logical: None,
          })
      }
    }

    RemoveDependency(pkg_id) => {
      match files.get("moon.mod") {
        Some(content) => {
          match remove_dep_from_moon_mod(content, pkg_id) {
            None =>
              Err({
                code: "EDIT003",
                message: "dependency not present in moon.mod",
                expected: Some(pkg_id),
                actual: Some("not found"),
                logical: None,
              })
            Some(updated) => {
              files["moon.mod"] = updated
              Ok(["moon.mod"])
            }
          }
        }
        None =>
          Err({
            code: "EDIT003",
            message: "moon.mod manifest not found for RemoveDependency",
            expected: Some("moon.mod"),
            actual: None,
            logical: None,
          })
      }
    }

    ReplaceFileRegion(file_id, start_anchor, end_anchor, replacement) => {
      match files.get(file_id) {
        None =>
          return Err({
            code: "EDIT003",
            message: "target file not found for ReplaceFileRegion",
            expected: Some(file_id),
            actual: None,
            logical: None,
          })
        Some(src) => {
          let s_occs = find_all_occurrences(src, start_anchor.text)
          if s_occs.length() != 1 {
            return Err({
              code: "EDIT004",
              message: "ReplaceFileRegion start anchor must match uniquely",
              expected: Some("1 occurrence of '" + start_anchor.text + "'"),
              actual: Some(s_occs.length().to_string() + " occurrences"),
              logical: None,
            })
          }
          let e_occs = find_all_occurrences(src, end_anchor.text)
          if e_occs.length() != 1 {
            return Err({
              code: "EDIT004",
              message: "ReplaceFileRegion end anchor must match uniquely",
              expected: Some("1 occurrence of '" + end_anchor.text + "'"),
              actual: Some(e_occs.length().to_string() + " occurrences"),
              logical: None,
            })
          }
          let s_idx = s_occs[0]
          let e_idx = e_occs[0]
          let e_end = e_idx + end_anchor.text.to_array().length()
          if s_idx > e_idx {
            return Err({
              code: "EDIT004",
              message: "ReplaceFileRegion start anchor occurs after end anchor",
              expected: Some("start <= end"),
              actual: Some(s_idx.to_string() + " > " + e_idx.to_string()),
              logical: None,
            })
          }
          let updated = replace_char_range(src, s_idx, e_end, replacement)
          files[file_id] = updated
          Ok([file_id])
        }
      }
    }
  }
}

///|
fn add_dep_to_moon_mod(
  content : String,
  pkg_id : PackageId,
  dep_spec : String,
) -> String {
  let lines : Array[String] = content.split("\n").map(fn(v) { v.to_owned() }).collect()
  // Check if pkg_id already appears inside an import block; update it in place.
  let prefix_quote = "\"" + pkg_id
  let mut found = false
  let mut in_import = false
  let mut import_close_idx = -1
  let out : Array[String] = []
  for i = 0; i < lines.length(); i = i + 1 {
    let line = lines[i]
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("import") && trimmed.contains("{") {
      in_import = true
      out.push(line)
      continue
    }
    if in_import {
      if trimmed == "}" {
        in_import = false
        import_close_idx = out.length()
        out.push(line)
        continue
      }
      if trimmed.has_prefix(prefix_quote + "@") ||
        trimmed.has_prefix(prefix_quote + "\"") {
        found = true
        out.push("  " + dep_spec + ",")
        continue
      }
    }
    out.push(line)
  }
  if found {
    return join_lines(out)
  }
  if import_close_idx >= 0 {
    let inserted : Array[String] = []
    for i = 0; i < out.length(); i = i + 1 {
      if i == import_close_idx {
        inserted.push("  " + dep_spec + ",")
      }
      inserted.push(out[i])
    }
    return join_lines(inserted)
  }
  // No import block yet — append one.
  let trimmed_end = content.trim_end().to_owned()
  trimmed_end + "\n\nimport {\n  " + dep_spec + ",\n}\n"
}

///|
fn remove_dep_from_moon_mod(
  content : String,
  pkg_id : PackageId,
) -> String? {
  let lines : Array[String] = content.split("\n").map(fn(v) { v.to_owned() }).collect()
  let prefix_quote = "\"" + pkg_id
  let mut removed = false
  let mut in_import = false
  let out : Array[String] = []
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("import") && trimmed.contains("{") {
      in_import = true
      out.push(line)
      continue
    }
    if in_import {
      if trimmed == "}" {
        in_import = false
        out.push(line)
        continue
      }
      if trimmed.has_prefix(prefix_quote + "@") ||
        trimmed.has_prefix(prefix_quote + "\"") {
        removed = true
        continue
      }
    }
    out.push(line)
  }
  if removed {
    Some(join_lines(out))
  } else {
    None
  }
}

///|
fn join_lines(lines : Array[String]) -> String {
  let buf = StringBuilder::StringBuilder()
  for i = 0; i < lines.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('\n')
    }
    buf.write_string(lines[i])
  }
  buf.to_string()
}

///|
/// Atomically applies all operations in an EditPlan onto a copy of `files`.
/// Either all operations succeed and the updated file map + touched file list are returned,
/// or an EditError is returned and the caller's original map is untouched.
pub fn apply_plan_to_files(
  plan : EditPlan,
  files : Map[FileId, String],
) -> Result[(Map[FileId, String], Array[FileId]), EditError] {
  let working = clone_files(files)
  let touched : Array[FileId] = []
  let seen : Map[String, Bool] = Map([])
  for op in plan.operations {
    match apply_single_op(op, working) {
      Err(e) => return Err(e)
      Ok(paths) =>
        for p in paths {
          if !seen.contains(p) {
            seen[p] = true
            touched.push(p)
          }
        }
    }
  }
  touched.sort()
  Ok((working, touched))
}
