///|
/// Stateful MARS 1.0 Lexer implementing `GRAMMAR.ebnf` lexical rules:
/// - Line-ending normalization (CRLF/CR -> LF) with exact 1-based `file:line:col` spans
/// - `--` line comments (preserving terminating newline)
/// - JSON-escaped `STRING`, `HEXSTRING` (`"[0-9a-f]{64}"`), and
///   `EARSSTRING` (`"sha256-ears-utf8-v1:[0-9a-f]{64}"`)
/// - Multiline backtick `TERM` literals with `` \` `` and `\\` escapes
/// - `EXT` (`x-*.*`), `RANGE`, `SEMVER`, `DATE`, `NAT`, `1.0`, `ID`/keywords, punctuation.

///|
fn is_ascii_alpha(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn is_ascii_lower(c : Int) -> Bool {
  c >= 97 && c <= 122
}

///|
fn is_ascii_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn is_lower_hex(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn is_any_hex(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 65 && c <= 70) || (c >= 97 && c <= 102)
}

///|
fn hex_val(c : Int) -> Int {
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 65 + 10
  } else {
    c - 97 + 10
  }
}

///|
fn is_word_stop(c : Int) -> Bool {
  c == 32 ||
  c == 9 ||
  c == 10 ||
  c == 13 ||
  c == 34 || // "
  c == 96 || // `
  c == 58 || // :
  c == 44 || // ,
  c == 123 || // {
  c == 125 || // }
  c == 61 // =
}

///|
fn is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i in 0..<64 {
    if !is_lower_hex(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn is_ears_digest_str(s : String) -> Bool {
  let prefix = "sha256-ears-utf8-v1:"
  if s.length() != prefix.length() + 64 || !s.has_prefix(prefix) {
    return false
  }
  let hex_part = s.unsafe_substring(start=prefix.length(), end=s.length())
  is_hex64(hex_part)
}

///|
fn is_date_lexeme(s : String) -> Bool {
  if s.length() != 10 {
    return false
  }
  is_ascii_digit(s.code_unit_at(0).to_int()) &&
  is_ascii_digit(s.code_unit_at(1).to_int()) &&
  is_ascii_digit(s.code_unit_at(2).to_int()) &&
  is_ascii_digit(s.code_unit_at(3).to_int()) &&
  s.code_unit_at(4).to_int() == 45 &&
  is_ascii_digit(s.code_unit_at(5).to_int()) &&
  is_ascii_digit(s.code_unit_at(6).to_int()) &&
  s.code_unit_at(7).to_int() == 45 &&
  is_ascii_digit(s.code_unit_at(8).to_int()) &&
  is_ascii_digit(s.code_unit_at(9).to_int())
}

///|
fn is_nat_lexeme(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  if s == "0" {
    return true
  }
  let c0 = s.code_unit_at(0).to_int()
  if c0 < 49 || c0 > 57 {
    return false
  }
  for i in 1..<s.length() {
    if !is_ascii_digit(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn is_semver_ident_char(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 45
}

///|
fn is_semver_prerelease_part(p : String) -> Bool {
  if p.is_empty() {
    return false
  }
  let mut all_digits = true
  for i in 0..<p.length() {
    let c = p.code_unit_at(i).to_int()
    if !is_semver_ident_char(c) {
      return false
    }
    if !is_ascii_digit(c) {
      all_digits = false
    }
  }
  if all_digits {
    is_nat_lexeme(p)
  } else {
    true
  }
}

///|
fn is_semver_build_part(p : String) -> Bool {
  if p.is_empty() {
    return false
  }
  for i in 0..<p.length() {
    if !is_semver_ident_char(p.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn is_semver_lexeme(s : String) -> Bool {
  // Exact SemVer 2.0.0: MAJOR.MINOR.PATCH[-prerelease][+build]
  let plus_idx = find_substring(s, "+")
  let before_build = if plus_idx >= 0 {
    let build = s.unsafe_substring(start=plus_idx + 1, end=s.length())
    if build.is_empty() || find_substring(build, "+") >= 0 {
      return false
    }
    for part in build.split(".") {
      if !is_semver_build_part(part.to_owned()) {
        return false
      }
    }
    s.unsafe_substring(start=0, end=plus_idx)
  } else {
    s
  }
  let dash_idx = find_substring(before_build, "-")
  let core = if dash_idx >= 0 {
    let pre = before_build.unsafe_substring(
      start=dash_idx + 1,
      end=before_build.length(),
    )
    if pre.is_empty() {
      return false
    }
    for part in pre.split(".") {
      if !is_semver_prerelease_part(part.to_owned()) {
        return false
      }
    }
    before_build.unsafe_substring(start=0, end=dash_idx)
  } else {
    before_build
  }
  let parts : Array[String] = []
  for p in core.split(".") {
    parts.push(p.to_owned())
  }
  parts.length() == 3 &&
  is_nat_lexeme(parts[0]) &&
  is_nat_lexeme(parts[1]) &&
  is_nat_lexeme(parts[2])
}

///|
fn is_version_xy(s : String) -> Bool {
  let parts : Array[String] = []
  for p in s.split(".") {
    parts.push(p.to_owned())
  }
  parts.length() == 2 && is_nat_lexeme(parts[0]) && is_nat_lexeme(parts[1])
}

///|
fn is_id_body_char(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 95 || c == 46 || c == 45
}

///|
fn is_valid_id(s : String) -> Bool {
  if s.is_empty() || !is_ascii_alpha(s.code_unit_at(0).to_int()) {
    return false
  }
  for i in 1..<s.length() {
    if !is_id_body_char(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn is_ext_lexeme(s : String) -> Bool {
  if !s.has_prefix("x-") {
    return false
  }
  let dot = find_substring(s, ".")
  if dot <= 2 || dot + 1 >= s.length() {
    return false
  }
  let ns = s.unsafe_substring(start=2, end=dot)
  if ns.is_empty() || !is_ascii_lower(ns.code_unit_at(0).to_int()) {
    return false
  }
  for i in 1..<ns.length() {
    let c = ns.code_unit_at(i).to_int()
    if !(is_ascii_lower(c) || is_ascii_digit(c) || c == 45) {
      return false
    }
  }
  let rest = s.unsafe_substring(start=dot + 1, end=s.length())
  is_valid_id(rest)
}

///|
fn is_range_lexeme(s : String) -> Bool {
  let dd = find_substring(s, "..")
  if dd <= 0 || dd + 2 >= s.length() {
    return false
  }
  let lhs = s.unsafe_substring(start=0, end=dd)
  let rhs = s.unsafe_substring(start=dd + 2, end=s.length())
  if find_substring(rhs, "..") >= 0 {
    return false
  }
  is_valid_id(lhs) &&
  is_valid_id(rhs) &&
  is_ascii_digit(lhs.code_unit_at(lhs.length() - 1).to_int()) &&
  is_ascii_digit(rhs.code_unit_at(rhs.length() - 1).to_int())
}

///|
/// Lex a MARS 1.0 source string into tokens + lexical diagnostics.
pub fn lex_mars(file : String, source : String) -> (Array[Token], Array[Diagnostic]) {
  let tokens : Array[Token] = []
  let diags : Array[Diagnostic] = []
  let len = source.length()
  let mut i = 0
  let mut line = 1
  let mut col = 1

  for ;; {
    if i >= len {
      break
    }
    let c = source.code_unit_at(i).to_int()

    // Horizontal whitespace
    if c == 32 || c == 9 {
      i = i + 1
      col = col + 1
      continue
    }

    // Line endings (normalize CRLF / CR / LF)
    if c == 13 {
      let sp = Span::new(file, line, col)
      if i + 1 < len && source.code_unit_at(i + 1).to_int() == 10 {
        i = i + 2
      } else {
        i = i + 1
      }
      tokens.push({ kind: Newline, lexeme: "\n", span: sp })
      line = line + 1
      col = 1
      continue
    }
    if c == 10 {
      let sp = Span::new(file, line, col)
      tokens.push({ kind: Newline, lexeme: "\n", span: sp })
      i = i + 1
      line = line + 1
      col = 1
      continue
    }

    // `--` line comment
    if c == 45 && i + 1 < len && source.code_unit_at(i + 1).to_int() == 45 {
      i = i + 2
      col = col + 2
      for ;; {
        if i >= len {
          break
        }
        let ch = source.code_unit_at(i).to_int()
        if ch == 10 || ch == 13 {
          break
        }
        i = i + 1
        col = col + 1
      }
      continue
    }

    let start_span = Span::new(file, line, col)

    // Punctuation
    if c == 58 {
      if i + 1 < len && source.code_unit_at(i + 1).to_int() == 61 {
        tokens.push({ kind: ColonEq, lexeme: ":=", span: start_span })
        i = i + 2
        col = col + 2
      } else {
        tokens.push({ kind: Colon, lexeme: ":", span: start_span })
        i = i + 1
        col = col + 1
      }
      continue
    }
    if c == 44 {
      tokens.push({ kind: Comma, lexeme: ",", span: start_span })
      i = i + 1
      col = col + 1
      continue
    }
    if c == 123 {
      tokens.push({ kind: LBrace, lexeme: "{", span: start_span })
      i = i + 1
      col = col + 1
      continue
    }
    if c == 125 {
      tokens.push({ kind: RBrace, lexeme: "}", span: start_span })
      i = i + 1
      col = col + 1
      continue
    }
    if c == 61 {
      tokens.push({ kind: Eq, lexeme: "=", span: start_span })
      i = i + 1
      col = col + 1
      continue
    }

    // Double-quoted JSON-escaped STRING / HEXSTRING / EARSSTRING
    if c == 34 {
      let start_i = i
      i = i + 1
      col = col + 1
      let sb = StringBuilder()
      let mut closed = false
      let mut bad_escape = false
      for ;; {
        if i >= len {
          break
        }
        let ch = source.code_unit_at(i).to_int()
        if ch == 34 {
          i = i + 1
          col = col + 1
          closed = true
          break
        }
        if ch == 10 || ch == 13 {
          break
        }
        if ch < 0x20 {
          diags.push({
            severity: "error",
            code: "E_LEX_CTRL_CHAR",
            message: "unescaped control character in string literal",
            span: Span::new(file, line, col),
            block_id: "",
            hint: "Escape control characters using JSON escape sequences (\\n, \\t, \\uXXXX).",
          })
          bad_escape = true
          i = i + 1
          col = col + 1
          continue
        }
        if ch == 92 {
          // Escape sequence
          if i + 1 >= len {
            break
          }
          let esc = source.code_unit_at(i + 1).to_int()
          match esc {
            34 => {
              sb.write_char('"')
              i = i + 2
              col = col + 2
            }
            92 => {
              sb.write_char('\\')
              i = i + 2
              col = col + 2
            }
            47 => {
              sb.write_char('/')
              i = i + 2
              col = col + 2
            }
            98 => {
              sb.write_char('\b')
              i = i + 2
              col = col + 2
            }
            102 => {
              sb.write_char('\u000c')
              i = i + 2
              col = col + 2
            }
            110 => {
              sb.write_char('\n')
              i = i + 2
              col = col + 2
            }
            114 => {
              sb.write_char('\r')
              i = i + 2
              col = col + 2
            }
            116 => {
              sb.write_char('\t')
              i = i + 2
              col = col + 2
            }
            117 =>
              if i + 5 < len &&
                is_any_hex(source.code_unit_at(i + 2).to_int()) &&
                is_any_hex(source.code_unit_at(i + 3).to_int()) &&
                is_any_hex(source.code_unit_at(i + 4).to_int()) &&
                is_any_hex(source.code_unit_at(i + 5).to_int()) {
                let codepoint = (hex_val(source.code_unit_at(i + 2).to_int()) <<
                  12) |
                  (hex_val(source.code_unit_at(i + 3).to_int()) << 8) |
                  (hex_val(source.code_unit_at(i + 4).to_int()) << 4) |
                  hex_val(source.code_unit_at(i + 5).to_int())
                match Int::to_char(codepoint) {
                  Some(decoded) => sb.write_char(decoded)
                  None => sb.write_char('?')
                }
                i = i + 6
                col = col + 6
              } else {
                diags.push({
                  severity: "error",
                  code: "E_LEX_STRING_ESCAPE",
                  message: "invalid \\uXXXX unicode escape in string literal",
                  span: Span::new(file, line, col),
                  block_id: "",
                  hint: "Provide four hexadecimal digits after \\u.",
                })
                bad_escape = true
                i = i + 2
                col = col + 2
              }
            _ => {
              diags.push({
                severity: "error",
                code: "E_LEX_STRING_ESCAPE",
                message: "invalid escape sequence in string literal",
                span: Span::new(file, line, col),
                block_id: "",
                hint: "Use standard JSON escapes: \\\", \\\\, \\/, \\b, \\f, \\n, \\r, \\t, or \\uXXXX.",
              })
              bad_escape = true
              i = i + 2
              col = col + 2
            }
          }
        } else {
          // Copy UTF-16 code unit / Unicode char cleanly via substring slice
          let ch_str = source.unsafe_substring(start=i, end=i + 1)
          sb.write_string(ch_str)
          i = i + 1
          col = col + 1
        }
      }
      if !closed {
        diags.push({
          severity: "error",
          code: "E_LEX_UNCLOSED_STRING",
          message: "unclosed string literal",
          span: start_span,
          block_id: "",
          hint: "Terminate string literals with a closing double quote `\"` on the same line.",
        })
      } else if !bad_escape {
        let val_str = sb.to_string()
        let raw_lex = source.unsafe_substring(start=start_i, end=i)
        let kind : TokenKind = if is_hex64(val_str) {
          HexString(val_str)
        } else if is_ears_digest_str(val_str) {
          EarsString(val_str)
        } else {
          StringLit(val_str)
        }
        tokens.push({ kind, lexeme: raw_lex, span: start_span })
      }
      continue
    }

    // Backtick TERM literal (may span multiple lines!)
    if c == 96 {
      let start_i = i
      i = i + 1
      col = col + 1
      let sb = StringBuilder()
      let mut closed = false
      for ;; {
        if i >= len {
          break
        }
        let ch = source.code_unit_at(i).to_int()
        if ch == 96 {
          i = i + 1
          col = col + 1
          closed = true
          break
        }
        if ch == 92 && i + 1 < len {
          let nxt = source.code_unit_at(i + 1).to_int()
          if nxt == 96 {
            sb.write_char('`')
            i = i + 2
            col = col + 2
            continue
          } else if nxt == 92 {
            sb.write_char('\\')
            i = i + 2
            col = col + 2
            continue
          } else if nxt == 10 || nxt == 13 {
            diags.push({
              severity: "error",
              code: "E_LEX_TERM_ESCAPE",
              message: "backslash immediately before newline is forbidden inside backtick term",
              span: Span::new(file, line, col),
              block_id: "",
              hint: "Break lines naturally inside backtick terms without trailing backslashes.",
            })
            i = i + 1
            col = col + 1
            continue
          }
        }
        if ch == 13 {
          sb.write_char('\n')
          if i + 1 < len && source.code_unit_at(i + 1).to_int() == 10 {
            i = i + 2
          } else {
            i = i + 1
          }
          line = line + 1
          col = 1
          continue
        }
        if ch == 10 {
          sb.write_char('\n')
          i = i + 1
          line = line + 1
          col = 1
          continue
        }
        sb.write_string(source.unsafe_substring(start=i, end=i + 1))
        i = i + 1
        col = col + 1
      }
      if !closed {
        diags.push({
          severity: "error",
          code: "E_LEX_UNCLOSED_TERM",
          message: "unclosed backtick term literal",
          span: start_span,
          block_id: "",
          hint: "Close the term with a matching backtick `` ` ``.",
        })
      } else {
        let term_text = sb.to_string().trim().to_owned()
        if term_text.is_empty() {
          diags.push({
            severity: "error",
            code: "E_LEX_EMPTY_TERM",
            message: "empty backtick term literal is not allowed",
            span: start_span,
            block_id: "",
            hint: "Provide a nonempty expression inside backticks.",
          })
        } else {
          tokens.push({
            kind: Term(term_text),
            lexeme: source.unsafe_substring(start=start_i, end=i),
            span: start_span,
          })
        }
      }
      continue
    }

    // Bare word / number / date / semver / version / range / ext / id
    let start_i = i
    for ;; {
      if i >= len {
        break
      }
      let ch = source.code_unit_at(i).to_int()
      if is_word_stop(ch) {
        break
      }
      i = i + 1
      col = col + 1
    }
    let word = source.unsafe_substring(start=start_i, end=i)
    if word.is_empty() {
      diags.push({
        severity: "error",
        code: "E_LEX_UNEXPECTED_CHAR",
        message: "unexpected character at line \{line}, col \{col}",
        span: start_span,
        block_id: "",
        hint: "Remove the invalid character.",
      })
      i = i + 1
      col = col + 1
      continue
    }
    let c0 = word.code_unit_at(0).to_int()
    if is_ascii_digit(c0) {
      if is_date_lexeme(word) {
        tokens.push({ kind: Date(word), lexeme: word, span: start_span })
      } else if is_semver_lexeme(word) {
        tokens.push({ kind: Semver(word), lexeme: word, span: start_span })
      } else if is_version_xy(word) {
        tokens.push({ kind: VersionNum(word), lexeme: word, span: start_span })
      } else if is_nat_lexeme(word) {
        tokens.push({ kind: Nat(word), lexeme: word, span: start_span })
      } else {
        diags.push({
          severity: "error",
          code: "E_LEX_INVALID_NUMBER",
          message: "invalid numeric or version token '\{word}'",
          span: start_span,
          block_id: "",
          hint: "Expected a natural number, YYYY-MM-DD date, MAJOR.MINOR version, or semver.",
        })
      }
    } else if is_ascii_alpha(c0) {
      if is_range_lexeme(word) {
        tokens.push({ kind: Range(word), lexeme: word, span: start_span })
      } else if is_ext_lexeme(word) {
        tokens.push({ kind: Ext(word), lexeme: word, span: start_span })
      } else if is_valid_id(word) {
        tokens.push({ kind: Word(word), lexeme: word, span: start_span })
      } else {
        diags.push({
          severity: "error",
          code: "E_LEX_INVALID_ID",
          message: "invalid identifier token '\{word}'",
          span: start_span,
          block_id: "",
          hint: "Identifiers must match [A-Za-z][A-Za-z0-9_.-]*.",
        })
      }
    } else {
      diags.push({
        severity: "error",
        code: "E_LEX_UNEXPECTED_TOKEN",
        message: "unexpected token '\{word}'",
        span: start_span,
        block_id: "",
        hint: "Check MARS 1.0 grammar syntax.",
      })
    }
  }

  tokens.push({ kind: Eof, lexeme: "", span: Span::new(file, line, col) })
  (tokens, diags)
}
