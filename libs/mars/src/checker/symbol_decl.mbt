///|
/// Declaration-aware symbol extractor and verifier for `code_pin` / `x-code-pin.symbol`
/// (`B5`) and Lean `witness` / `drop` resolution (`C7`).
/// Never matches text inside comments or string literals, and rejects ambiguous
/// bare method/function names when multiple declarations share the same bare name.

///|
fn sd_is_ident_start(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 36
}

///|
fn sd_is_ident_char(c : Int) -> Bool {
  sd_is_ident_start(c) || (c >= 48 && c <= 57)
}

///|
fn sd_is_ws(c : Int) -> Bool {
  c == 32 || c == 9 || c == 13 || c == 10
}

///|
fn sd_detect_lang(path : String) -> String {
  if path.has_suffix(".mbt") {
    "mbt"
  } else if path.has_suffix(".c") ||
    path.has_suffix(".h") ||
    path.has_suffix(".cc") ||
    path.has_suffix(".cpp") ||
    path.has_suffix(".hpp") {
    "c"
  } else if path.has_suffix(".lean") {
    "lean"
  } else if path.has_suffix(".rs") {
    "rs"
  } else if path.has_suffix(".js") ||
    path.has_suffix(".mjs") ||
    path.has_suffix(".cjs") ||
    path.has_suffix(".ts") ||
    path.has_suffix(".tsx") {
    "js"
  } else {
    "auto"
  }
}

///|
/// Strip comments and string/char literals while preserving newlines so line-oriented
/// declaration scanners never match text inside comments or prose strings.
fn sd_strip_comments_and_strings(content : String, lang : String) -> String {
  let n = content.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  let mut at_line_start = true
  let mut only_ws_on_line = true
  let is_mbt = lang == "mbt" || lang == "auto"
  let is_lean = lang == "lean" || lang == "auto"
  let is_rs = lang == "rs" || lang == "auto"
  let is_c_like = lang == "mbt" ||
    lang == "c" ||
    lang == "js" ||
    lang == "rs" ||
    lang == "auto"
  let is_js = lang == "js" || lang == "auto"
  while i < n {
    let c = content.code_unit_at(i).to_int()
    if c == 10 {
      sb.write_char('\n')
      i = i + 1
      at_line_start = true
      only_ws_on_line = true
      continue
    }
    if c == 32 || c == 9 || c == 13 {
      sb.write_char(c.unsafe_to_char())
      i = i + 1
      at_line_start = false
      continue
    }
    // MoonBit multiline string lines: `#|...` and `$|...`
    if is_mbt &&
      only_ws_on_line &&
      (c == 35 || c == 36) &&
      i + 1 < n &&
      content.code_unit_at(i + 1).to_int() == 124 {
      while i < n && content.code_unit_at(i).to_int() != 10 {
        sb.write_char(' ')
        i = i + 1
      }
      continue
    }
    // C/MoonBit/JS line comment: `//...`
    if is_c_like &&
      c == 47 &&
      i + 1 < n &&
      content.code_unit_at(i + 1).to_int() == 47 {
      while i < n && content.code_unit_at(i).to_int() != 10 {
        sb.write_char(' ')
        i = i + 1
      }
      continue
    }
    // C/MoonBit/JS/Rust block comment: `/* ... */` (nested strictly for `lang == "rs"`)
    if is_c_like &&
      c == 47 &&
      i + 1 < n &&
      content.code_unit_at(i + 1).to_int() == 42 {
      let mut depth = 1
      sb.write_char(' ')
      sb.write_char(' ')
      i = i + 2
      while i < n && depth > 0 {
        let cc = content.code_unit_at(i).to_int()
        if lang == "rs" &&
          cc == 47 &&
          i + 1 < n &&
          content.code_unit_at(i + 1).to_int() == 42 {
          depth = depth + 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else if cc == 42 &&
          i + 1 < n &&
          content.code_unit_at(i + 1).to_int() == 47 {
          depth = depth - 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      at_line_start = false
      only_ws_on_line = false
      continue
    }
    // Lean line comment: `-- ...` (only when at line start or preceded by whitespace in auto mode)
    if is_lean &&
      c == 45 &&
      i + 1 < n &&
      content.code_unit_at(i + 1).to_int() == 45 {
      let prev_ok = lang == "lean" ||
        at_line_start ||
        only_ws_on_line ||
        (i > 0 && sd_is_ws(content.code_unit_at(i - 1).to_int()))
      if prev_ok {
        while i < n && content.code_unit_at(i).to_int() != 10 {
          sb.write_char(' ')
          i = i + 1
        }
        continue
      }
    }
    // Lean nested block comment: `/- ... -/`
    if is_lean &&
      c == 47 &&
      i + 1 < n &&
      content.code_unit_at(i + 1).to_int() == 45 {
      let mut depth = 1
      sb.write_char(' ')
      sb.write_char(' ')
      i = i + 2
      while i < n && depth > 0 {
        let cc = content.code_unit_at(i).to_int()
        if cc == 47 &&
          i + 1 < n &&
          content.code_unit_at(i + 1).to_int() == 45 {
          depth = depth + 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else if cc == 45 &&
          i + 1 < n &&
          content.code_unit_at(i + 1).to_int() == 47 {
          depth = depth - 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      at_line_start = false
      only_ws_on_line = false
      continue
    }
    // Rust raw string literal: `r"..."`, `r#"..."#`, `br#"..."#`, `cr#"..."#`
    if is_rs && (c == 114 || c == 98 || c == 99) {
      let prev_ok = i == 0 ||
        !sd_is_ident_char(content.code_unit_at(i - 1).to_int())
      if prev_ok {
        let r_pos = if c == 114 {
          i
        } else if i + 1 < n && content.code_unit_at(i + 1).to_int() == 114 {
          i + 1
        } else {
          -1
        }
        if r_pos >= 0 {
          let mut k = r_pos + 1
          let mut hashes = 0
          while k < n && content.code_unit_at(k).to_int() == 35 {
            k = k + 1
            hashes = hashes + 1
          }
          if k < n && content.code_unit_at(k).to_int() == 34 {
            while i <= k {
              sb.write_char(' ')
              i = i + 1
            }
            while i < n {
              let cc = content.code_unit_at(i).to_int()
              if cc == 34 {
                let mut matched = i + hashes < n
                if matched {
                  for h = 1; h <= hashes; h = h + 1 {
                    if content.code_unit_at(i + h).to_int() != 35 {
                      matched = false
                      break
                    }
                  }
                }
                if matched {
                  for _h = 0; _h <= hashes; _h = _h + 1 {
                    sb.write_char(' ')
                  }
                  i = i + 1 + hashes
                  break
                } else {
                  sb.write_char(' ')
                  i = i + 1
                }
              } else {
                sb.write_char(if cc == 10 { '\n' } else { ' ' })
                i = i + 1
              }
            }
            at_line_start = false
            only_ws_on_line = false
            continue
          }
        }
      }
    }
    // Double-quoted string literal `"..."`
    if c == 34 {
      sb.write_char(' ')
      i = i + 1
      while i < n {
        let cc = content.code_unit_at(i).to_int()
        if cc == 92 && i + 1 < n {
          sb.write_char(' ')
          let nxt = content.code_unit_at(i + 1).to_int()
          sb.write_char(if nxt == 10 { '\n' } else { ' ' })
          i = i + 2
        } else if cc == 34 {
          sb.write_char(' ')
          i = i + 1
          break
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      at_line_start = false
      only_ws_on_line = false
      continue
    }
    // Rust char literal `'x'`, `'\n'`, `'\u{...}'` while preserving lifetimes `'a`, `'static`
    if lang == "rs" && c == 39 {
      if i + 1 < n && content.code_unit_at(i + 1).to_int() == 92 {
        sb.write_char(' ')
        i = i + 1
        while i < n {
          let cc = content.code_unit_at(i).to_int()
          if cc == 92 && i + 1 < n {
            sb.write_char(' ')
            let nxt = content.code_unit_at(i + 1).to_int()
            sb.write_char(if nxt == 10 { '\n' } else { ' ' })
            i = i + 2
          } else if cc == 39 {
            sb.write_char(' ')
            i = i + 1
            break
          } else if cc == 10 {
            sb.write_char('\n')
            i = i + 1
            break
          } else {
            sb.write_char(' ')
            i = i + 1
          }
        }
        at_line_start = false
        only_ws_on_line = false
        continue
      } else if i + 2 < n &&
        content.code_unit_at(i + 1).to_int() != 10 &&
        content.code_unit_at(i + 1).to_int() != 39 &&
        content.code_unit_at(i + 2).to_int() == 39 {
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        i = i + 3
        at_line_start = false
        only_ws_on_line = false
        continue
      } else if i + 3 < n &&
        content.code_unit_at(i + 1).to_int() >= 0xD800 &&
        content.code_unit_at(i + 1).to_int() <= 0xDBFF &&
        content.code_unit_at(i + 3).to_int() == 39 {
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        i = i + 4
        at_line_start = false
        only_ws_on_line = false
        continue
      }
    } else if !is_lean && c == 39 {
      sb.write_char(' ')
      i = i + 1
      while i < n {
        let cc = content.code_unit_at(i).to_int()
        if cc == 92 && i + 1 < n {
          sb.write_char(' ')
          let nxt = content.code_unit_at(i + 1).to_int()
          sb.write_char(if nxt == 10 { '\n' } else { ' ' })
          i = i + 2
        } else if cc == 39 {
          sb.write_char(' ')
          i = i + 1
          break
        } else if cc == 10 {
          sb.write_char('\n')
          i = i + 1
          break
        } else {
          sb.write_char(' ')
          i = i + 1
        }
      }
      at_line_start = false
      only_ws_on_line = false
      continue
    }
    // JS template literal `` `...` ``
    if is_js && c == 96 {
      sb.write_char(' ')
      i = i + 1
      while i < n {
        let cc = content.code_unit_at(i).to_int()
        if cc == 92 && i + 1 < n {
          sb.write_char(' ')
          let nxt = content.code_unit_at(i + 1).to_int()
          sb.write_char(if nxt == 10 { '\n' } else { ' ' })
          i = i + 2
        } else if cc == 96 {
          sb.write_char(' ')
          i = i + 1
          break
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      at_line_start = false
      only_ws_on_line = false
      continue
    }
    sb.write_char(c.unsafe_to_char())
    i = i + 1
    at_line_start = false
    only_ws_on_line = false
  }
  sb.to_string()
}

///|
fn sd_skip_spaces(s : String, start : Int) -> Int {
  let mut i = start
  while i < s.length() {
    let c = s.code_unit_at(i).to_int()
    if c == 32 || c == 9 || c == 13 {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
fn sd_read_ident(s : String, start : Int) -> (String, Int) {
  let n = s.length()
  if start >= n || !sd_is_ident_start(s.code_unit_at(start).to_int()) {
    return ("", start)
  }
  let mut i = start + 1
  while i < n && sd_is_ident_char(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  (s[start:i].to_owned(), i)
}

///|
fn sd_read_lean_ident(s : String, start : Int) -> (String, Int) {
  let n = s.length()
  if start >= n || !sd_is_ident_start(s.code_unit_at(start).to_int()) {
    return ("", start)
  }
  let mut i = start + 1
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if sd_is_ident_char(c) || c == 46 || c == 39 {
      i = i + 1
    } else {
      break
    }
  }
  let raw = s[start:i].to_owned()
  if raw.has_suffix(".") {
    (raw[0:raw.length() - 1].to_owned(), i - 1)
  } else {
    (raw, i)
  }
}

///|
fn sd_skip_balanced(s : String, start : Int, open_c : Int, close_c : Int) -> Int {
  if start >= s.length() || s.code_unit_at(start).to_int() != open_c {
    return start
  }
  let mut depth = 0
  let mut i = start
  while i < s.length() {
    let c = s.code_unit_at(i).to_int()
    if c == open_c {
      depth = depth + 1
    } else if c == close_c {
      depth = depth - 1
      if depth == 0 {
        return i + 1
      }
    }
    i = i + 1
  }
  i
}

///|
fn sd_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  for i = 0; i < s.length(); i = i + 1 {
    if s.code_unit_at(i).to_int() == 10 {
      out.push(s[start:i].to_owned())
      start = i + 1
    }
  }
  if start <= s.length() {
    out.push(s[start:].to_owned())
  }
  out
}

///|
fn sd_push_decl(
  out : Array[(String, String)],
  seen : Map[String, Bool],
  canonical : String,
  bare : String,
  keep_duplicates? : Bool = false,
) -> Unit {
  if canonical == "" || bare == "" {
    return
  }
  if keep_duplicates || !seen.contains(canonical) {
    seen[canonical] = true
    out.push((canonical, bare))
  }
}

///|
fn sd_last_after(s : String, sep : String) -> String {
  let slen = s.length()
  let sep_len = sep.length()
  if sep_len == 0 || slen < sep_len {
    return s
  }
  let mut last = -1
  for i = 0; i <= slen - sep_len; i = i + 1 {
    if s[i:i + sep_len].to_owned() == sep {
      last = i
    }
  }
  if last >= 0 {
    s[last + sep_len:].to_owned()
  } else {
    s
  }
}

///|
/// Extract MoonBit declarations: `fn`, `pub fn`, `Type::method`, `impl ... with method`,
/// `struct`, `enum`, `type`, `suberror`, `trait`, `typealias`, and top-level `let`/`const`.
fn sd_extract_mbt_decls(
  stripped : String,
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  for raw_line in sd_split_lines(stripped) {
    let mut i = sd_skip_spaces(raw_line, 0)
    let indent = i
    if i >= raw_line.length() {
      continue
    }
    // Skip attributes like `#derive(...)`
    if raw_line.code_unit_at(i).to_int() == 35 {
      continue
    }
    let mut saw_vis_mod = false
    // Strip leading visibility / linkage modifiers
    let mut keep_stripping = true
    while keep_stripping && i < raw_line.length() {
      let (w, next_i) = sd_read_ident(raw_line, i)
      match w {
        "pub" => {
          saw_vis_mod = true
          i = sd_skip_spaces(raw_line, next_i)
          if i < raw_line.length() && raw_line.code_unit_at(i).to_int() == 40 {
            i = sd_skip_spaces(raw_line, sd_skip_balanced(raw_line, i, 40, 41))
          }
        }
        "priv" | "readonly" | "async" | "extern" | "declare" => {
          if w == "priv" || w == "extern" {
            saw_vis_mod = true
          }
          i = sd_skip_spaces(raw_line, next_i)
        }
        _ => keep_stripping = false
      }
    }
    let (kw, after_kw) = sd_read_ident(raw_line, i)
    if kw == "fn" {
      let mut j = sd_skip_spaces(raw_line, after_kw)
      // Optional generic type parameters: `fn[T : Eq] ...`
      if j < raw_line.length() && raw_line.code_unit_at(j).to_int() == 91 {
        j = sd_skip_spaces(raw_line, sd_skip_balanced(raw_line, j, 91, 93))
      }
      // Optional `@pkg.` qualifier before receiver type
      if j < raw_line.length() && raw_line.code_unit_at(j).to_int() == 64 {
        j = j + 1
        while j < raw_line.length() {
          let cc = raw_line.code_unit_at(j).to_int()
          if sd_is_ident_char(cc) || cc == 47 {
            j = j + 1
          } else {
            break
          }
        }
        if j < raw_line.length() && raw_line.code_unit_at(j).to_int() == 46 {
          j = j + 1
        }
      }
      let (first_id, after_first) = sd_read_ident(raw_line, j)
      if first_id != "" {
        let mut k = after_first
        // Optional generic args on receiver type: `Type[T]::method`
        if k < raw_line.length() && raw_line.code_unit_at(k).to_int() == 91 {
          let after_br = sd_skip_balanced(raw_line, k, 91, 93)
          if after_br + 1 < raw_line.length() &&
            raw_line.code_unit_at(after_br).to_int() == 58 &&
            raw_line.code_unit_at(after_br + 1).to_int() == 58 {
            k = after_br
          }
        }
        if k + 1 < raw_line.length() &&
          raw_line.code_unit_at(k).to_int() == 58 &&
          raw_line.code_unit_at(k + 1).to_int() == 58 {
          let (meth_id, _) = sd_read_ident(raw_line, k + 2)
          if meth_id != "" {
            let canon = first_id + "::" + meth_id
            sd_push_decl(out, seen, canon, meth_id)
          }
        } else {
          // Verify next non-space token starts fn signature (`(` or `[` or `{` or `->` or `!`)
          let nxt = sd_skip_spaces(raw_line, after_first)
          if nxt < raw_line.length() {
            let nc = raw_line.code_unit_at(nxt).to_int()
            if nc == 40 || nc == 91 || nc == 123 || nc == 45 || nc == 33 {
              sd_push_decl(out, seen, first_id, first_id)
            }
          }
        }
      }
    } else if kw == "impl" {
      // `impl [T] Trait for Type with method(...)` or `impl Type with method(...)`
      let rest = raw_line[after_kw:].to_owned()
      match rest.split_once(" with ") {
        Some((lhs_v, rhs_v)) => {
          let lhs = lhs_v.to_owned()
          let rhs = rhs_v.to_owned()
          let (meth_id, _) = sd_read_ident(rhs, sd_skip_spaces(rhs, 0))
          if meth_id != "" {
            let type_part = match lhs.split_once(" for ") {
              Some((_, t_v)) => t_v.to_owned()
              None => lhs
            }
            let mut tj = sd_skip_spaces(type_part, 0)
            if tj < type_part.length() &&
              type_part.code_unit_at(tj).to_int() == 91 {
              tj = sd_skip_spaces(
                type_part,
                sd_skip_balanced(type_part, tj, 91, 93),
              )
            }
            if tj < type_part.length() &&
              type_part.code_unit_at(tj).to_int() == 64 {
              tj = tj + 1
              while tj < type_part.length() &&
                type_part.code_unit_at(tj).to_int() != 46 {
                tj = tj + 1
              }
              if tj < type_part.length() {
                tj = tj + 1
              }
            }
            let (ty_id, _) = sd_read_ident(type_part, tj)
            if ty_id != "" {
              sd_push_decl(out, seen, ty_id + "::" + meth_id, meth_id)
            } else {
              sd_push_decl(out, seen, meth_id, meth_id)
            }
          }
        }
        None => ()
      }
    } else if kw == "struct" ||
      kw == "enum" ||
      kw == "type" ||
      kw == "suberror" ||
      kw == "trait" {
      let (tname, _) = sd_read_ident(raw_line, sd_skip_spaces(raw_line, after_kw))
      if tname != "" {
        sd_push_decl(out, seen, tname, tname)
      }
    } else if kw == "typealias" {
      let rest = raw_line[after_kw:].to_owned()
      match rest.split_once(" as ") {
        Some((_, rhs_v)) => {
          let rhs = rhs_v.to_owned()
          let (aname, _) = sd_read_ident(rhs, sd_skip_spaces(rhs, 0))
          if aname != "" {
            sd_push_decl(out, seen, aname, aname)
          }
        }
        None => {
          let (aname, _) = sd_read_ident(rest, sd_skip_spaces(rest, 0))
          if aname != "" {
            sd_push_decl(out, seen, aname, aname)
          }
        }
      }
    } else if (kw == "let" || kw == "const") && (indent == 0 || saw_vis_mod) {
      let mut j = sd_skip_spaces(raw_line, after_kw)
      let (w2, after_w2) = sd_read_ident(raw_line, j)
      if w2 == "mut" {
        j = sd_skip_spaces(raw_line, after_w2)
        let (vname, _) = sd_read_ident(raw_line, j)
        if vname != "" {
          sd_push_decl(out, seen, vname, vname)
        }
      } else if w2 != "" {
        sd_push_decl(out, seen, w2, w2)
      }
    }
  }
}

///|
fn sd_is_c_keyword(w : String) -> Bool {
  match w {
    "if"
    | "else"
    | "for"
    | "while"
    | "do"
    | "switch"
    | "case"
    | "return"
    | "sizeof"
    | "typeof"
    | "typedef"
    | "defined"
    | "_Static_assert"
    | "static_assert"
    | "__attribute__"
    | "_Alignof"
    | "alignof"
    | "struct"
    | "enum"
    | "union"
    | "void"
    | "int"
    | "char"
    | "short"
    | "long"
    | "float"
    | "double"
    | "signed"
    | "unsigned"
    | "static"
    | "inline"
    | "extern"
    | "const"
    | "volatile"
    | "restrict" => true
    _ => false
  }
}

///|
/// Extract C declarations: function definitions/prototypes at top-level brace depth 0,
/// `#define` macros, and top-level `struct`/`enum`/`union`/`typedef` names.
fn sd_extract_c_decls(
  stripped : String,
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  // Pass 1: `#define NAME` lines and top-level struct/enum/union/typedef
  for raw_line in sd_split_lines(stripped) {
    let i = sd_skip_spaces(raw_line, 0)
    if i < raw_line.length() && raw_line.code_unit_at(i).to_int() == 35 {
      let j = sd_skip_spaces(raw_line, i + 1)
      let (dir, after_dir) = sd_read_ident(raw_line, j)
      if dir == "define" {
        let (mname, _) = sd_read_ident(
          raw_line,
          sd_skip_spaces(raw_line, after_dir),
        )
        if mname != "" {
          sd_push_decl(out, seen, mname, mname)
        }
      }
    }
  }
  // Pass 2: Brace-depth 0 scan for C functions & tagged types/typedefs
  let n = stripped.length()
  let mut i = 0
  let mut brace_depth = 0
  let mut last_ident = ""
  let mut prev_nonws = 0
  let mut in_preproc = false
  let mut stmt_has_typedef = false
  let mut at_line_start = true
  while i < n {
    let c = stripped.code_unit_at(i).to_int()
    if c == 10 {
      in_preproc = false
      at_line_start = true
      i = i + 1
      continue
    }
    if in_preproc {
      i = i + 1
      continue
    }
    if c == 32 || c == 9 || c == 13 {
      i = i + 1
      continue
    }
    if at_line_start && c == 35 {
      in_preproc = true
      at_line_start = false
      i = i + 1
      continue
    }
    at_line_start = false
    if c == 123 {
      // `{`
      brace_depth = brace_depth + 1
      last_ident = ""
      prev_nonws = c
      i = i + 1
      continue
    }
    if c == 125 {
      // `}`
      if brace_depth > 0 {
        brace_depth = brace_depth - 1
      }
      last_ident = ""
      prev_nonws = c
      i = i + 1
      continue
    }
    if brace_depth > 0 {
      i = i + 1
      continue
    }
    if c == 59 {
      // `;` at depth 0
      if stmt_has_typedef && last_ident != "" && !sd_is_c_keyword(last_ident) {
        sd_push_decl(out, seen, last_ident, last_ident)
      }
      stmt_has_typedef = false
      last_ident = ""
      prev_nonws = c
      i = i + 1
      continue
    }
    if sd_is_ident_start(c) {
      let (w, next_i) = sd_read_ident(stripped, i)
      if w == "typedef" {
        stmt_has_typedef = true
      } else if w == "struct" || w == "enum" || w == "union" {
        let mut tj = next_i
        while tj < n && sd_is_ws(stripped.code_unit_at(tj).to_int()) {
          tj = tj + 1
        }
        let (tname, after_tname) = sd_read_ident(stripped, tj)
        if tname != "" {
          let mut tk = after_tname
          while tk < n && sd_is_ws(stripped.code_unit_at(tk).to_int()) {
            tk = tk + 1
          }
          if tk < n && stripped.code_unit_at(tk).to_int() == 123 {
            sd_push_decl(out, seen, tname, tname)
          }
        }
      }
      last_ident = w
      prev_nonws = 65
      i = next_i
      continue
    }
    if c == 40 {
      // `(` at brace depth 0: check if `last_ident` is a C function name!
      let cand = last_ident
      let after_paren = sd_skip_balanced(stripped, i, 40, 41)
      if cand != "" && !sd_is_c_keyword(cand) && prev_nonws != 61 {
        // Look ahead past optional qualifiers/attributes for `{` or `;`
        let mut k = after_paren
        while k < n {
          while k < n && sd_is_ws(stripped.code_unit_at(k).to_int()) {
            k = k + 1
          }
          if k >= n {
            break
          }
          let kc = stripped.code_unit_at(k).to_int()
          if kc == 123 || kc == 59 {
            sd_push_decl(out, seen, cand, cand)
            break
          } else if sd_is_ident_start(kc) {
            let (attr_w, after_aw) = sd_read_ident(stripped, k)
            if attr_w == "__attribute__" ||
              attr_w == "const" ||
              attr_w == "noexcept" ||
              attr_w == "override" ||
              attr_w == "final" {
              k = after_aw
              while k < n && sd_is_ws(stripped.code_unit_at(k).to_int()) {
                k = k + 1
              }
              if k < n && stripped.code_unit_at(k).to_int() == 40 {
                k = sd_skip_balanced(stripped, k, 40, 41)
              }
              continue
            }
            break
          } else {
            break
          }
        }
      }
      last_ident = ""
      prev_nonws = 41
      i = after_paren
      continue
    }
    prev_nonws = c
    if c != 42 {
      // keep last_ident across pointer `*`? No, `*` separates return type from name; clear on punctuation
      last_ident = ""
    }
    i = i + 1
  }
}

///|
/// Extract Lean 4 declarations (`theorem`, `lemma`, `def`, `abbrev`, `structure`,
/// `inductive`, `class`, `instance`, `opaque`, `axiom`, `constant`) with namespace tracking.
fn sd_extract_lean_decls(
  stripped : String,
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  let ns_stack : Array[String] = []
  for raw_line in sd_split_lines(stripped) {
    let mut i = sd_skip_spaces(raw_line, 0)
    if i >= raw_line.length() {
      continue
    }
    // Skip `@[...]` attribute prefix if on same line
    while i + 1 < raw_line.length() &&
      raw_line.code_unit_at(i).to_int() == 64 &&
      raw_line.code_unit_at(i + 1).to_int() == 91 {
      i = sd_skip_spaces(raw_line, sd_skip_balanced(raw_line, i + 1, 91, 93))
    }
    let mut keep_stripping = true
    while keep_stripping && i < raw_line.length() {
      let (w, next_i) = sd_read_ident(raw_line, i)
      match w {
        "private"
        | "protected"
        | "noncomputable"
        | "partial"
        | "unsafe"
        | "local"
        | "scoped" => i = sd_skip_spaces(raw_line, next_i)
        _ => keep_stripping = false
      }
    }
    let (kw, after_kw) = sd_read_ident(raw_line, i)
    if kw == "namespace" {
      let (ns, _) = sd_read_lean_ident(raw_line, sd_skip_spaces(raw_line, after_kw))
      if ns != "" {
        ns_stack.push(ns)
      }
    } else if kw == "end" {
      let (end_ns, _) = sd_read_lean_ident(
        raw_line,
        sd_skip_spaces(raw_line, after_kw),
      )
      if end_ns != "" && !ns_stack.is_empty() {
        if ns_stack[ns_stack.length() - 1] == end_ns {
          ignore(ns_stack.pop())
        }
      }
    } else if kw == "theorem" ||
      kw == "lemma" ||
      kw == "def" ||
      kw == "abbrev" ||
      kw == "structure" ||
      kw == "inductive" ||
      kw == "class" ||
      kw == "instance" ||
      kw == "opaque" ||
      kw == "axiom" ||
      kw == "constant" {
      let (dname, _) = sd_read_lean_ident(
        raw_line,
        sd_skip_spaces(raw_line, after_kw),
      )
      if dname != "" {
        let canonical = if ns_stack.is_empty() {
          dname
        } else {
          let sb = StringBuilder()
          for ni = 0; ni < ns_stack.length(); ni = ni + 1 {
            if ni > 0 {
              sb.write_char('.')
            }
            sb.write_string(ns_stack[ni])
          }
          let prefix = sb.to_string()
          if dname.has_prefix(prefix + ".") {
            dname
          } else {
            prefix + "." + dname
          }
        }
        let bare = sd_last_after(canonical, ".")
        sd_push_decl(out, seen, canonical, bare)
      }
    }
  }
}

///|
fn sd_is_js_keyword(w : String) -> Bool {
  match w {
    "if"
    | "else"
    | "for"
    | "while"
    | "do"
    | "switch"
    | "case"
    | "catch"
    | "finally"
    | "try"
    | "with"
    | "return"
    | "throw"
    | "typeof"
    | "delete"
    | "void"
    | "new"
    | "await"
    | "yield"
    | "function"
    | "class"
    | "super"
    | "constructor"
    | "import"
    | "export" => true
    _ => false
  }
}

///|
/// Extract JS/TS declarations: `function`, `class`, arrow/function `const`/`let`/`var`
/// bindings (plus top-level `const`/`let`/`var`), and class/object methods `name(...) {`.
fn sd_extract_js_decls(
  stripped : String,
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  let mut brace_depth = 0
  for raw_line in sd_split_lines(stripped) {
    let line_depth = brace_depth
    let mut i = sd_skip_spaces(raw_line, 0)
    if i < raw_line.length() {
      let mut saw_export = false
      let mut keep = true
      while keep && i < raw_line.length() {
        let (w, next_i) = sd_read_ident(raw_line, i)
        match w {
          "export" => {
            saw_export = true
            i = sd_skip_spaces(raw_line, next_i)
          }
          "default" | "async" | "declare" | "static" | "get" | "set" =>
            i = sd_skip_spaces(raw_line, next_i)
          _ => keep = false
        }
      }
      let (kw, after_kw) = sd_read_ident(raw_line, i)
      if kw == "function" {
        let mut j = sd_skip_spaces(raw_line, after_kw)
        if j < raw_line.length() && raw_line.code_unit_at(j).to_int() == 42 {
          j = sd_skip_spaces(raw_line, j + 1)
        }
        let (fname, _) = sd_read_ident(raw_line, j)
        if fname != "" {
          sd_push_decl(out, seen, fname, fname)
        }
      } else if kw == "class" {
        let (cname, _) = sd_read_ident(
          raw_line,
          sd_skip_spaces(raw_line, after_kw),
        )
        if cname != "" {
          sd_push_decl(out, seen, cname, cname)
        }
      } else if kw == "const" || kw == "let" || kw == "var" {
        let (vname, after_v) = sd_read_ident(
          raw_line,
          sd_skip_spaces(raw_line, after_kw),
        )
        if vname != "" {
          let rest = raw_line[after_v:].to_owned()
          let is_fn_rhs = rest.contains("=>") || rest.contains("function")
          if line_depth == 0 || saw_export || is_fn_rhs {
            sd_push_decl(out, seen, vname, vname)
          }
        }
      } else if kw != "" && !sd_is_js_keyword(kw) {
        // Class / object method: `methodName(args...) {`
        let j = sd_skip_spaces(raw_line, after_kw)
        if j < raw_line.length() && raw_line.code_unit_at(j).to_int() == 40 {
          let after_p = sd_skip_spaces(
            raw_line,
            sd_skip_balanced(raw_line, j, 40, 41),
          )
          if after_p < raw_line.length() &&
            raw_line.code_unit_at(after_p).to_int() == 123 {
            sd_push_decl(out, seen, kw, kw)
          }
        }
      }
    }
    // Update brace depth across line
    for k = 0; k < raw_line.length(); k = k + 1 {
      let cc = raw_line.code_unit_at(k).to_int()
      if cc == 123 {
        brace_depth = brace_depth + 1
      } else if cc == 125 && brace_depth > 0 {
        brace_depth = brace_depth - 1
      }
    }
  }
}

///|
fn sd_rust_skip_ws(s : String, start : Int, end : Int) -> Int {
  let mut i = start
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if sd_is_ws(c) {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
fn sd_rust_skip_balanced(
  s : String,
  start : Int,
  end : Int,
  open_c : Int,
  close_c : Int,
) -> Int {
  if start >= end || s.code_unit_at(start).to_int() != open_c {
    return start
  }
  let mut depth = 0
  let mut i = start
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if c == open_c {
      depth = depth + 1
    } else if c == close_c {
      depth = depth - 1
      if depth == 0 {
        return i + 1
      }
    }
    i = i + 1
  }
  end
}

///|
fn sd_rust_skip_angle(s : String, start : Int, end : Int) -> Int {
  if start >= end || s.code_unit_at(start).to_int() != 60 {
    return start
  }
  let mut depth = 0
  let mut i = start
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if c == 40 {
      i = sd_rust_skip_balanced(s, i, end, 40, 41)
    } else if c == 91 {
      i = sd_rust_skip_balanced(s, i, end, 91, 93)
    } else if c == 123 {
      i = sd_rust_skip_balanced(s, i, end, 123, 125)
    } else if (c == 45 || c == 61) &&
      i + 1 < end &&
      s.code_unit_at(i + 1).to_int() == 62 {
      // Skip `->` and `=>` inside generic bounds such as `Fn(u64) -> u64`
      i = i + 2
    } else if c == 60 {
      depth = depth + 1
      i = i + 1
    } else if c == 62 {
      depth = depth - 1
      i = i + 1
      if depth == 0 {
        return i
      }
    } else {
      i = i + 1
    }
  }
  end
}

///|
fn sd_rust_skip_to_semi(s : String, start : Int, end : Int) -> Int {
  let mut i = start
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if c == 59 {
      return i + 1
    } else if c == 40 {
      i = sd_rust_skip_balanced(s, i, end, 40, 41)
    } else if c == 91 {
      i = sd_rust_skip_balanced(s, i, end, 91, 93)
    } else if c == 123 {
      i = sd_rust_skip_balanced(s, i, end, 123, 125)
    } else {
      i = i + 1
    }
  }
  end
}

///|
fn sd_rust_skip_item_tail(s : String, start : Int, end : Int) -> Int {
  let mut i = start
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if c == 59 {
      return i + 1
    } else if c == 123 {
      return sd_rust_skip_balanced(s, i, end, 123, 125)
    } else if c == 40 {
      i = sd_rust_skip_balanced(s, i, end, 40, 41)
    } else if c == 91 {
      i = sd_rust_skip_balanced(s, i, end, 91, 93)
    } else {
      i = i + 1
    }
  }
  end
}

///|
fn sd_rust_valid_name(name : String) -> Bool {
  name != "" && name != "_" && !name.contains("$")
}

///|
fn sd_rust_qualify(prefix : String, name : String) -> String {
  if prefix == "" {
    name
  } else {
    prefix + "::" + name
  }
}

///|
/// Parse a Rust `impl` header starting immediately after the `impl` keyword up to its
/// opening `{` (or `;`). Returns `(target_type_name, brace_pos)`.
/// Handles `impl Type`, `impl<T> Type<T>`, `impl Trait for Type`, `impl<F> Trait<F> for Bar<F>`,
/// multi-line headers, `where` clauses, reference/pointer receivers, and path-qualified types.
fn sd_rust_parse_impl_header(
  s : String,
  start : Int,
  end : Int,
) -> (String, Int) {
  let mut i = sd_rust_skip_ws(s, start, end)
  // Optional `const` trait impl qualifier
  let (w0, after_w0) = sd_read_ident(s, i)
  if w0 == "const" {
    i = sd_rust_skip_ws(s, after_w0, end)
  }
  // Optional generic parameter list on `impl<...>`
  if i < end && s.code_unit_at(i).to_int() == 60 {
    i = sd_rust_skip_ws(s, sd_rust_skip_angle(s, i, end), end)
  }
  let header_start = i
  let mut for_pos = -1
  let mut where_pos = -1
  let mut brace_pos = end
  while i < end {
    let c = s.code_unit_at(i).to_int()
    if c == 123 || c == 59 {
      brace_pos = i
      break
    } else if c == 60 {
      i = sd_rust_skip_angle(s, i, end)
    } else if c == 40 {
      i = sd_rust_skip_balanced(s, i, end, 40, 41)
    } else if c == 91 {
      i = sd_rust_skip_balanced(s, i, end, 91, 93)
    } else if sd_is_ident_start(c) {
      let (w, next_i) = sd_read_ident(s, i)
      if where_pos < 0 && w == "where" {
        where_pos = i
      } else if where_pos < 0 && w == "for" {
        let peek = sd_rust_skip_ws(s, next_i, end)
        // Skip higher-ranked trait bound `for<'a>`
        let is_hrtb = peek < end &&
          s.code_unit_at(peek).to_int() == 60 &&
          peek + 1 < end &&
          s.code_unit_at(peek + 1).to_int() == 39
        if !is_hrtb {
          for_pos = next_i
        }
      }
      i = next_i
    } else {
      i = i + 1
    }
  }
  let ty_start = if for_pos >= 0 { for_pos } else { header_start }
  let ty_end = if where_pos >= 0 && where_pos < brace_pos {
    where_pos
  } else {
    brace_pos
  }
  // Extract the last path identifier of the target type, skipping leading `&`, `*`, `'a`, `mut`, `const`, `dyn`
  let mut j = sd_rust_skip_ws(s, ty_start, ty_end)
  let mut skip_prefix = true
  while skip_prefix && j < ty_end {
    let c = s.code_unit_at(j).to_int()
    if c == 38 || c == 42 {
      j = sd_rust_skip_ws(s, j + 1, ty_end)
    } else if c == 39 {
      let (_, after_lt) = sd_read_ident(s, j + 1)
      j = sd_rust_skip_ws(s, after_lt, ty_end)
    } else if sd_is_ident_start(c) {
      let (w, next_j) = sd_read_ident(s, j)
      if w == "mut" || w == "const" || w == "dyn" {
        j = sd_rust_skip_ws(s, next_j, ty_end)
      } else {
        skip_prefix = false
      }
    } else {
      skip_prefix = false
    }
  }
  let mut ty_name = ""
  if j < ty_end && sd_is_ident_start(s.code_unit_at(j).to_int()) {
    let (seg, after_seg) = sd_read_ident(s, j)
    ty_name = seg
    j = sd_rust_skip_ws(s, after_seg, ty_end)
    while j + 1 < ty_end &&
      s.code_unit_at(j).to_int() == 58 &&
      s.code_unit_at(j + 1).to_int() == 58 {
      j = sd_rust_skip_ws(s, j + 2, ty_end)
      if j < ty_end && sd_is_ident_start(s.code_unit_at(j).to_int()) {
        let (seg2, after_seg2) = sd_read_ident(s, j)
        ty_name = seg2
        j = sd_rust_skip_ws(s, after_seg2, ty_end)
      } else {
        break
      }
    }
  }
  (ty_name, brace_pos)
}

///|
fn sd_rust_read_ident(s : String, start : Int, end : Int) -> (String, Int) {
  let (w, next_i) = sd_read_ident(s, start)
  if w == "r" &&
    next_i + 1 < end &&
    s.code_unit_at(next_i).to_int() == 35 &&
    sd_is_ident_start(s.code_unit_at(next_i + 1).to_int()) {
    let (raw_w, after_raw) = sd_read_ident(s, next_i + 1)
    if raw_w != "" {
      return ("r#" + raw_w, after_raw)
    }
  }
  (w, next_i)
}

///|
fn sd_extract_rust_scope(
  s : String,
  start : Int,
  end : Int,
  prefix : String,
  anon_impl_count : Ref[Int],
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  let mut i = start
  while i < end {
    i = sd_rust_skip_ws(s, i, end)
    if i >= end {
      break
    }
    let c = s.code_unit_at(i).to_int()
    if c == 59 {
      i = i + 1
      continue
    }
    // Skip outer/inner attributes `#[...]` / `#![...]`
    if c == 35 {
      i = i + 1
      if i < end && s.code_unit_at(i).to_int() == 33 {
        i = i + 1
      }
      i = sd_rust_skip_ws(s, i, end)
      if i < end && s.code_unit_at(i).to_int() == 91 {
        i = sd_rust_skip_balanced(s, i, end, 91, 93)
      }
      continue
    }
    if !sd_is_ident_start(c) {
      if c == 123 {
        i = sd_rust_skip_balanced(s, i, end, 123, 125)
      } else if c == 40 {
        i = sd_rust_skip_balanced(s, i, end, 40, 41)
      } else if c == 91 {
        i = sd_rust_skip_balanced(s, i, end, 91, 93)
      } else {
        i = i + 1
      }
      continue
    }
    let item_start = i
    let mut saw_extern = false
    let mut keep_stripping = true
    while keep_stripping && i < end {
      let (w, next_i) = sd_read_ident(s, i)
      match w {
        "pub" => {
          i = sd_rust_skip_ws(s, next_i, end)
          if i < end && s.code_unit_at(i).to_int() == 40 {
            i = sd_rust_skip_ws(
              s,
              sd_rust_skip_balanced(s, i, end, 40, 41),
              end,
            )
          }
        }
        "default" | "async" | "unsafe" | "auto" =>
          i = sd_rust_skip_ws(s, next_i, end)
        "extern" => {
          saw_extern = true
          i = sd_rust_skip_ws(s, next_i, end)
        }
        "const" => {
          let peek_i = sd_rust_skip_ws(s, next_i, end)
          let (peek_w, _) = sd_read_ident(s, peek_i)
          if peek_w == "fn" ||
            peek_w == "unsafe" ||
            peek_w == "extern" ||
            peek_w == "async" ||
            peek_w == "impl" ||
            peek_w == "trait" {
            i = peek_i
          } else {
            keep_stripping = false
          }
        }
        "safe" => {
          let peek_i = sd_rust_skip_ws(s, next_i, end)
          let (peek_w, _) = sd_read_ident(s, peek_i)
          if peek_w == "fn" || peek_w == "static" {
            i = peek_i
          } else {
            keep_stripping = false
          }
        }
        _ => keep_stripping = false
      }
    }
    // `extern "C" { ... }` foreign block
    if saw_extern && i < end && s.code_unit_at(i).to_int() == 123 {
      let close = sd_rust_skip_balanced(s, i, end, 123, 125)
      let body_end = if close > i + 1 && close <= end { close - 1 } else { end }
      sd_extract_rust_scope(s, i + 1, body_end, prefix, anon_impl_count, out, seen)
      i = close
      continue
    }
    let (kw, after_kw) = sd_read_ident(s, i)
    if kw == "macro_rules" {
      let bang = sd_rust_skip_ws(s, after_kw, end)
      if bang < end && s.code_unit_at(bang).to_int() == 33 {
        let j = sd_rust_skip_ws(s, bang + 1, end)
        let (name, after_name) = sd_rust_read_ident(s, j, end)
        let body = sd_rust_skip_ws(s, after_name, end)
        if sd_rust_valid_name(name) && body < end {
          let ch = s.code_unit_at(body).to_int()
          if ch == 123 || ch == 40 || ch == 91 {
            sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
          }
        }
        i = sd_rust_skip_item_tail(s, after_name, end)
      } else {
        i = after_kw
      }
    } else if kw == "fn" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) && nxt < end {
        let nc = s.code_unit_at(nxt).to_int()
        if nc == 40 || nc == 60 {
          sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
        }
      }
      i = sd_rust_skip_item_tail(s, after_name, end)
    } else if kw == "struct" || kw == "enum" || kw == "union" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) && nxt < end {
        let nc = s.code_unit_at(nxt).to_int()
        let (nw, _) = sd_read_ident(s, nxt)
        let ok = nc == 60 ||
          nc == 123 ||
          nw == "where" ||
          (kw == "struct" && (nc == 40 || nc == 59))
        if ok {
          sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
        }
      }
      i = sd_rust_skip_item_tail(s, after_name, end)
    } else if kw == "trait" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) && nxt < end {
        let nc = s.code_unit_at(nxt).to_int()
        let (nw, _) = sd_read_ident(s, nxt)
        if nc == 60 ||
          nc == 58 ||
          nc == 123 ||
          nc == 59 ||
          nc == 61 ||
          nw == "where" {
          sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
        }
      }
      i = sd_rust_skip_item_tail(s, after_name, end)
    } else if kw == "type" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) && nxt < end {
        let nc = s.code_unit_at(nxt).to_int()
        let (nw, _) = sd_read_ident(s, nxt)
        if nc == 60 || nc == 58 || nc == 61 || nc == 59 || nw == "where" {
          sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
        }
      }
      i = sd_rust_skip_to_semi(s, after_name, end)
    } else if kw == "const" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) &&
        nxt < end &&
        s.code_unit_at(nxt).to_int() == 58 {
        sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
      }
      i = sd_rust_skip_to_semi(s, after_name, end)
    } else if kw == "static" {
      let mut j = sd_rust_skip_ws(s, after_kw, end)
      let (w2, after_w2) = sd_rust_read_ident(s, j, end)
      let (name, after_name) = if w2 == "mut" {
        j = sd_rust_skip_ws(s, after_w2, end)
        sd_rust_read_ident(s, j, end)
      } else {
        (w2, after_w2)
      }
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) &&
        nxt < end &&
        s.code_unit_at(nxt).to_int() == 58 {
        sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
      }
      i = sd_rust_skip_to_semi(s, after_name, end)
    } else if kw == "mod" {
      let j = sd_rust_skip_ws(s, after_kw, end)
      let (name, after_name) = sd_rust_read_ident(s, j, end)
      let nxt = sd_rust_skip_ws(s, after_name, end)
      if sd_rust_valid_name(name) && nxt < end {
        let nc = s.code_unit_at(nxt).to_int()
        if nc == 123 || nc == 59 {
          sd_push_decl(out, seen, sd_rust_qualify(prefix, name), name, keep_duplicates=true)
        }
      }
      if nxt < end && s.code_unit_at(nxt).to_int() == 123 {
        let close = sd_rust_skip_balanced(s, nxt, end, 123, 125)
        let body_end = if close > nxt + 1 && close <= end {
          close - 1
        } else {
          end
        }
        let sub_prefix = if sd_rust_valid_name(name) {
          sd_rust_qualify(prefix, name)
        } else {
          prefix
        }
        sd_extract_rust_scope(
          s,
          nxt + 1,
          body_end,
          sub_prefix,
          anon_impl_count,
          out,
          seen,
        )
        i = close
      } else {
        i = sd_rust_skip_to_semi(s, after_name, end)
      }
    } else if kw == "impl" {
      let (ty_name, brace_pos) = sd_rust_parse_impl_header(s, after_kw, end)
      if brace_pos < end && s.code_unit_at(brace_pos).to_int() == 123 {
        let close = sd_rust_skip_balanced(s, brace_pos, end, 123, 125)
        let body_end = if close > brace_pos + 1 && close <= end {
          close - 1
        } else {
          end
        }
        let impl_prefix = if sd_rust_valid_name(ty_name) {
          sd_rust_qualify(prefix, ty_name)
        } else {
          let n = anon_impl_count.val + 1
          anon_impl_count.val = n
          let tag = if n == 1 { "<impl>" } else { "<impl#\{n}>" }
          sd_rust_qualify(prefix, tag)
        }
        sd_extract_rust_scope(
          s,
          brace_pos + 1,
          body_end,
          impl_prefix,
          anon_impl_count,
          out,
          seen,
        )
        i = close
      } else {
        i = sd_rust_skip_item_tail(s, after_kw, end)
      }
    } else if kw == "use" {
      i = sd_rust_skip_to_semi(s, after_kw, end)
    } else {
      i = sd_rust_skip_item_tail(s, after_kw, end)
    }
    if i <= item_start {
      i = item_start + 1
    }
  }
}

///|
/// Extract Rust declarations: top-level and `impl` / `mod` / `extern` items including
/// `pub(...)`, `default`/`const`/`async`/`unsafe`/`extern "C"` `fn`, `struct`, `enum`,
/// `union`, `trait`, `type`, `const`, `static`, `mod`, and qualified `Type::method` items.
fn sd_extract_rust_decls(
  stripped : String,
  out : Array[(String, String)],
  seen : Map[String, Bool],
) -> Unit {
  let anon_impl_count : Ref[Int] = { val: 0 }
  sd_extract_rust_scope(
    stripped,
    0,
    stripped.length(),
    "",
    anon_impl_count,
    out,
    seen,
  )
}

///|
/// Extract `(canonical_name, bare_name)` declarations from source text for `path`.
fn extract_source_declarations(
  path : String,
  content : String,
) -> Array[(String, String)] {
  let lang = sd_detect_lang(path)
  let stripped = sd_strip_comments_and_strings(content, lang)
  let out : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  match lang {
    "mbt" => sd_extract_mbt_decls(stripped, out, seen)
    "c" => sd_extract_c_decls(stripped, out, seen)
    "lean" => sd_extract_lean_decls(stripped, out, seen)
    "js" => sd_extract_js_decls(stripped, out, seen)
    "rs" => sd_extract_rust_decls(stripped, out, seen)
    _ => {
      sd_extract_mbt_decls(stripped, out, seen)
      sd_extract_c_decls(stripped, out, seen)
      sd_extract_lean_decls(stripped, out, seen)
      sd_extract_js_decls(stripped, out, seen)
      sd_extract_rust_decls(stripped, out, seen)
    }
  }
  out
}

///|
/// Verify a `code_pin` symbol against actual declarations in `content` for file `path`.
/// Never matches comments or string literals; returns `Ambiguous(candidates)` when a bare
/// symbol matches multiple distinct declarations (e.g., `TypeA::inv_ct` and `TypeB::inv_ct`).
pub fn verify_source_symbol_in_file(
  path : String,
  content : String,
  symbol : String,
) -> SymbolMatchResult {
  if symbol == "" || symbol.contains(" ") || symbol.contains("\n") {
    return NotFound
  }
  let decls = extract_source_declarations(path, content)
  let matches : Array[String] = []
  let matched_seen : Map[String, Bool] = Map([])
  // Separate Rust impls can declare the same canonical method name.
  let rust = sd_detect_lang(path) == "rs"
  let is_qualified = symbol.contains("::") || symbol.contains(".")
  for d in decls {
    let canon = d.0
    let bare = d.1
    let ok = if is_qualified {
      canon == symbol ||
      canon.has_suffix("." + symbol) ||
      canon.has_suffix("::" + symbol)
    } else {
      canon == symbol || bare == symbol
    }
    if ok && (rust || !matched_seen.contains(canon)) {
      matched_seen[canon] = true
      matches.push(canon)
    }
  }
  if matches.is_empty() {
    NotFound
  } else if matches.length() == 1 {
    Matched(matches[0])
  } else {
    Ambiguous(matches)
  }
}

///|
/// Language-agnostic declaration-aware symbol verification (used when file extension is unknown).
pub fn verify_source_symbol(
  content : String,
  symbol : String,
) -> SymbolMatchResult {
  verify_source_symbol_in_file("", content, symbol)
}

///|
/// Backward-compatible boolean declaration-aware symbol check for `code_pin` enforcement.
/// Returns `true` iff `symbol` unambiguously matches a real declaration (never comments/strings).
pub fn source_contains_symbol(content : String, symbol : String) -> Bool {
  match verify_source_symbol(content, symbol) {
    Matched(_) => true
    NotFound | Ambiguous(_) => false
  }
}

///|
/// Check whether a Lean source file declares `decl` (exact or namespace-qualified).
pub fn lean_file_declares_symbol(content : String, decl : String) -> Bool {
  if decl == "" {
    return false
  }
  let decls = extract_source_declarations("spec.lean", content)
  for d in decls {
    if d.0 == decl || d.1 == decl || d.0.has_suffix("." + decl) {
      return true
    }
  }
  false
}
