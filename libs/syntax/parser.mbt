///| Pure MoonBit structural syntax extractor for `.mbt`, `.mbti`, `moon.pkg`, and `.mbtp`.
/// Runs identically on wasm, js, and native targets with zero external dependencies,
/// producing the same `SyntaxExtract` schema as the pinned `mbt-ts-bridge` C adapter.

///|
priv struct PosTok {
  text : String
  start : Int
  end : Int
  start_row : Int
  start_col : Int
  end_row : Int
  end_col : Int
  is_string : Bool
}

///|
fn is_ws(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
fn is_alpha(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn is_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn is_ident(c : Int) -> Bool {
  is_alpha(c) || is_digit(c) || c == 95
}

///| Scan source into positioned tokens, skipping comments and whitespace.
fn scan_positioned_tokens(src : String) -> Array[PosTok] {
  let toks : Array[PosTok] = []
  let n = src.length()
  let mut i = 0
  let mut row = 0
  let mut col = 0
  while i < n {
    let c = src[i].to_int()
    if is_ws(c) {
      if c == 10 {
        row = row + 1
        col = 0
      } else {
        col = col + 1
      }
      i = i + 1
      continue
    }
    // Line comment
    if c == 47 && i + 1 < n && src[i + 1].to_int() == 47 {
      i = i + 2
      col = col + 2
      while i < n && src[i].to_int() != 10 {
        i = i + 1
        col = col + 1
      }
      continue
    }
    // Block comment
    if c == 47 && i + 1 < n && src[i + 1].to_int() == 42 {
      i = i + 2
      col = col + 2
      let mut depth = 1
      while i < n && depth > 0 {
        let ch = src[i].to_int()
        if ch == 47 && i + 1 < n && src[i + 1].to_int() == 42 {
          depth = depth + 1
          i = i + 2
          col = col + 2
        } else if ch == 42 && i + 1 < n && src[i + 1].to_int() == 47 {
          depth = depth - 1
          i = i + 2
          col = col + 2
        } else {
          if ch == 10 {
            row = row + 1
            col = 0
          } else {
            col = col + 1
          }
          i = i + 1
        }
      }
      continue
    }
    let s_idx = i
    let s_row = row
    let s_col = col
    // String literal
    if c == 34 {
      i = i + 1
      col = col + 1
      while i < n {
        let ch = src[i].to_int()
        if ch == 92 && i + 1 < n {
          i = i + 2
          col = col + 2
        } else if ch == 34 {
          i = i + 1
          col = col + 1
          break
        } else {
          if ch == 10 {
            row = row + 1
            col = 0
          } else {
            col = col + 1
          }
          i = i + 1
        }
      }
      toks.push({
        text: src[s_idx:i].to_owned(),
        start: s_idx,
        end: i,
        start_row: s_row,
        start_col: s_col,
        end_row: row,
        end_col: col,
        is_string: true,
      })
      continue
    }
    // Char literal
    if c == 39 {
      i = i + 1
      col = col + 1
      while i < n {
        let ch = src[i].to_int()
        if ch == 92 && i + 1 < n {
          i = i + 2
          col = col + 2
        } else if ch == 39 {
          i = i + 1
          col = col + 1
          break
        } else {
          i = i + 1
          col = col + 1
        }
      }
      toks.push({
        text: src[s_idx:i].to_owned(),
        start: s_idx,
        end: i,
        start_row: s_row,
        start_col: s_col,
        end_row: row,
        end_col: col,
        is_string: false,
      })
      continue
    }
    // Package alias @ident
    if c == 64 {
      i = i + 1
      col = col + 1
      while i < n {
        let ch = src[i].to_int()
        if is_ident(ch) || ch == 47 || ch == 45 {
          i = i + 1
          col = col + 1
        } else {
          break
        }
      }
      toks.push({
        text: src[s_idx:i].to_owned(),
        start: s_idx,
        end: i,
        start_row: s_row,
        start_col: s_col,
        end_row: row,
        end_col: col,
        is_string: false,
      })
      continue
    }
    // Identifier / keyword
    if is_alpha(c) || c == 95 {
      i = i + 1
      col = col + 1
      while i < n && is_ident(src[i].to_int()) {
        i = i + 1
        col = col + 1
      }
      toks.push({
        text: src[s_idx:i].to_owned(),
        start: s_idx,
        end: i,
        start_row: s_row,
        start_col: s_col,
        end_row: row,
        end_col: col,
        is_string: false,
      })
      continue
    }
    // Number
    if is_digit(c) {
      i = i + 1
      col = col + 1
      while i < n && is_ident(src[i].to_int()) {
        i = i + 1
        col = col + 1
      }
      toks.push({
        text: src[s_idx:i].to_owned(),
        start: s_idx,
        end: i,
        start_row: s_row,
        start_col: s_col,
        end_row: row,
        end_col: col,
        is_string: false,
      })
      continue
    }
    // Two-char operators
    if i + 1 < n {
      let s2 = src[i:i + 2].to_owned()
      if s2 == "::" || s2 == "->" || s2 == "=>" || s2 == "+=" {
        i = i + 2
        col = col + 2
        toks.push({
          text: s2,
          start: s_idx,
          end: i,
          start_row: s_row,
          start_col: s_col,
          end_row: row,
          end_col: col,
          is_string: false,
        })
        continue
      }
    }
    i = i + 1
    col = col + 1
    toks.push({
      text: src[s_idx:i].to_owned(),
      start: s_idx,
      end: i,
      start_row: s_row,
      start_col: s_col,
      end_row: row,
      end_col: col,
      is_string: false,
    })
  }
  toks
}

///|
fn span_of_range(toks : Array[PosTok], a : Int, b : Int) -> Span {
  let first = toks[a]
  let last = toks[b]
  {
    start_byte: first.start,
    end_byte: last.end,
    start_row: first.start_row,
    start_col: first.start_col,
    end_row: last.end_row,
    end_col: last.end_col,
  }
}

///|
fn anchor_of_span(sp : Span) -> EditAnchor {
  {
    start_byte: sp.start_byte,
    end_byte: sp.end_byte,
    start_line: sp.start_row + 1,
    end_line: sp.end_row + 1,
  }
}

///|
fn unquote(s : String) -> String {
  if s.length() >= 2 && s[0].to_int() == 34 && s[s.length() - 1].to_int() == 34 {
    s[1:s.length() - 1].to_owned()
  } else {
    s
  }
}

///|
fn find_close(
  toks : Array[PosTok],
  open_idx : Int,
  open_s : String,
  close_s : String,
) -> Int {
  let mut depth = 0
  for i = open_idx; i < toks.length(); i = i + 1 {
    if toks[i].text == open_s {
      depth = depth + 1
    } else if toks[i].text == close_s {
      depth = depth - 1
      if depth == 0 {
        return i
      }
    }
  }
  toks.length() - 1
}

///|
fn is_top_level_starter(t : String) -> Bool {
  match t {
    "package"
    | "import"
    | "pub"
    | "priv"
    | "fn"
    | "async"
    | "extern"
    | "struct"
    | "enum"
    | "extenum"
    | "type"
    | "suberror"
    | "typealias"
    | "trait"
    | "impl"
    | "extend"
    | "const"
    | "let"
    | "test"
    | "using"
    | "declare"
    | "predicate"
    | "lemma"
    | "#" => true
    _ => false
  }
}

///| Extract `#derive(...)` items from an attribute string.
fn parse_derive_attr(attr_text : String, out : Array[String]) -> Unit {
  if !attr_text.has_prefix("#derive(") || !attr_text.has_suffix(")") {
    return
  }
  let inner = attr_text[8:attr_text.length() - 1].to_owned()
  for part in inner.split(",") {
    let item = part.trim(chars=" \t\n\r").to_owned()
    if item.length() > 0 {
      out.push(item)
    }
  }
}

///| Extract pure MoonBit `SyntaxExtract` directly from source text (`.mbt`, `.mbti`, `moon.pkg`, `.mbtp`).
pub fn extract_source(
  src : String,
  path? : String = "<memory>.mbt",
  kind? : FileKind? = None,
) -> SyntaxExtract {
  let file_kind = match kind {
    Some(fk) => fk
    None => detect_file_kind(path)
  }
  let is_mbtp = file_kind == Mbtp
  let toks = scan_positioned_tokens(src)
  let n = toks.length()
  let mut pkg_name : String? = None
  let imports : Array[ImportEntry] = []
  let exports : Array[ForeignExport] = []
  let decls : Array[DeclInfo] = []
  let mut i = 0

  while i < n {
    let t = toks[i].text

    // `package "..."`
    if !is_mbtp && t == "package" && i + 1 < n && toks[i + 1].is_string {
      pkg_name = Some(unquote(toks[i + 1].text))
      i = i + 2
      continue
    }

    // `import { ... }` or `import "test" { ... }` or `import { ... } for "test"`
    if !is_mbtp && t == "import" {
      let mut j = i + 1
      let mut for_kind = "main"
      if j < n && toks[j].is_string {
        for_kind = unquote(toks[j].text)
        j = j + 1
      }
      if j < n && (toks[j].text == "{" || toks[j].text == "(") {
        let open_s = toks[j].text
        let close_s = if open_s == "{" { "}" } else { ")" }
        let close = find_close(toks, j, open_s, close_s)
        let mut after = close + 1
        if after + 1 < n && toks[after].text == "for" && toks[after + 1].is_string {
          for_kind = unquote(toks[after + 1].text)
          after = after + 2
        }
        let mut k = j + 1
        while k < close {
          if toks[k].is_string {
            let pkg_s = unquote(toks[k].text)
            let mut alias_s : String? = None
            let mut end_k = k
            if k + 1 < close && toks[k + 1].text == "as" && k + 2 < close {
              alias_s = Some(toks[k + 2].text)
              end_k = k + 2
            } else if k + 1 < close && toks[k + 1].text.has_prefix("@") {
              alias_s = Some(toks[k + 1].text)
              end_k = k + 1
            }
            imports.push({
              pkg: pkg_s,
              alias_: alias_s,
              for_kind,
              span: span_of_range(toks, k, end_k),
            })
            k = end_k + 1
          } else {
            k = k + 1
          }
        }
        i = after
        continue
      }
    }

    // `moon.pkg` link exports inside `options(...)` or `links = { ... }`
    if file_kind == MoonPkg && (t == "options" || t == "links") {
      let k = i + 1
      let mut end_stmt = n
      if k < n && toks[k].text == "(" {
        end_stmt = find_close(toks, k, "(", ")") + 1
      } else if k + 1 < n && toks[k].text == "=" && toks[k + 1].text == "{" {
        end_stmt = find_close(toks, k + 1, "{", "}") + 1
      }
      let mut cur_target = "default"
      let mut p = i
      while p < end_stmt {
        let pt = unquote(toks[p].text)
        if (pt == "js" || pt == "wasm" || pt == "wasm-gc" || pt == "native" || pt == "c") &&
          p + 1 < end_stmt &&
          toks[p + 1].text == ":" {
          cur_target = pt
        }
        if pt == "exports" &&
          p + 2 < end_stmt &&
          toks[p + 1].text == ":" &&
          toks[p + 2].text == "[" {
          let arr_end = find_close(toks, p + 2, "[", "]")
          for q = p + 3; q < arr_end; q = q + 1 {
            if toks[q].is_string {
              let sym = unquote(toks[q].text)
              exports.push({
                kind: "pkg_link_export",
                name: sym,
                target: cur_target,
                symbol: sym,
                span: span_of_range(toks, q, q),
              })
            }
          }
          p = arr_end + 1
          continue
        }
        p = p + 1
      }
      i = if end_stmt > i { end_stmt } else { i + 1 }
      continue
    }

    // Leading attributes `#...`
    let decl_start = i
    let attrs : Array[String] = []
    let derives : Array[String] = []
    let mut has_external_attr = false
    while i < n && toks[i].text == "#" {
      let a_start = toks[i].start
      i = i + 1
      while i < n && toks[i].text != "(" && toks[i].text != "#" && !is_top_level_starter(toks[i].text) {
        i = i + 1
        if i < n && toks[i].text != "." {
          break
        }
      }
      if i < n && toks[i].text == "(" {
        i = find_close(toks, i, "(", ")") + 1
      }
      let a_end = if i > 0 { toks[i - 1].end } else { a_start + 1 }
      let attr_s = src[a_start:a_end].trim(chars=" \t\n\r").to_owned()
      attrs.push(attr_s)
      parse_derive_attr(attr_s, derives)
      if attr_s.has_prefix("#external") {
        has_external_attr = true
      }
    }
    if i >= n {
      break
    }

    // Visibility & modifiers
    let mut vis = "implicit"
    if i < n && toks[i].text == "declare" {
      i = i + 1
    }
    if i < n && (toks[i].text == "pub" || toks[i].text == "priv") {
      if toks[i].text == "priv" {
        vis = "priv"
        i = i + 1
      } else if i + 3 < n && toks[i + 1].text == "(" && toks[i + 3].text == ")" {
        vis = "pub(" + toks[i + 2].text + ")"
        i = i + 4
      } else {
        vis = "pub"
        i = i + 1
      }
    }
    let mut is_extern = has_external_attr
    let mut extern_linkage : String? = None
    let mut extern_source : String? = None
    if i < n && toks[i].text == "extern" {
      is_extern = true
      if i + 1 < n && toks[i + 1].is_string {
        extern_linkage = Some("extern " + toks[i + 1].text)
        i = i + 2
      } else {
        extern_linkage = Some("extern")
        i = i + 1
      }
    }
    let mut is_async = false
    if i < n && toks[i].text == "async" {
      is_async = true
      i = i + 1
    }
    if i >= n {
      break
    }

    let kw = toks[i].text
    // Match declaration kinds
    if kw == "fn" || kw == "predicate" || kw == "lemma" {
      let mut kind_s = if is_mbtp {
        if kw == "predicate" {
          "predicate"
        } else if kw == "lemma" {
          "lemma"
        } else {
          "logic_fn"
        }
      } else {
        "fn"
      }
      i = i + 1
      // Optional type params `[T]`
      if i < n && toks[i].text == "[" {
        i = find_close(toks, i, "[", "]") + 1
      }
      let name_start = i
      let mut receiver : String? = None
      let mut name_s = ""
      let mut name_end = i
      if i + 2 < n && toks[i + 1].text == "::" {
        receiver = Some(toks[i].text)
        name_s = toks[i].text + "::" + toks[i + 2].text
        name_end = i + 2
        if !is_mbtp {
          kind_s = "method"
        }
        i = i + 3
      } else if i < n {
        name_s = toks[i].text
        name_end = i
        i = i + 1
      }
      // Scan until `{`, `=`, or next top-level starter
      let mut body_start = -1
      let mut body_end = -1
      let mut decl_end = name_end
      while i < n {
        let tk = toks[i].text
        if tk == "(" {
          let cl = find_close(toks, i, "(", ")")
          decl_end = cl
          i = cl + 1
        } else if tk == "[" {
          let cl = find_close(toks, i, "[", "]")
          decl_end = cl
          i = cl + 1
        } else if tk == "where" && i + 1 < n && toks[i + 1].text == "{" {
          let cl = find_close(toks, i + 1, "{", "}")
          decl_end = cl
          i = cl + 1
        } else if tk == "{" {
          body_start = i
          body_end = find_close(toks, i, "{", "}")
          decl_end = body_end
          i = body_end + 1
          break
        } else if tk == "=" && i + 1 < n && toks[i + 1].is_string {
          is_extern = true
          extern_source = Some(toks[i + 1].text)
          decl_end = i + 1
          i = i + 2
          break
        } else if is_top_level_starter(tk) && tk != "raise" {
          break
        } else {
          decl_end = i
          i = i + 1
        }
      }
      let sp = span_of_range(toks, decl_start, decl_end)
      let nsp = span_of_range(toks, name_start, name_end)
      let has_body = body_start >= 0
      let bsp : Span? = if has_body {
        Some(span_of_range(toks, body_start, body_end))
      } else {
        None
      }
      let sig_end_idx = if has_body && body_start > decl_start {
        body_start - 1
      } else {
        decl_end
      }
      let ssp = span_of_range(toks, decl_start, sig_end_idx)
      let sig_text = src[ssp.start_byte:ssp.end_byte].trim(chars=" \t\n\r").to_owned()
      let body_text : String? = match bsp {
        Some(b) => Some(src[b.start_byte:b.end_byte].trim(chars=" \t\n\r").to_owned())
        None => None
      }
      if is_extern {
        let sym = match extern_source {
          Some(es) => unquote(es)
          None => name_s
        }
        exports.push({
          kind: if has_external_attr { "external_attr" } else { "extern_fn" },
          name: name_s,
          target: extern_linkage.unwrap_or("external"),
          symbol: sym,
          span: sp,
        })
      }
      decls.push({
        kind: kind_s,
        name: name_s,
        receiver,
        trait_name: None,
        target_type: None,
        visibility: vis,
        is_async,
        is_extern,
        extern_linkage,
        extern_source,
        attributes: attrs,
        derives,
        has_body,
        span: sp,
        name_span: Some(nsp),
        signature_span: Some(ssp),
        body_span: bsp,
        signature_text: sig_text,
        body_text,
        anchors: {
          decl: anchor_of_span(sp),
          name: Some(anchor_of_span(nsp)),
          signature: Some(anchor_of_span(ssp)),
          body: match bsp {
            Some(b) => Some(anchor_of_span(b))
            None => None
          },
        },
      })
      continue
    }

    // `struct`, `enum`, `extenum`, `suberror`, `type`, `trait`
    if kw == "struct" ||
      kw == "enum" ||
      kw == "extenum" ||
      kw == "suberror" ||
      kw == "type" ||
      kw == "trait" {
      let mut kind_s = match kw {
        "suberror" => "error_type"
        _ => kw
      }
      i = i + 1
      let name_idx = i
      let name_s = if i < n { toks[i].text } else { "" }
      if i < n {
        i = i + 1
      }
      let mut decl_end = name_idx
      while i < n {
        let tk = toks[i].text
        if tk == "[" {
          let cl = find_close(toks, i, "[", "]")
          decl_end = cl
          i = cl + 1
        } else if tk == "(" {
          if kw == "struct" {
            kind_s = "tuple_struct"
          }
          let cl = find_close(toks, i, "(", ")")
          decl_end = cl
          i = cl + 1
        } else if tk == "{" {
          let cl = find_close(toks, i, "{", "}")
          decl_end = cl
          i = cl + 1
          if i < n && toks[i].text == "derive" && i + 1 < n && toks[i + 1].text == "(" {
            let dcl = find_close(toks, i + 1, "(", ")")
            for q = i + 2; q < dcl; q = q + 1 {
              if toks[q].text != "," {
                derives.push(toks[q].text)
              }
            }
            decl_end = dcl
            i = dcl + 1
          }
          break
        } else if tk == "derive" && i + 1 < n && toks[i + 1].text == "(" {
          let dcl = find_close(toks, i + 1, "(", ")")
          for q = i + 2; q < dcl; q = q + 1 {
            if toks[q].text != "," {
              derives.push(toks[q].text)
            }
          }
          decl_end = dcl
          i = dcl + 1
          break
        } else if is_top_level_starter(tk) {
          break
        } else {
          decl_end = i
          i = i + 1
        }
      }
      let sp = span_of_range(toks, decl_start, decl_end)
      let nsp = span_of_range(toks, name_idx, name_idx)
      let sig_text = src[sp.start_byte:sp.end_byte].trim(chars=" \t\n\r").to_owned()
      decls.push({
        kind: kind_s,
        name: name_s,
        receiver: None,
        trait_name: None,
        target_type: None,
        visibility: vis,
        is_async: false,
        is_extern,
        extern_linkage,
        extern_source,
        attributes: attrs,
        derives,
        has_body: false,
        span: sp,
        name_span: Some(nsp),
        signature_span: Some(sp),
        body_span: None,
        signature_text: sig_text,
        body_text: None,
        anchors: {
          decl: anchor_of_span(sp),
          name: Some(anchor_of_span(nsp)),
          signature: Some(anchor_of_span(sp)),
          body: None,
        },
      })
      continue
    }

    // `impl ...` (`impl_definition` with body vs `impl_declaration` in `.mbti`)
    if kw == "impl" {
      i = i + 1
      if i < n && toks[i].text == "[" {
        i = find_close(toks, i, "[", "]") + 1
      }
      let tn_idx = i
      let trait_s = if i < n { toks[i].text } else { "" }
      if i < n {
        i = i + 1
      }
      let mut target_s : String? = None
      if i < n && toks[i].text == "for" && i + 1 < n {
        i = i + 1
        let t_start = toks[i].start
        let mut t_end = toks[i].end
        i = i + 1
        while i < n && toks[i].text != "with" && !is_top_level_starter(toks[i].text) {
          if toks[i].text == "[" {
            let cl = find_close(toks, i, "[", "]")
            t_end = toks[cl].end
            i = cl + 1
          } else {
            t_end = toks[i].end
            i = i + 1
          }
        }
        target_s = Some(src[t_start:t_end].trim(chars=" \t\n\r").to_owned())
      }
      let mut has_body = false
      let mut body_start = -1
      let mut body_end = -1
      let mut decl_end = if i > 0 { i - 1 } else { tn_idx }
      let mut method_s : String? = None
      if i < n && toks[i].text == "with" {
        i = i + 1
        if i < n && toks[i].text == "fn" {
          i = i + 1
        }
        if i < n {
          method_s = Some(toks[i].text)
          decl_end = i
          i = i + 1
        }
        while i < n {
          if toks[i].text == "(" {
            let cl = find_close(toks, i, "(", ")")
            decl_end = cl
            i = cl + 1
          } else if toks[i].text == "{" {
            has_body = true
            body_start = i
            body_end = find_close(toks, i, "{", "}")
            decl_end = body_end
            i = body_end + 1
            break
          } else if is_top_level_starter(toks[i].text) {
            break
          } else {
            decl_end = i
            i = i + 1
          }
        }
      }
      let full_name = StringBuilder()
      full_name.write_string(trait_s)
      match target_s {
        Some(ts) => {
          full_name.write_string(" for ")
          full_name.write_string(ts)
        }
        None => ()
      }
      match method_s {
        Some(ms) => {
          full_name.write_string("::")
          full_name.write_string(ms)
        }
        None => ()
      }
      let sp = span_of_range(toks, decl_start, decl_end)
      let nsp = span_of_range(toks, tn_idx, tn_idx)
      let bsp : Span? = if has_body {
        Some(span_of_range(toks, body_start, body_end))
      } else {
        None
      }
      let sig_end_idx = if has_body && body_start > decl_start {
        body_start - 1
      } else {
        decl_end
      }
      let ssp = span_of_range(toks, decl_start, sig_end_idx)
      decls.push({
        kind: if has_body { "impl" } else { "impl_decl" },
        name: full_name.to_string(),
        receiver: None,
        trait_name: Some(trait_s),
        target_type: target_s,
        visibility: vis,
        is_async: false,
        is_extern: false,
        extern_linkage: None,
        extern_source: None,
        attributes: attrs,
        derives,
        has_body,
        span: sp,
        name_span: Some(nsp),
        signature_span: Some(ssp),
        body_span: bsp,
        signature_text: src[ssp.start_byte:ssp.end_byte].trim(chars=" \t\n\r").to_owned(),
        body_text: match bsp {
          Some(b) => Some(src[b.start_byte:b.end_byte].trim(chars=" \t\n\r").to_owned())
          None => None
        },
        anchors: {
          decl: anchor_of_span(sp),
          name: Some(anchor_of_span(nsp)),
          signature: Some(anchor_of_span(ssp)),
          body: match bsp {
            Some(b) => Some(anchor_of_span(b))
            None => None
          },
        },
      })
      continue
    }

    // `test "name" { ... }`
    if kw == "test" {
      i = i + 1
      let mut name_s = "<anonymous_test>"
      let mut nsp : Span? = None
      if i < n && toks[i].is_string {
        name_s = unquote(toks[i].text)
        nsp = Some(span_of_range(toks, i, i))
        i = i + 1
      }
      let mut body_start = -1
      let mut body_end = -1
      let mut decl_end = if i > 0 { i - 1 } else { decl_start }
      while i < n {
        if toks[i].text == "(" {
          let cl = find_close(toks, i, "(", ")")
          decl_end = cl
          i = cl + 1
        } else if toks[i].text == "{" {
          body_start = i
          body_end = find_close(toks, i, "{", "}")
          decl_end = body_end
          i = body_end + 1
          break
        } else {
          i = i + 1
        }
      }
      let sp = span_of_range(toks, decl_start, decl_end)
      let bsp : Span? = if body_start >= 0 {
        Some(span_of_range(toks, body_start, body_end))
      } else {
        None
      }
      let sig_end_idx = if body_start > decl_start { body_start - 1 } else { decl_end }
      let ssp = span_of_range(toks, decl_start, sig_end_idx)
      decls.push({
        kind: "test",
        name: name_s,
        receiver: None,
        trait_name: None,
        target_type: None,
        visibility: vis,
        is_async,
        is_extern: false,
        extern_linkage: None,
        extern_source: None,
        attributes: attrs,
        derives,
        has_body: body_start >= 0,
        span: sp,
        name_span: nsp,
        signature_span: Some(ssp),
        body_span: bsp,
        signature_text: src[ssp.start_byte:ssp.end_byte].trim(chars=" \t\n\r").to_owned(),
        body_text: match bsp {
          Some(b) => Some(src[b.start_byte:b.end_byte].trim(chars=" \t\n\r").to_owned())
          None => None
        },
        anchors: {
          decl: anchor_of_span(sp),
          name: match nsp {
            Some(ns) => Some(anchor_of_span(ns))
            None => None
          },
          signature: Some(anchor_of_span(ssp)),
          body: match bsp {
            Some(b) => Some(anchor_of_span(b))
            None => None
          },
        },
      })
      continue
    }

    // `const NAME ...` or `let name ...`
    if kw == "const" || kw == "let" {
      let kind_s = if kw == "const" { "const" } else { "val" }
      i = i + 1
      let name_idx = i
      let name_s = if i < n { toks[i].text } else { "" }
      if i < n {
        i = i + 1
      }
      let mut eq_idx = -1
      let mut decl_end = name_idx
      while i < n {
        let tk = toks[i].text
        if tk == "=" && eq_idx < 0 {
          eq_idx = i
          decl_end = i
          i = i + 1
        } else if tk == "{" {
          let cl = find_close(toks, i, "{", "}")
          decl_end = cl
          i = cl + 1
        } else if tk == "(" {
          let cl = find_close(toks, i, "(", ")")
          decl_end = cl
          i = cl + 1
        } else if tk == "[" {
          let cl = find_close(toks, i, "[", "]")
          decl_end = cl
          i = cl + 1
        } else if is_top_level_starter(tk) {
          break
        } else {
          decl_end = i
          i = i + 1
        }
      }
      let sp = span_of_range(toks, decl_start, decl_end)
      let nsp = span_of_range(toks, name_idx, name_idx)
      let has_body = eq_idx >= 0 && eq_idx < decl_end
      let bsp : Span? = if has_body {
        Some(span_of_range(toks, eq_idx + 1, decl_end))
      } else {
        None
      }
      let sig_end_idx = if eq_idx > decl_start { eq_idx } else { decl_end }
      let ssp = span_of_range(toks, decl_start, sig_end_idx)
      decls.push({
        kind: kind_s,
        name: name_s,
        receiver: None,
        trait_name: None,
        target_type: None,
        visibility: vis,
        is_async: false,
        is_extern: false,
        extern_linkage: None,
        extern_source: None,
        attributes: attrs,
        derives,
        has_body,
        span: sp,
        name_span: Some(nsp),
        signature_span: Some(ssp),
        body_span: bsp,
        signature_text: src[ssp.start_byte:ssp.end_byte].trim(chars=" \t\n\r").to_owned(),
        body_text: match bsp {
          Some(b) => Some(src[b.start_byte:b.end_byte].trim(chars=" \t\n\r").to_owned())
          None => None
        },
        anchors: {
          decl: anchor_of_span(sp),
          name: Some(anchor_of_span(nsp)),
          signature: Some(anchor_of_span(ssp)),
          body: match bsp {
            Some(b) => Some(anchor_of_span(b))
            None => None
          },
        },
      })
      continue
    }

    i = i + 1
  }

  {
    schema: "moonbit-syntax-extract/1",
    grammar: if is_mbtp {
      "moonbit-pure-mbtp"
    } else {
      "moonbit-pure-syntax"
    },
    file_kind,
    path,
    has_error: false,
    error_count: 0,
    errors: [],
    package_name: pkg_name,
    imports,
    foreign_exports: exports,
    declarations: decls,
  }
}
