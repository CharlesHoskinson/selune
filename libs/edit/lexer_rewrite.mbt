///|
/// MoonBit lexical token classification for safe, comment/literal-preserving rewrites.
#derive(Eq, @debug.Debug)
pub(all) enum LexKind {
  Ident
  PkgQual
  StringLit
  CharLit
  Comment
  MultilineStr
  Symbol
  Whitespace
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LexToken {
  kind : LexKind
  text : String
  start : Int
  end : Int
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_continue(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn slice_chars(chars : Array[Char], start : Int, end : Int) -> String {
  let buf = StringBuilder::StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Tokenizes MoonBit source without losing a single character (concatenation == input).
pub fn lex_moonbit(source : String) -> Array[LexToken] {
  let chars = source.to_array()
  let n = chars.length()
  let tokens : Array[LexToken] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    // Whitespace
    if is_ws(c) {
      let start = i
      while i < n && is_ws(chars[i]) {
        i = i + 1
      }
      tokens.push({
        kind: Whitespace,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Line comment // or ///
    if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      let start = i
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      tokens.push({
        kind: Comment,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // MoonBit raw multiline string literal line #|... or $|...
    if (c == '#' || c == '$') && i + 1 < n && chars[i + 1] == '|' {
      let start = i
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      tokens.push({
        kind: MultilineStr,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Double-quoted string literal "..."
    if c == '"' {
      let start = i
      i = i + 1
      while i < n {
        if chars[i] == '\\' && i + 1 < n {
          i = i + 2
        } else if chars[i] == '"' {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      tokens.push({
        kind: StringLit,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Char literal '...'
    if c == '\'' {
      let start = i
      i = i + 1
      while i < n {
        if chars[i] == '\\' && i + 1 < n {
          i = i + 2
        } else if chars[i] == '\'' {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      tokens.push({
        kind: CharLit,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Package qualifier @pkg or @pkg/sub
    if c == '@' && i + 1 < n && is_ident_start(chars[i + 1]) {
      let start = i
      i = i + 1
      while i < n && (is_ident_continue(chars[i]) || chars[i] == '/') {
        i = i + 1
      }
      tokens.push({
        kind: PkgQual,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Identifier
    if is_ident_start(c) {
      let start = i
      i = i + 1
      while i < n && is_ident_continue(chars[i]) {
        i = i + 1
      }
      tokens.push({
        kind: Ident,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Two-character operators ::, ->, =>
    if (c == ':' && i + 1 < n && chars[i + 1] == ':') ||
      (c == '-' && i + 1 < n && chars[i + 1] == '>') ||
      (c == '=' && i + 1 < n && chars[i + 1] == '>') {
      let start = i
      i = i + 2
      tokens.push({
        kind: Symbol,
        text: slice_chars(chars, start, i),
        start,
        end: i,
      })
      continue
    }
    // Single symbol/digit
    let start = i
    i = i + 1
    tokens.push({
      kind: Symbol,
      text: slice_chars(chars, start, i),
      start,
      end: i,
    })
  }
  tokens
}

///|
/// Reassembles tokens back into exact source text.
pub fn tokens_to_string(tokens : Array[LexToken]) -> String {
  let buf = StringBuilder::StringBuilder()
  for tok in tokens {
    buf.write_string(tok.text)
  }
  buf.to_string()
}

///|
fn next_non_ws(tokens : Array[LexToken], start : Int) -> Int {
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
fn prev_non_ws(tokens : Array[LexToken], start : Int) -> Int {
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
/// Checks whether `tokens` have balanced (), {}, [] outside strings and comments.
pub fn check_balanced_delimiters(source : String) -> Result[Unit, String] {
  let tokens = lex_moonbit(source)
  let stack : Array[Char] = []
  for tok in tokens {
    if tok.kind == Symbol {
      match tok.text {
        "(" => stack.push(')')
        "{" => stack.push('}')
        "[" => stack.push(']')
        ")" | "}" | "]" => {
          if stack.is_empty() {
            return Err("unmatched closing delimiter '" + tok.text + "'")
          }
          let expected = stack.pop().unwrap()
          let actual = tok.text.to_array()[0]
          if expected != actual {
            return Err(
              "mismatched delimiter: expected '" +
              expected.to_string() +
              "', found '" +
              tok.text +
              "'",
            )
          }
        }
        _ => ()
      }
    }
  }
  if !stack.is_empty() {
    let missing = stack[stack.length() - 1]
    return Err("unclosed delimiter, expected '" + missing.to_string() + "'")
  }
  Ok(())
}

///|
/// Collects all local variable names bound inside a function body (plus supplied params).
/// Used to detect variable capture / shadowing hazards during semantic rename replay.
pub fn collect_local_bindings(
  body : String,
  param_names : Array[String],
) -> Array[String] {
  let bindings : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for p in param_names {
    if !seen.contains(p) && p != "_" {
      seen[p] = true
      bindings.push(p)
    }
  }
  let tokens = lex_moonbit(body)
  let n = tokens.length()
  let mut i = 0
  while i < n {
    let tok = tokens[i]
    if tok.kind == Ident && (tok.text == "let" || tok.text == "for") {
      let mut j = next_non_ws(tokens, i + 1)
      if j >= 0 && tokens[j].kind == Ident && tokens[j].text == "mut" {
        j = next_non_ws(tokens, j + 1)
      }
      if j >= 0 {
        if tokens[j].kind == Ident {
          let name = tokens[j].text
          if !seen.contains(name) && name != "_" {
            seen[name] = true
            bindings.push(name)
          }
        } else if tokens[j].kind == Symbol && tokens[j].text == "(" {
          // Tuple destructuring: let (a, b) = ...
          let mut k = j + 1
          let mut depth = 1
          while k < n && depth > 0 {
            if tokens[k].kind == Symbol && tokens[k].text == "(" {
              depth = depth + 1
            } else if tokens[k].kind == Symbol && tokens[k].text == ")" {
              depth = depth - 1
            } else if tokens[k].kind == Ident && depth == 1 {
              let name = tokens[k].text
              if !seen.contains(name) && name != "_" {
                seen[name] = true
                bindings.push(name)
              }
            }
            k = k + 1
          }
        }
      }
    }
    i = i + 1
  }
  bindings
}

///|
fn list_contains(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn matches_pkg_qualifier(
  qual_text : String,
  target_pkg : PackageId,
  explicit_alias : String?,
) -> Bool {
  // qual_text starts with "@", e.g., "@left" or "@packages/left"
  let stripped = qual_text.clamped_view(start=1).to_owned()
  match explicit_alias {
    Some(al) => stripped == al || stripped == target_pkg
    None => stripped == target_pkg || stripped == short_pkg_name(target_pkg)
  }
}

///|
/// Rewrites references to `old_name` -> `new_name` in MoonBit code while:
/// 1. Preserving comments, string literals, multiline `#|`/`$|` literals, and char literals untouched.
/// 2. Enforcing exact package identity (`pkg_context == target_pkg`) for unqualified references,
///    so independent packages (even with the same leaf directory name!) are NEVER touched.
/// 3. Using verified `import_alias` when rewriting cross-package `@alias.old_name` calls.
/// 4. Failing closed if rewriting an unqualified reference would be captured by a local binding.
pub fn rewrite_symbol_refs_scoped(
  code : String,
  pkg_context : PackageId,
  target_pkg : PackageId,
  import_alias : String?,
  allow_unverified_cross_pkg : Bool,
  old_name : String,
  new_name : String,
  param_names : Array[String],
) -> Result[(String, Int), String] {
  if old_name == new_name {
    return Ok((code, 0))
  }
  let same_pkg = pkg_context == target_pkg
  if !same_pkg && import_alias is None && !allow_unverified_cross_pkg {
    return Ok((code, 0))
  }
  let tokens = lex_moonbit(code)
  let local_bindings = collect_local_bindings(code, param_names)
  let old_shadowed_locally = list_contains(local_bindings, old_name)
  let new_collides_locally = list_contains(local_bindings, new_name)

  // Check if old_name is a qualified method like "Type::method"
  let mut method_parts : (String, String)? = None
  match old_name.split_once("::") {
    Some((ty, meth)) => method_parts = Some((ty.to_owned(), meth.to_owned()))
    None => ()
  }
  let new_method_name = match new_name.split_once("::") {
    Some((_, meth)) => meth.to_owned()
    None => new_name
  }

  let out : Array[LexToken] = []
  let mut count = 0
  let n = tokens.length()
  let mut i = 0
  while i < n {
    let tok = tokens[i]
    // Case A: Method form `Type::old_method` (same package, or preceded by matching `@alias.`)
    match method_parts {
      Some((ty_name, old_meth)) => {
        if tok.kind == Ident && tok.text == ty_name {
          let prev = prev_non_ws(tokens, i - 1)
          let mut method_pkg_ok = same_pkg
          if prev >= 0 && tokens[prev].kind == Symbol && tokens[prev].text == "." {
            let p2 = prev_non_ws(tokens, prev - 1)
            method_pkg_ok = p2 >= 0 &&
              tokens[p2].kind == PkgQual &&
              matches_pkg_qualifier(tokens[p2].text, target_pkg, import_alias)
          }
          if method_pkg_ok {
            let sep = next_non_ws(tokens, i + 1)
            if sep >= 0 && tokens[sep].kind == Symbol && tokens[sep].text == "::" {
              let m_idx = next_non_ws(tokens, sep + 1)
              if m_idx >= 0 &&
                tokens[m_idx].kind == Ident &&
                tokens[m_idx].text == old_meth {
                for k = i; k < m_idx; k = k + 1 {
                  out.push(tokens[k])
                }
                out.push({
                  kind: Ident,
                  text: new_method_name,
                  start: tokens[m_idx].start,
                  end: tokens[m_idx].end,
                })
                count = count + 1
                i = m_idx + 1
                continue
              }
            }
          }
        }
      }
      None => ()
    }

    // Case B: Qualified reference `@pkg.old_name`
    if method_parts is None &&
      tok.kind == PkgQual &&
      matches_pkg_qualifier(tok.text, target_pkg, import_alias) {
      let dot = next_non_ws(tokens, i + 1)
      if dot >= 0 && tokens[dot].kind == Symbol && tokens[dot].text == "." {
        let id_idx = next_non_ws(tokens, dot + 1)
        if id_idx >= 0 &&
          tokens[id_idx].kind == Ident &&
          tokens[id_idx].text == old_name {
          for k = i; k < id_idx; k = k + 1 {
            out.push(tokens[k])
          }
          out.push({
            kind: Ident,
            text: new_name,
            start: tokens[id_idx].start,
            end: tokens[id_idx].end,
          })
          count = count + 1
          i = id_idx + 1
          continue
        }
      }
    }

    // Case C: Unqualified reference `old_name` strictly in exact same package
    if method_parts is None &&
      same_pkg &&
      tok.kind == Ident &&
      tok.text == old_name {
      let prev = prev_non_ws(tokens, i - 1)
      let is_member_access = prev >= 0 &&
        tokens[prev].kind == Symbol &&
        (tokens[prev].text == "." || tokens[prev].text == "::")
      let is_binding_decl = prev >= 0 &&
        tokens[prev].kind == Ident &&
        (tokens[prev].text == "let" || tokens[prev].text == "mut")
      if !is_member_access && !is_binding_decl && !old_shadowed_locally {
        if new_collides_locally {
          return Err(
            "shadowing conflict: renaming '" +
            old_name +
            "' to '" +
            new_name +
            "' would be captured by local binding '" +
            new_name +
            "'",
          )
        }
        out.push({
          kind: Ident,
          text: new_name,
          start: tok.start,
          end: tok.end,
        })
        count = count + 1
        i = i + 1
        continue
      }
    }

    out.push(tok)
    i = i + 1
  }
  Ok((tokens_to_string(out), count))
}

///|
/// Backwards-compatible wrapper for `rewrite_symbol_refs_scoped` (used when no moon.pkg
/// manifest map is supplied; still enforces exact `pkg_context == target_pkg` for
/// unqualified references and preserves all string/char/comment literals).
pub fn rewrite_symbol_refs(
  code : String,
  pkg_context : PackageId,
  target_pkg : PackageId,
  old_name : String,
  new_name : String,
  param_names : Array[String],
) -> Result[(String, Int), String] {
  rewrite_symbol_refs_scoped(
    code,
    pkg_context,
    target_pkg,
    None,
    true,
    old_name,
    new_name,
    param_names,
  )
}
