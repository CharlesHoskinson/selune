///|
/// Pure MoonBit parsing utilities for read-only MoonBit workspace indexing:
/// parses `moon.mod`, `moon.pkg`, `pkg.generated.mbti`, symbol definition spans,
/// and cross-package `@<leaf>.<fn>(` call sites with zero regex library dependency.

///|
#derive(Debug, Eq)
pub(all) struct MbtiDecl {
  name : String
  kind : String
  visibility : String
  signature : String
}

///|
#derive(Debug, Eq)
pub(all) struct CrossPkgCall {
  callee_leaf : String
  callee_fn : String
  line : Int
  col : Int
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn is_lower_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '_'
}

///|
fn is_pkg_char(ch : Char) -> Bool {
  is_ident_char(ch) || ch == '.' || ch == '/' || ch == '-'
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for seg in text.split("\n") {
    let s = seg.to_owned()
    if s.has_suffix("\r") {
      out.push(s[:s.length() - 1].to_owned())
    } else {
      out.push(s)
    }
  }
  out
}

///|
fn trim_ascii(s : String) -> String {
  let chars = s.to_array()
  let mut a = 0
  let mut b = chars.length()
  while a < b &&
        (chars[a] == ' ' || chars[a] == '\t' || chars[a] == '\r' || chars[a] == '\n') {
    a = a + 1
  }
  while b > a &&
        (
          chars[b - 1] == ' ' ||
          chars[b - 1] == '\t' ||
          chars[b - 1] == '\r' ||
          chars[b - 1] == '\n'
        ) {
    b = b - 1
  }
  let sb = StringBuilder()
  for i = a; i < b; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Parse module `name = "..."` from `moon.mod` text.
pub fn parse_moon_mod_name(mod_text : String, fallback : String) -> String {
  for raw_line in split_lines(mod_text) {
    let line = trim_ascii(raw_line)
    if line.has_prefix("name") {
      let rest = trim_ascii(line[4:].to_owned())
      if rest.has_prefix("=") {
        let rhs = trim_ascii(rest[1:].to_owned())
        if rhs.has_prefix("\"") {
          let inner = rhs[1:].to_owned()
          match inner.find("\"") {
            Some(end_idx) => {
              let found = inner[:end_idx].to_owned()
              if found.length() > 0 {
                return found
              }
            }
            None => ()
          }
        }
      }
    }
  }
  fallback
}

///|
/// Extract sorted deduplicated quoted import strings from a `moon.pkg` file.
pub fn parse_moon_pkg_imports(pkg_text : String) -> Array[String] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[String] = []
  let chars = pkg_text.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '"' {
      i = i + 1
      let sb = StringBuilder()
      let mut valid = true
      while i < n && chars[i] != '"' {
        let c = chars[i]
        if !is_pkg_char(c) {
          valid = false
        }
        sb.write_char(c)
        i = i + 1
      }
      if i < n && chars[i] == '"' {
        i = i + 1
        let tok = sb.to_string()
        if valid && tok.length() > 0 && !seen.contains(tok) {
          seen.set(tok, true)
          out.push(tok)
        }
      }
    } else {
      i = i + 1
    }
  }
  out.sort_by(lex_compare)
  out
}

///|
/// Extract exported top-level declarations from `pkg.generated.mbti`.
pub fn parse_mbti_declarations(mbti_text : String) -> Array[MbtiDecl] {
  let decls : Array[MbtiDecl] = []
  let lines = split_lines(mbti_text)
  let mut i = 0
  while i < lines.length() {
    let line = trim_ascii(lines[i])
    if !line.has_prefix("pub") {
      i = i + 1
      continue
    }
    let mut rest = line[3:].to_owned()
    let mut vis_mod = ""
    if rest.has_prefix("(") {
      match rest.find(")") {
        Some(close_idx) => {
          vis_mod = rest[1:close_idx].to_owned()
          rest = rest[close_idx + 1:].to_owned()
        }
        None => {
          i = i + 1
          continue
        }
      }
    }
    if !(rest.has_prefix(" ") || rest.has_prefix("\t")) {
      i = i + 1
      continue
    }
    rest = trim_ascii(rest)
    if rest.has_prefix("fn ") || rest.has_prefix("fn\t") {
      let after_fn = trim_ascii(rest[2:].to_owned())
      let name_sb = StringBuilder()
      for ch in after_fn {
        if is_ident_char(ch) || ch == ':' {
          name_sb.write_char(ch)
        } else {
          break
        }
      }
      let raw_name = name_sb.to_string()
      if raw_name.length() > 0 {
        let kind = if raw_name.contains("::") { "method" } else { "fn" }
        decls.push({ name: raw_name, kind, visibility: "pub", signature: line })
      }
      i = i + 1
      continue
    }
    let kw_list = ["struct", "enum", "trait", "typealias", "type", "suberror"]
    let mut matched_kw : String? = None
    for kw in kw_list {
      if rest.has_prefix(kw + " ") || rest.has_prefix(kw + "\t") {
        matched_kw = Some(kw)
        break
      }
    }
    match matched_kw {
      Some(raw_kind) => {
        let after_kw = trim_ascii(rest[raw_kind.length():].to_owned())
        let name_sb = StringBuilder()
        for ch in after_kw {
          if is_ident_char(ch) {
            name_sb.write_char(ch)
          } else {
            break
          }
        }
        let name = name_sb.to_string()
        if name.length() > 0 {
          let vis = if vis_mod.length() > 0 { "pub_" + vis_mod } else { "pub" }
          let kind = if raw_kind == "suberror" { "error" } else { raw_kind }
          let block_sb = StringBuilder()
          block_sb.write_string(line)
          if line.contains("{") && !line.contains("}") {
            i = i + 1
            while i < lines.length() {
              let ln = trim_ascii(lines[i])
              block_sb.write_char(' ')
              block_sb.write_string(ln)
              if ln.has_prefix("}") {
                break
              }
              i = i + 1
            }
          }
          decls.push({
            name,
            kind,
            visibility: vis,
            signature: block_sb.to_string(),
          })
        }
        i = i + 1
      }
      None => i = i + 1
    }
  }
  decls
}

///|
fn line_contains_decl_for(line : String, short_name : String) -> Int? {
  let kws = ["fn", "struct", "enum", "trait", "type", "suberror", "typealias"]
  let chars = line.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    if is_ident_char(chars[i]) {
      let start = i
      while i < n && is_ident_char(chars[i]) {
        i = i + 1
      }
      let word_sb = StringBuilder()
      for k = start; k < i; k = k + 1 {
        word_sb.write_char(chars[k])
      }
      let word = word_sb.to_string()
      if str_in_array(word, kws) {
        let mut j = i
        while j < n && (chars[j] == ' ' || chars[j] == '\t') {
          j = j + 1
        }
        if j > i && j < n {
          let id_start = j
          while j < n && (is_ident_char(chars[j]) || chars[j] == ':') {
            j = j + 1
          }
          let tok_sb = StringBuilder()
          for k = id_start; k < j; k = k + 1 {
            tok_sb.write_char(chars[k])
          }
          let tok = tok_sb.to_string()
          let matched_short = if tok == short_name {
            Some(id_start)
          } else if tok.has_suffix("::" + short_name) {
            Some(j - short_name.length())
          } else {
            None
          }
          match matched_short {
            Some(col) => return Some(col)
            None => ()
          }
        }
      }
    } else {
      i = i + 1
    }
  }
  None
}

///|
/// Locate `(line_idx, start_col, end_col)` of a MoonBit declaration in source lines.
pub fn locate_symbol_in_source(source : String, name : String) -> (Int, Int, Int)? {
  let parts : Array[String] = []
  for seg in name.split("::") {
    parts.push(seg.to_owned())
  }
  let short_name = if parts.length() > 0 { parts[parts.length() - 1] } else { name }
  let lines = split_lines(source)
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    match line_contains_decl_for(lines[idx], short_name) {
      Some(col) => return Some((idx, col, col + short_name.length()))
      None => ()
    }
  }
  None
}

///|
/// Find all cross-package `@<leaf>.<fn>(` call expressions in MoonBit source text.
/// Ignores `//` line/doc comments, `#|` / `$|` multiline string lines, and string/char literals.
pub fn find_cross_pkg_calls_in_source(source : String) -> Array[CrossPkgCall] {
  let out : Array[CrossPkgCall] = []
  let lines = split_lines(source)
  for line_idx = 0; line_idx < lines.length(); line_idx = line_idx + 1 {
    let raw_line = lines[line_idx]
    let trimmed = raw_line.trim().to_owned()
    if trimmed.has_prefix("//") ||
      trimmed.has_prefix("#|") ||
      trimmed.has_prefix("$|") {
      continue
    }
    let chars = raw_line.to_array()
    let n = chars.length()
    let mut i = 0
    let mut in_str = false
    let mut in_char = false
    let mut esc = false
    while i < n {
      let ch = chars[i]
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
      if in_char {
        if esc {
          esc = false
        } else if ch == '\\' {
          esc = true
        } else if ch == '\'' {
          in_char = false
        }
        i = i + 1
        continue
      }
      if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
        break
      }
      if ch == '"' {
        in_str = true
        i = i + 1
        continue
      }
      if ch == '\'' {
        in_char = true
        i = i + 1
        continue
      }
      if ch == '@' {
        let at_pos = i
        i = i + 1
        let leaf_start = i
        while i < n && is_lower_ident_char(chars[i]) {
          i = i + 1
        }
        if i > leaf_start && i < n && chars[i] == '.' {
          let leaf_sb = StringBuilder()
          for k = leaf_start; k < i; k = k + 1 {
            leaf_sb.write_char(chars[k])
          }
          i = i + 1
          let fn_start = i
          while i < n && is_ident_char(chars[i]) {
            i = i + 1
          }
          if i > fn_start {
            let fn_sb = StringBuilder()
            for k = fn_start; k < i; k = k + 1 {
              fn_sb.write_char(chars[k])
            }
            let mut j = i
            while j < n && (chars[j] == ' ' || chars[j] == '\t') {
              j = j + 1
            }
            if j < n && chars[j] == '(' {
              out.push({
                callee_leaf: leaf_sb.to_string(),
                callee_fn: fn_sb.to_string(),
                line: line_idx,
                col: at_pos,
              })
            }
          }
        }
      } else {
        i = i + 1
      }
    }
  }
  out
}
