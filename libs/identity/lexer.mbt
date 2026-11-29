///| MoonBit token lexer for interface and body canonicalization.
/// Discards comments, whitespace, and source positions while preserving all
/// semantic tokens (identifiers, types, package prefixes, literals, operators, punctuation).
/// Tokenizes MoonBit string interpolations (`"pre\{expr}post"` and `$|pre\{expr}post`)
/// into literal segments + `\{` <lexed expr tokens> `\}` so alpha-renaming bound variables
/// inside interpolated expressions produces byte-identical canonical streams while preserving
/// all literal string fragments verbatim (P1-07 / C14).

///|
#derive(Debug, Eq)
pub(all) enum TokenKind {
  Keyword
  LowerIdent
  UpperIdent
  PkgIdent
  StringLit
  BytesLit
  CharLit
  NumberLit
  Operator
  Punct
  AttrPrefix
}

///|
#derive(Debug, Eq)
pub(all) struct Token {
  kind : TokenKind
  text : String
}

///|
fn is_ascii_alpha(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn is_ascii_upper(c : Int) -> Bool {
  c >= 65 && c <= 90
}

///|
fn is_ascii_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn is_ident_continue(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 95
}

///|
fn is_space(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
fn is_moonbit_keyword(s : String) -> Bool {
  match s {
    "as"
    | "async"
    | "break"
    | "catch"
    | "const"
    | "continue"
    | "declare"
    | "defer"
    | "derive"
    | "else"
    | "enum"
    | "errdefer"
    | "extenum"
    | "extend"
    | "extern"
    | "false"
    | "fn"
    | "for"
    | "guard"
    | "if"
    | "impl"
    | "import"
    | "in"
    | "is"
    | "lemma"
    | "let"
    | "lexmatch"
    | "loop"
    | "match"
    | "mut"
    | "nocancel"
    | "noraise"
    | "not"
    | "package"
    | "predicate"
    | "priv"
    | "proof_assert"
    | "pub"
    | "raise"
    | "return"
    | "self"
    | "struct"
    | "suberror"
    | "test"
    | "trait"
    | "true"
    | "try"
    | "type"
    | "typealias"
    | "using"
    | "where"
    | "while"
    | "with" => true
    _ => false
  }
}

///| Scan forward from `start` (right after `\{`) to the matching `}` of a MoonBit
/// string interpolation expression, respecting nested `{...}`, nested strings, chars,
/// and comments. Returns `(expr_end, next_pos_after_brace)`.
fn scan_interp_expr_end(src : String, start : Int, limit : Int) -> (Int, Int) {
  let mut i = start
  let mut depth = 1
  while i < limit {
    let ch = src[i].to_int()
    // Nested line comment
    if ch == 47 && i + 1 < limit && src[i + 1].to_int() == 47 {
      i = i + 2
      while i < limit && src[i].to_int() != 10 {
        i = i + 1
      }
      continue
    }
    // Nested block comment
    if ch == 47 && i + 1 < limit && src[i + 1].to_int() == 42 {
      i = i + 2
      let mut cdepth = 1
      while i < limit && cdepth > 0 {
        if src[i].to_int() == 47 && i + 1 < limit && src[i + 1].to_int() == 42 {
          cdepth = cdepth + 1
          i = i + 2
        } else if src[i].to_int() == 42 && i + 1 < limit && src[i + 1].to_int() == 47 {
          cdepth = cdepth - 1
          i = i + 2
        } else {
          i = i + 1
        }
      }
      continue
    }
    // Nested string literal inside interpolation (which itself may contain `\{...}`)
    if ch == 34 {
      i = i + 1
      while i < limit {
        let sc = src[i].to_int()
        if sc == 92 && i + 1 < limit {
          if src[i + 1].to_int() == 123 {
            let (_, after_nested) = scan_interp_expr_end(src, i + 2, limit)
            i = after_nested
          } else {
            i = i + 2
          }
        } else if sc == 34 {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      continue
    }
    // Nested char literal
    if ch == 39 {
      i = i + 1
      while i < limit {
        let sc = src[i].to_int()
        if sc == 92 && i + 1 < limit {
          i = i + 2
        } else if sc == 39 {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      continue
    }
    if ch == 123 {
      depth = depth + 1
      i = i + 1
    } else if ch == 125 {
      depth = depth - 1
      if depth == 0 {
        return (i, i + 1)
      }
      i = i + 1
    } else {
      i = i + 1
    }
  }
  (limit, limit)
}

///| Lex a double-quoted string literal starting at `start_quote`, splitting any unescaped
/// `\{expr}` interpolations into literal fragments + `\{` + lexed expr tokens + `\}`.
fn lex_string_with_interp(
  src : String,
  start_quote : Int,
  limit : Int,
  tokens : Array[Token],
) -> Int {
  let mut i = start_quote + 1
  let mut seg_start = i
  let mut has_interp = false
  while i < limit {
    let ch = src[i].to_int()
    if ch == 92 && i + 1 < limit {
      if src[i + 1].to_int() == 123 {
        if has_interp {
          tokens.push({ kind: Operator, text: "\\+" })
        }
        tokens.push({
          kind: StringLit,
          text: "\"" + src[seg_start:i].to_owned() + "\"",
        })
        has_interp = true
        tokens.push({ kind: Operator, text: "\\{" })
        let expr_start = i + 2
        let (expr_end, after_brace) = scan_interp_expr_end(src, expr_start, limit)
        lex_moonbit_range(src, expr_start, expr_end, tokens)
        tokens.push({ kind: Punct, text: "\\}" })
        i = after_brace
        seg_start = i
        continue
      } else {
        i = i + 2
        continue
      }
    } else if ch == 34 {
      if !has_interp {
        tokens.push({ kind: StringLit, text: src[start_quote:i + 1].to_owned() })
      } else {
        tokens.push({ kind: Operator, text: "\\+" })
        tokens.push({
          kind: StringLit,
          text: "\"" + src[seg_start:i].to_owned() + "\"",
        })
      }
      return i + 1
    } else {
      i = i + 1
    }
  }
  if !has_interp {
    tokens.push({ kind: StringLit, text: src[start_quote:limit].to_owned() })
  } else {
    tokens.push({ kind: Operator, text: "\\+" })
    tokens.push({
      kind: StringLit,
      text: "\"" + src[seg_start:limit].to_owned() + "\"",
    })
  }
  limit
}

///| Lex a multiline interpolation fragment `$|...` up to `\n`, tokenizing `\{expr}` inside.
fn lex_multiline_interp(
  src : String,
  start : Int,
  limit : Int,
  tokens : Array[Token],
) -> Int {
  let mut line_end = start + 2
  while line_end < limit && src[line_end].to_int() != 10 {
    line_end = line_end + 1
  }
  let mut i = start + 2
  let mut seg_start = i
  let mut has_interp = false
  while i < line_end {
    let ch = src[i].to_int()
    if ch == 92 && i + 1 < line_end {
      if src[i + 1].to_int() == 123 {
        if has_interp {
          tokens.push({ kind: Operator, text: "\\+" })
          tokens.push({
            kind: StringLit,
            text: "\"" + src[seg_start:i].to_owned() + "\"",
          })
        } else {
          tokens.push({
            kind: StringLit,
            text: "$|" + src[seg_start:i].to_owned(),
          })
        }
        has_interp = true
        tokens.push({ kind: Operator, text: "\\{" })
        let expr_start = i + 2
        let (expr_end, after_brace) = scan_interp_expr_end(
          src, expr_start, line_end,
        )
        lex_moonbit_range(src, expr_start, expr_end, tokens)
        tokens.push({ kind: Punct, text: "\\}" })
        i = after_brace
        seg_start = i
        continue
      } else {
        i = i + 2
        continue
      }
    } else {
      i = i + 1
    }
  }
  if !has_interp {
    tokens.push({ kind: StringLit, text: src[start:line_end].to_owned() })
  } else {
    tokens.push({ kind: Operator, text: "\\+" })
    tokens.push({
      kind: StringLit,
      text: "\"" + src[seg_start:line_end].to_owned() + "\"",
    })
  }
  line_end
}

///| Lex `src[start..limit)` appending tokens into `tokens`.
fn lex_moonbit_range(
  src : String,
  start : Int,
  limit : Int,
  tokens : Array[Token],
) -> Unit {
  let mut i = start
  while i < limit {
    let c = src[i].to_int()
    // Whitespace
    if is_space(c) {
      i = i + 1
      continue
    }
    // Line comment: // ...
    if c == 47 && i + 1 < limit && src[i + 1].to_int() == 47 {
      i = i + 2
      while i < limit && src[i].to_int() != 10 {
        i = i + 1
      }
      continue
    }
    // Nested block comment: /* ... */
    if c == 47 && i + 1 < limit && src[i + 1].to_int() == 42 {
      i = i + 2
      let mut depth = 1
      while i < limit && depth > 0 {
        if src[i].to_int() == 47 && i + 1 < limit && src[i + 1].to_int() == 42 {
          depth = depth + 1
          i = i + 2
        } else if src[i].to_int() == 42 && i + 1 < limit && src[i + 1].to_int() == 47 {
          depth = depth - 1
          i = i + 2
        } else {
          i = i + 1
        }
      }
      continue
    }
    // Raw multiline string fragment (no interpolation): #|...
    if c == 35 && i + 1 < limit && src[i + 1].to_int() == 124 {
      let s = i
      i = i + 2
      while i < limit && src[i].to_int() != 10 {
        i = i + 1
      }
      tokens.push({ kind: StringLit, text: src[s:i].to_owned() })
      continue
    }
    // Interpolated multiline string fragment: $|...
    if c == 36 && i + 1 < limit && src[i + 1].to_int() == 124 {
      i = lex_multiline_interp(src, i, limit, tokens)
      continue
    }
    // Bytes literal: b"..."
    if c == 98 && i + 1 < limit && src[i + 1].to_int() == 34 {
      let s = i
      i = i + 2
      while i < limit {
        let ch = src[i].to_int()
        if ch == 92 && i + 1 < limit {
          i = i + 2
        } else if ch == 34 {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      tokens.push({ kind: BytesLit, text: src[s:i].to_owned() })
      continue
    }
    // Byte char literal: b'...'
    if c == 98 && i + 1 < limit && src[i + 1].to_int() == 39 {
      let s = i
      i = i + 2
      while i < limit {
        let ch = src[i].to_int()
        if ch == 92 && i + 1 < limit {
          i = i + 2
        } else if ch == 39 {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      tokens.push({ kind: CharLit, text: src[s:i].to_owned() })
      continue
    }
    // String literal with interpolation support: "..."
    if c == 34 {
      i = lex_string_with_interp(src, i, limit, tokens)
      continue
    }
    // Char literal: '...'
    if c == 39 {
      let s = i
      i = i + 1
      while i < limit {
        let ch = src[i].to_int()
        if ch == 92 && i + 1 < limit {
          i = i + 2
        } else if ch == 39 {
          i = i + 1
          break
        } else {
          i = i + 1
        }
      }
      tokens.push({ kind: CharLit, text: src[s:i].to_owned() })
      continue
    }
    // Package identifier: @pkg or @a/b/c
    if c == 64 {
      let s = i
      i = i + 1
      while i < limit {
        let ch = src[i].to_int()
        if is_ident_continue(ch) || ch == 47 || ch == 45 {
          i = i + 1
        } else {
          break
        }
      }
      tokens.push({ kind: PkgIdent, text: src[s:i].to_owned() })
      continue
    }
    // Number literal
    if is_ascii_digit(c) {
      let s = i
      i = i + 1
      while i < limit {
        let ch = src[i].to_int()
        if is_ident_continue(ch) ||
          (ch == 46 && i + 1 < limit && is_ascii_digit(src[i + 1].to_int())) {
          i = i + 1
        } else {
          break
        }
      }
      tokens.push({ kind: NumberLit, text: src[s:i].to_owned() })
      continue
    }
    // Identifiers & keywords
    if is_ascii_alpha(c) || c == 95 {
      let s = i
      i = i + 1
      while i < limit && is_ident_continue(src[i].to_int()) {
        i = i + 1
      }
      let word = src[s:i].to_owned()
      if is_moonbit_keyword(word) {
        tokens.push({ kind: Keyword, text: word })
      } else if is_ascii_upper(c) {
        tokens.push({ kind: UpperIdent, text: word })
      } else {
        tokens.push({ kind: LowerIdent, text: word })
      }
      continue
    }
    // Attribute prefix '#'
    if c == 35 {
      tokens.push({ kind: AttrPrefix, text: "#" })
      i = i + 1
      continue
    }
    // Three-char operators
    if i + 2 < limit {
      let s3 = src[i:i + 3].to_owned()
      if s3 == "..=" || s3 == "..<" {
        tokens.push({ kind: Operator, text: s3 })
        i = i + 3
        continue
      }
    }
    // Two-char operators
    if i + 1 < limit {
      let s2 = src[i:i + 2].to_owned()
      match s2 {
        "::"
        | "->"
        | "=>"
        | ".."
        | "=="
        | "!="
        | "<="
        | ">="
        | "&&"
        | "||"
        | "<<"
        | ">>"
        | "+="
        | "-="
        | "*="
        | "/="
        | "%="
        | "|>" => {
          tokens.push({ kind: Operator, text: s2 })
          i = i + 2
          continue
        }
        _ => ()
      }
    }
    // Single-char punctuation / operators
    let s1 = src[i:i + 1].to_owned()
    match s1 {
      "(" | ")" | "[" | "]" | "{" | "}" | "," | ";" | ":" | "." | "~" | "?" =>
        tokens.push({ kind: Punct, text: s1 })
      _ => tokens.push({ kind: Operator, text: s1 })
    }
    i = i + 1
  }
}

///| Lex MoonBit source into semantic tokens, stripping all whitespace and comments.
pub fn lex_moonbit(src : String) -> Array[Token] {
  let tokens : Array[Token] = []
  lex_moonbit_range(src, 0, src.length(), tokens)
  tokens
}
