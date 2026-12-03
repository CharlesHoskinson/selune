///| V032-H-039: Proof-mirror auto-registration, strict MoonBit function-body
/// lexical parser, and length-prefixed token-stream normalizer (`WD-DRIFT-001`).

///|
#derive(Eq, Debug)
pub(all) struct BodyTokenDigest {
  ok : Bool
  error_kind : String
  error_detail : String
  token_count : Int
  canonical_tokens : String
  sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct ProofMirrorBinding {
  proof_path : String
  proof_symbol : String
  prod_path : String
  prod_symbol : String
  alpha_params : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ProofScopeFile {
  path : String
  content : String
  pkg_moon_pkg : String
}

///|
#derive(Eq, Debug)
pub(all) struct DiscoveredProofScope {
  path : String
  scope_kind : String
  has_declaration : Bool
  file_mirrors : Array[(String, String)]
  fn_mirrors : Array[ProofMirrorBinding]
  declaration_errors : Array[String]
}

///|
priv struct MbtToken {
  kind : String
  lexeme : String
  line : Int
}

///|
fn is_mbt_ident_start(b : Byte) -> Bool {
  is_ascii_alpha(b) || b == b'_'
}

///|
fn is_mbt_ident_cont(b : Byte) -> Bool {
  is_ascii_alpha(b) || is_ascii_digit(b) || b == b'_'
}

///|
fn is_hex_digit_byte(b : Byte) -> Bool {
  (b >= b'0' && b <= b'9') ||
  (b >= b'a' && b <= b'f') ||
  (b >= b'A' && b <= b'F')
}

///|
fn is_mbt_two_char_op(a : Byte, b : Byte) -> Bool {
  (a == b'=' && b == b'=') ||
  (a == b'!' && b == b'=') ||
  (a == b'<' && b == b'=') ||
  (a == b'>' && b == b'=') ||
  (a == b'&' && b == b'&') ||
  (a == b'|' && b == b'|') ||
  (a == b'<' && b == b'<') ||
  (a == b'>' && b == b'>') ||
  (a == b'=' && b == b'>') ||
  (a == b'-' && b == b'>') ||
  (a == b':' && b == b':') ||
  (a == b'.' && b == b'.') ||
  (a == b'+' && b == b'=') ||
  (a == b'-' && b == b'=') ||
  (a == b'*' && b == b'=') ||
  (a == b'/' && b == b'=') ||
  (a == b'%' && b == b'=') ||
  (a == b'|' && b == b'>')
}

///|
fn is_mbt_single_op(b : Byte) -> Bool {
  b == b'{' ||
  b == b'}' ||
  b == b'(' ||
  b == b')' ||
  b == b'[' ||
  b == b']' ||
  b == b',' ||
  b == b';' ||
  b == b':' ||
  b == b'.' ||
  b == b'+' ||
  b == b'-' ||
  b == b'*' ||
  b == b'/' ||
  b == b'%' ||
  b == b'<' ||
  b == b'>' ||
  b == b'=' ||
  b == b'!' ||
  b == b'&' ||
  b == b'|' ||
  b == b'^' ||
  b == b'~' ||
  b == b'?' ||
  b == b'@' ||
  b == b'#'
}

///| Lex MoonBit source into ordered syntax tokens, stripping all comments and
/// source positions while preserving literals, operators, and identifiers.
/// Returns `Err(reason)` on unterminated strings, chars, block comments, or
/// invalid control bytes.
fn lex_mbt_tokens(src : String) -> Result[Array[MbtToken], String] {
  let raw = to_fixed_bytes(src)
  let len = raw.length()
  let out : Array[MbtToken] = []
  let mut i = 0
  let mut line = 1
  while i < len {
    let b = raw[i]
    if b == b'\n' {
      line = line + 1
      i = i + 1
      continue
    }
    if b == b' ' || b == b'\t' || b == b'\r' {
      i = i + 1
      continue
    }
    // Line comments (`//` and `///`)
    if b == b'/' && i + 1 < len && raw[i + 1] == b'/' {
      i = i + 2
      while i < len && raw[i] != b'\n' {
        i = i + 1
      }
      continue
    }
    // Block comments (`/* ... */`, supporting nesting)
    if b == b'/' && i + 1 < len && raw[i + 1] == b'*' {
      let start_line = line
      let mut depth = 1
      i = i + 2
      while i < len && depth > 0 {
        if raw[i] == b'\n' {
          line = line + 1
          i = i + 1
        } else if raw[i] == b'/' && i + 1 < len && raw[i + 1] == b'*' {
          depth = depth + 1
          i = i + 2
        } else if raw[i] == b'*' && i + 1 < len && raw[i + 1] == b'/' {
          depth = depth - 1
          i = i + 2
        } else {
          i = i + 1
        }
      }
      if depth != 0 {
        return Err(
          "unterminated block comment starting at line " +
          start_line.to_string(),
        )
      }
      continue
    }
    // Multiline MoonBit string literal lines (`#|...` or `$|...`)
    if (b == b'#' || b == b'$') && i + 1 < len && raw[i + 1] == b'|' {
      let start = i
      while i < len && raw[i] != b'\n' {
        i = i + 1
      }
      out.push({ kind: "LIT", lexeme: slice_ascii(src, start, i), line })
      continue
    }
    // Byte string / byte char literal (`b"..."` or `b'...'`)
    if b == b'b' && i + 1 < len && (raw[i + 1] == b'"' || raw[i + 1] == b'\'') {
      let quote = raw[i + 1]
      let start = i
      let start_line = line
      i = i + 2
      let mut escaped = false
      let mut closed = false
      while i < len {
        let c = raw[i]
        if c == b'\n' {
          return Err(
            "unterminated byte literal at line " + start_line.to_string(),
          )
        }
        if escaped {
          escaped = false
        } else if c == b'\\' {
          escaped = true
        } else if c == quote {
          i = i + 1
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        return Err(
          "unterminated byte literal at line " + start_line.to_string(),
        )
      }
      out.push({ kind: "LIT", lexeme: slice_ascii(src, start, i), line })
      continue
    }
    // Double-quoted string literal
    if b == b'"' {
      let start = i
      let start_line = line
      i = i + 1
      let mut escaped = false
      let mut closed = false
      while i < len {
        let c = raw[i]
        if c == b'\n' {
          return Err(
            "unterminated string literal at line " + start_line.to_string(),
          )
        }
        if escaped {
          escaped = false
        } else if c == b'\\' {
          escaped = true
        } else if c == b'"' {
          i = i + 1
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        return Err(
          "unterminated string literal at line " + start_line.to_string(),
        )
      }
      out.push({ kind: "LIT", lexeme: slice_ascii(src, start, i), line })
      continue
    }
    // Char literal `'a'` or `'\n'`
    if b == b'\'' {
      let start = i
      let start_line = line
      i = i + 1
      let mut escaped = false
      let mut closed = false
      while i < len {
        let c = raw[i]
        if c == b'\n' {
          return Err(
            "unterminated char literal at line " + start_line.to_string(),
          )
        }
        if escaped {
          escaped = false
        } else if c == b'\\' {
          escaped = true
        } else if c == b'\'' {
          i = i + 1
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        return Err(
          "unterminated char literal at line " + start_line.to_string(),
        )
      }
      out.push({ kind: "LIT", lexeme: slice_ascii(src, start, i), line })
      continue
    }
    // Numeric literal (decimal, hex, binary, octal, floats, integer suffixes U/L/UL/N)
    if is_ascii_digit(b) {
      let start = i
      if b == b'0' &&
        i + 1 < len &&
        (raw[i + 1] == b'x' || raw[i + 1] == b'X') {
        i = i + 2
        let mut digits = 0
        while i < len && (is_hex_digit_byte(raw[i]) || raw[i] == b'_') {
          if is_hex_digit_byte(raw[i]) {
            digits = digits + 1
          }
          i = i + 1
        }
        if digits == 0 {
          return Err("malformed hex literal at line " + line.to_string())
        }
      } else if b == b'0' &&
        i + 1 < len &&
        (raw[i + 1] == b'b' || raw[i + 1] == b'B') {
        i = i + 2
        let mut digits = 0
        while i < len &&
              (raw[i] == b'0' || raw[i] == b'1' || raw[i] == b'_') {
          if raw[i] != b'_' {
            digits = digits + 1
          }
          i = i + 1
        }
        if digits == 0 {
          return Err("malformed binary literal at line " + line.to_string())
        }
      } else {
        while i < len && (is_ascii_digit(raw[i]) || raw[i] == b'_') {
          i = i + 1
        }
        if i + 1 < len && raw[i] == b'.' && is_ascii_digit(raw[i + 1]) {
          i = i + 1
          while i < len && (is_ascii_digit(raw[i]) || raw[i] == b'_') {
            i = i + 1
          }
        }
      }
      // Optional integer type suffix (`U`, `L`, `UL`, `N`)
      while i < len &&
            (raw[i] == b'U' || raw[i] == b'L' || raw[i] == b'N') {
        i = i + 1
      }
      out.push({ kind: "LIT", lexeme: slice_ascii(src, start, i), line })
      continue
    }
    // Identifiers & keywords
    if is_mbt_ident_start(b) {
      let start = i
      while i < len && is_mbt_ident_cont(raw[i]) {
        i = i + 1
      }
      let lex = slice_ascii(src, start, i)
      let kind = if lex == "true" || lex == "false" { "LIT" } else { "ID" }
      out.push({ kind, lexeme: lex, line })
      continue
    }
    // 3-char operators (`..=`, `..<`)
    if b == b'.' &&
      i + 2 < len &&
      raw[i + 1] == b'.' &&
      (raw[i + 2] == b'=' || raw[i + 2] == b'<') {
      out.push({ kind: "OP", lexeme: slice_ascii(src, i, i + 3), line })
      i = i + 3
      continue
    }
    // 2-char operators
    if i + 1 < len && is_mbt_two_char_op(b, raw[i + 1]) {
      out.push({ kind: "OP", lexeme: slice_ascii(src, i, i + 2), line })
      i = i + 2
      continue
    }
    // Single-char operators & delimiters
    if is_mbt_single_op(b) {
      out.push({ kind: "OP", lexeme: slice_ascii(src, i, i + 1), line })
      i = i + 1
      continue
    }
    return Err(
      "unexpected token byte 0x" +
      format_hex_u32(b.to_uint()) +
      " at line " +
      line.to_string(),
    )
  }
  Ok(out)
}

///| Verify balanced `{}`, `()`, `[]` across a token slice.
fn verify_balanced_delimiters(
  tokens : Array[MbtToken],
  start : Int,
  end : Int,
) -> Result[Unit, String] {
  let stack : Array[String] = []
  for i = start; i < end; i = i + 1 {
    let tok = tokens[i]
    if tok.kind != "OP" {
      continue
    }
    if tok.lexeme == "{" || tok.lexeme == "(" || tok.lexeme == "[" {
      stack.push(tok.lexeme)
    } else if tok.lexeme == "}" || tok.lexeme == ")" || tok.lexeme == "]" {
      if stack.length() == 0 {
        return Err(
          "unmatched closing '" +
          tok.lexeme +
          "' at line " +
          tok.line.to_string(),
        )
      }
      let top = stack.pop().unwrap()
      let ok = (top == "{" && tok.lexeme == "}") ||
        (top == "(" && tok.lexeme == ")") ||
        (top == "[" && tok.lexeme == "]")
      if !ok {
        return Err(
          "mismatched delimiter '" +
          top +
          "' closed by '" +
          tok.lexeme +
          "' at line " +
          tok.line.to_string(),
        )
      }
    }
  }
  if stack.length() > 0 {
    return Err("unclosed delimiter '" + stack[stack.length() - 1] + "'")
  }
  Ok(())
}

///| Extract ordered parameter binder identifiers from a MoonBit parameter token slice
/// `(p0 : T0, p1 : T1, ...)`.
fn extract_param_binders(
  tokens : Array[MbtToken],
  lparen_idx : Int,
  rparen_idx : Int,
) -> Array[String] {
  let params : Array[String] = []
  let mut depth = 0
  let mut expect_name = true
  for i = lparen_idx + 1; i < rparen_idx; i = i + 1 {
    let tok = tokens[i]
    if tok.kind == "OP" &&
      (tok.lexeme == "(" || tok.lexeme == "[" || tok.lexeme == "{") {
      depth = depth + 1
    } else if tok.kind == "OP" &&
      (tok.lexeme == ")" || tok.lexeme == "]" || tok.lexeme == "}") {
      if depth > 0 {
        depth = depth - 1
      }
    } else if depth == 0 && tok.kind == "OP" && tok.lexeme == "," {
      expect_name = true
    } else if depth == 0 && expect_name && tok.kind == "ID" {
      if tok.lexeme != "mut" && tok.lexeme != "self" {
        params.push(tok.lexeme)
        expect_name = false
      } else if tok.lexeme == "self" {
        params.push("self")
        expect_name = false
      }
    }
  }
  params
}

///|
priv struct PendingLetFrame {
  names : Array[String]
  mut active : Bool
  mut depth : Int
  mut saw_eq : Bool
}

///| Return true when `tok` is a MoonBit binary operator token (`R2B-N2`).
fn is_mbt_binary_op_token(tok : MbtToken) -> Bool {
  tok.kind == "OP" &&
  (
    tok.lexeme == "+" ||
    tok.lexeme == "-" ||
    tok.lexeme == "*" ||
    tok.lexeme == "/" ||
    tok.lexeme == "%" ||
    tok.lexeme == "==" ||
    tok.lexeme == "!=" ||
    tok.lexeme == "<" ||
    tok.lexeme == ">" ||
    tok.lexeme == "<=" ||
    tok.lexeme == ">=" ||
    tok.lexeme == "&&" ||
    tok.lexeme == "||" ||
    tok.lexeme == "&" ||
    tok.lexeme == "|" ||
    tok.lexeme == "^" ||
    tok.lexeme == "<<" ||
    tok.lexeme == ">>" ||
    tok.lexeme == "|>" ||
    tok.lexeme == ".."
  )
}

///| Return true when `prev_tok` at the end of a line forces expression
/// continuation onto the next line (so a newline after `prev_tok` is NOT
/// a statement end) (`R2B-N2`).
fn mbt_prev_token_continues_expr(tok : MbtToken) -> Bool {
  if is_mbt_binary_op_token(tok) {
    return true
  }
  if tok.kind == "OP" {
    return tok.lexeme == "=" ||
      tok.lexeme == "," ||
      tok.lexeme == "." ||
      tok.lexeme == "::" ||
      tok.lexeme == ":" ||
      tok.lexeme == "->" ||
      tok.lexeme == "=>" ||
      tok.lexeme == "+=" ||
      tok.lexeme == "-=" ||
      tok.lexeme == "*=" ||
      tok.lexeme == "/=" ||
      tok.lexeme == "%=" ||
      tok.lexeme == "!" ||
      tok.lexeme == "~"
  }
  if tok.kind == "ID" {
    return tok.lexeme == "if" ||
      tok.lexeme == "else" ||
      tok.lexeme == "match" ||
      tok.lexeme == "while" ||
      tok.lexeme == "for" ||
      tok.lexeme == "in" ||
      tok.lexeme == "as" ||
      tok.lexeme == "is" ||
      tok.lexeme == "return" ||
      tok.lexeme == "raise"
  }
  false
}

///| Return true when `next_tok` at the start of a new line continues the
/// previous expression rather than beginning a new statement (`R2B-N2`).
fn mbt_next_token_continues_expr(tok : MbtToken) -> Bool {
  if is_mbt_binary_op_token(tok) {
    return true
  }
  if tok.kind == "OP" {
    return tok.lexeme == "." || tok.lexeme == "::" || tok.lexeme == "?"
  }
  if tok.kind == "ID" {
    return tok.lexeme == "else" ||
      tok.lexeme == "as" ||
      tok.lexeme == "is" ||
      tok.lexeme == "catch"
  }
  false
}

///| Find matching `}` index for `{` at `open_idx`, or `-1` if unbalanced.
fn find_matching_brace(
  tokens : Array[MbtToken],
  open_idx : Int,
  limit : Int,
) -> Int {
  let mut depth = 1
  let mut p = open_idx + 1
  while p < limit && depth > 0 {
    if tokens[p].kind == "OP" && tokens[p].lexeme == "{" {
      depth = depth + 1
    } else if tokens[p].kind == "OP" && tokens[p].lexeme == "}" {
      depth = depth - 1
      if depth == 0 {
        return p
      }
    }
    p = p + 1
  }
  -1
}

///| Return true when the `{` at `brace_idx` belongs to a `fn(...) [-> T] { ... }`
/// closure expression inside a `for` header rather than the `for` loop body (`R2B-N2`).
fn is_fn_closure_brace(
  tokens : Array[MbtToken],
  brace_idx : Int,
  min_idx : Int,
) -> Bool {
  let mut p = brace_idx - 1
  if p <= min_idx {
    return false
  }
  // If there is a return-type annotation `-> Type` before `{`, walk back to `->`
  if !(tokens[p].kind == "OP" && tokens[p].lexeme == ")") {
    let mut bd = 0
    let mut pd = 0
    let mut found_arrow = false
    while p > min_idx {
      if tokens[p].kind == "OP" && tokens[p].lexeme == "]" {
        bd = bd + 1
      } else if tokens[p].kind == "OP" && tokens[p].lexeme == "[" {
        if bd > 0 {
          bd = bd - 1
        }
      } else if tokens[p].kind == "OP" && tokens[p].lexeme == ")" {
        pd = pd + 1
      } else if tokens[p].kind == "OP" && tokens[p].lexeme == "(" {
        if pd > 0 {
          pd = pd - 1
        }
      } else if bd == 0 && pd == 0 {
        if tokens[p].kind == "OP" && tokens[p].lexeme == "->" {
          found_arrow = true
          p = p - 1
          break
        }
        if tokens[p].kind == "OP" &&
          (
            tokens[p].lexeme == ";" ||
            tokens[p].lexeme == "=" ||
            tokens[p].lexeme == "{" ||
            tokens[p].lexeme == "}"
          ) {
          return false
        }
      }
      p = p - 1
    }
    if !found_arrow || p <= min_idx {
      return false
    }
  }
  if !(tokens[p].kind == "OP" && tokens[p].lexeme == ")") {
    return false
  }
  // Match backwards to opening `(`
  let mut pd = 1
  p = p - 1
  while p > min_idx && pd > 0 {
    if tokens[p].kind == "OP" && tokens[p].lexeme == ")" {
      pd = pd + 1
    } else if tokens[p].kind == "OP" && tokens[p].lexeme == "(" {
      pd = pd - 1
      if pd == 0 {
        break
      }
    }
    p = p - 1
  }
  pd == 0 &&
  p - 1 > min_idx &&
  tokens[p - 1].kind == "ID" &&
  tokens[p - 1].lexeme == "fn"
}

///| Locate the exact token index of the loop-body `{` for a `for` keyword at
/// `for_idx`, skipping closures, struct literals, and block expressions inside
/// the `for` header (`R2B-N2`). Returns `-1` if no loop body brace is found.
fn find_for_loop_body_brace(
  tokens : Array[MbtToken],
  for_idx : Int,
  b_end : Int,
) -> Int {
  let mut paren_d = 0
  let mut brack_d = 0
  let mut saw_in = false
  let mut semi_count = 0
  let mut p = for_idx + 1
  while p < b_end {
    let t = tokens[p]
    if t.kind == "OP" && t.lexeme == "(" {
      paren_d = paren_d + 1
      p = p + 1
    } else if t.kind == "OP" && t.lexeme == ")" {
      if paren_d > 0 {
        paren_d = paren_d - 1
      }
      p = p + 1
    } else if t.kind == "OP" && t.lexeme == "[" {
      brack_d = brack_d + 1
      p = p + 1
    } else if t.kind == "OP" && t.lexeme == "]" {
      if brack_d > 0 {
        brack_d = brack_d - 1
      }
      p = p + 1
    } else if paren_d == 0 && brack_d == 0 && t.kind == "ID" && t.lexeme == "in" {
      saw_in = true
      p = p + 1
    } else if paren_d == 0 && brack_d == 0 && t.kind == "OP" && t.lexeme == ";" {
      semi_count = semi_count + 1
      p = p + 1
    } else if t.kind == "OP" && t.lexeme == "{" {
      let close_idx = find_matching_brace(tokens, p, b_end)
      if close_idx < 0 {
        return -1
      }
      if paren_d > 0 || brack_d > 0 {
        // Brace inside `(...)` or `[...]` in the header (e.g. `xs.map(fn(k) { ... })`)
        p = close_idx + 1
        continue
      }
      if is_fn_closure_brace(tokens, p, for_idx) {
        // Bare `fn(...) { ... }` closure in header
        p = close_idx + 1
        continue
      }
      if p == for_idx + 1 {
        // Bare `for { ... }` infinite loop: `{` immediately after `for` is always the body
        return p
      }
      if !saw_in && semi_count == 1 {
        // C-style `for init; cond; step`: still between 1st and 2nd `;`, so this `{ ... }`
        // is a block/struct expression inside the condition clause, never the loop body.
        p = close_idx + 1
        continue
      }
      if close_idx + 1 < b_end {
        let nt = tokens[close_idx + 1]
        let same_line = nt.line == tokens[close_idx].line
        if same_line {
          if !saw_in && semi_count == 0 && nt.kind == "OP" && nt.lexeme == ";" {
            // Clause-1 block/struct literal in C-style `for i = { 0 }; cond; step { ... }`
            // (`for ... in` headers never have `;`, and after 2nd `;` `;` ends the body!)
            p = close_idx + 1
            continue
          }
          if (
              nt.kind == "OP" &&
              (
                nt.lexeme == "," ||
                nt.lexeme == "." ||
                nt.lexeme == "(" ||
                nt.lexeme == "[" ||
                nt.lexeme == "{" ||
                nt.lexeme == "|>"
              )
            ) ||
            is_mbt_binary_op_token(nt) {
            // Same-line continuation of a header expression (block/struct literal before body)
            p = close_idx + 1
            continue
          }
        }
      }
      return p
    } else {
      p = p + 1
    }
  }
  -1
}

///| Collect `for`-loop binder names and mark their token indices in
/// `binder_indices` for both `for x, y in expr` and C-style
/// `for i = init, j = init; cond; step` headers (`R2B-N2`).
/// Returns `(names, cstyle_first_semi_idx)` where `cstyle_first_semi_idx > 0`
/// only for C-style `for` headers that have a `;` separating init from cond/step.
fn collect_for_binders(
  tokens : Array[MbtToken],
  for_idx : Int,
  body_brace_idx : Int,
  binder_indices : Map[Int, Bool],
) -> (Array[String], Int) {
  let names : Array[String] = []
  let limit = if body_brace_idx > for_idx { body_brace_idx } else { for_idx }
  // First check whether this is a `for ... in ...` header at depth 0
  let mut in_idx = -1
  let mut pd = 0
  let mut bd = 0
  let mut cd = 0
  let mut p = for_idx + 1
  while p < limit {
    let t = tokens[p]
    if t.kind == "OP" && t.lexeme == "(" {
      pd = pd + 1
    } else if t.kind == "OP" && t.lexeme == ")" && pd > 0 {
      pd = pd - 1
    } else if t.kind == "OP" && t.lexeme == "[" {
      bd = bd + 1
    } else if t.kind == "OP" && t.lexeme == "]" && bd > 0 {
      bd = bd - 1
    } else if t.kind == "OP" && t.lexeme == "{" {
      cd = cd + 1
    } else if t.kind == "OP" && t.lexeme == "}" && cd > 0 {
      cd = cd - 1
    } else if pd == 0 && bd == 0 && cd == 0 {
      if t.kind == "ID" && t.lexeme == "in" {
        in_idx = p
        break
      }
      if t.kind == "OP" && (t.lexeme == "=" || t.lexeme == ";") {
        break
      }
    }
    p = p + 1
  }
  if in_idx > for_idx {
    let mut k = for_idx + 1
    while k < in_idx {
      if tokens[k].kind == "ID" && tokens[k].lexeme != "mut" {
        binder_indices[k] = true
        names.push(tokens[k].lexeme)
      }
      k = k + 1
    }
    return (names, -1)
  }
  // C-style `for i = e1, j = e2; ...`: collect identifier(s) at depth 0 before `=` in clause 1
  let mut k = for_idx + 1
  let mut expect_binder = true
  let mut first_semi = -1
  pd = 0
  bd = 0
  cd = 0
  while k < limit {
    let t = tokens[k]
    if t.kind == "OP" && t.lexeme == "(" {
      pd = pd + 1
    } else if t.kind == "OP" && t.lexeme == ")" && pd > 0 {
      pd = pd - 1
    } else if t.kind == "OP" && t.lexeme == "[" {
      bd = bd + 1
    } else if t.kind == "OP" && t.lexeme == "]" && bd > 0 {
      bd = bd - 1
    } else if t.kind == "OP" && t.lexeme == "{" {
      cd = cd + 1
    } else if t.kind == "OP" && t.lexeme == "}" && cd > 0 {
      cd = cd - 1
    } else if pd == 0 && bd == 0 && cd == 0 {
      if t.kind == "OP" && t.lexeme == ";" {
        first_semi = k
        break
      }
      if t.kind == "OP" && t.lexeme == "," {
        expect_binder = true
      } else if t.kind == "OP" && t.lexeme == "=" {
        expect_binder = false
      } else if expect_binder && t.kind == "ID" && t.lexeme != "mut" {
        binder_indices[k] = true
        names.push(tokens[k].lexeme)
        expect_binder = false
      }
    }
    k = k + 1
  }
  (names, first_semi)
}

///| Canonicalize a parsed function body into a length-prefixed ordered token stream
/// and compute its SHA-256 digest.
/// - Strips all comments and source positions.
/// - Preserves literals, operators, and identifiers (`alpha_rename_params=false` keeps
///   every identifier verbatim; `alpha_rename_params=true` maps declared parameter
///   binders positionally to `$P0`, `$P1`, ...).
/// - Rejects parse failures (unterminated literals/comments, unbalanced delimiters,
///   missing body) and ambiguous/duplicate top-level symbol definitions.
pub fn normalize_mbt_fn_body_digest(
  src : String,
  fn_name : String,
  alpha_rename_params : Bool,
) -> BodyTokenDigest {
  let empty_err = fn(kind : String, detail : String) -> BodyTokenDigest {
    {
      ok: false,
      error_kind: kind,
      error_detail: detail,
      token_count: 0,
      canonical_tokens: "",
      sha256: "",
    }
  }
  if trim_ascii(fn_name) == "" {
    return empty_err("missing-symbol", "empty function symbol name")
  }
  let tokens = match lex_mbt_tokens(src) {
    Err(e) => return empty_err("parse-error", e)
    Ok(ts) => ts
  }
  match verify_balanced_delimiters(tokens, 0, tokens.length()) {
    Err(e) => return empty_err("parse-error", e)
    Ok(_) => ()
  }

  // Locate ALL top-level definitions of `fn <fn_name>` (or `fn <Type>::<fn_name>`)
  // so duplicate/ambiguous symbols are deterministically rejected.
  let matches : Array[(Int, Int, Array[String])] = []
  let mut depth = 0
  let mut i = 0
  let n = tokens.length()
  while i < n {
    let tok = tokens[i]
    if tok.kind == "OP" && tok.lexeme == "{" {
      depth = depth + 1
      i = i + 1
      continue
    }
    if tok.kind == "OP" && tok.lexeme == "}" {
      if depth > 0 {
        depth = depth - 1
      }
      i = i + 1
      continue
    }
    if depth == 0 && tok.kind == "ID" && tok.lexeme == "fn" {
      // Advance over optional generic bracket `[T]` before name (MoonBit `fn[T] name(...)`)
      let mut p = i + 1
      if p < n && tokens[p].kind == "OP" && tokens[p].lexeme == "[" {
        let mut bd = 1
        p = p + 1
        while p < n && bd > 0 {
          if tokens[p].kind == "OP" && tokens[p].lexeme == "[" {
            bd = bd + 1
          } else if tokens[p].kind == "OP" && tokens[p].lexeme == "]" {
            bd = bd - 1
          }
          p = p + 1
        }
      }
      // Build declared function name (supports `name` or `Type::name`)
      if p < n && tokens[p].kind == "ID" {
        let mut decl_name = tokens[p].lexeme
        p = p + 1
        while p + 1 < n &&
              tokens[p].kind == "OP" &&
              tokens[p].lexeme == "::" &&
              tokens[p + 1].kind == "ID" {
          decl_name = decl_name + "::" + tokens[p + 1].lexeme
          p = p + 2
        }
        // Check optional post-name generic `[T]`
        if p < n && tokens[p].kind == "OP" && tokens[p].lexeme == "[" {
          let mut bd = 1
          p = p + 1
          while p < n && bd > 0 {
            if tokens[p].kind == "OP" && tokens[p].lexeme == "[" {
              bd = bd + 1
            } else if tokens[p].kind == "OP" && tokens[p].lexeme == "]" {
              bd = bd - 1
            }
            p = p + 1
          }
        }
        if decl_name == fn_name &&
          p < n &&
          tokens[p].kind == "OP" &&
          tokens[p].lexeme == "(" {
          let lp = p
          let mut pd = 1
          p = p + 1
          while p < n && pd > 0 {
            if tokens[p].kind == "OP" && tokens[p].lexeme == "(" {
              pd = pd + 1
            } else if tokens[p].kind == "OP" && tokens[p].lexeme == ")" {
              pd = pd - 1
            }
            p = p + 1
          }
          if pd != 0 {
            return empty_err(
              "parse-error",
              "unclosed parameter list for " + fn_name,
            )
          }
          let rp = p - 1
          let params = extract_param_binders(tokens, lp, rp)
          // Scan return type and optional `where { ... }` contract block until impl `{`
          let mut body_open = -1
          while p < n {
            if tokens[p].kind == "ID" && tokens[p].lexeme == "where" {
              p = p + 1
              if p >= n || tokens[p].kind != "OP" || tokens[p].lexeme != "{" {
                return empty_err(
                  "parse-error",
                  "malformed where contract block on " + fn_name,
                )
              }
              let mut wd = 1
              p = p + 1
              while p < n && wd > 0 {
                if tokens[p].kind == "OP" && tokens[p].lexeme == "{" {
                  wd = wd + 1
                } else if tokens[p].kind == "OP" && tokens[p].lexeme == "}" {
                  wd = wd - 1
                }
                p = p + 1
              }
              if wd != 0 {
                return empty_err(
                  "parse-error",
                  "unclosed where contract block on " + fn_name,
                )
              }
              continue
            }
            if tokens[p].kind == "OP" && tokens[p].lexeme == "{" {
              body_open = p
              break
            }
            // Reject signature-only / extern declaration without body
            if tokens[p].kind == "OP" && tokens[p].lexeme == "=" {
              return empty_err(
                "parse-error",
                "symbol " + fn_name + " has no MoonBit block body",
              )
            }
            p = p + 1
          }
          if body_open < 0 {
            return empty_err(
              "parse-error",
              "missing implementation body for " + fn_name,
            )
          }
          let mut bd = 1
          let mut q = body_open + 1
          while q < n && bd > 0 {
            if tokens[q].kind == "OP" && tokens[q].lexeme == "{" {
              bd = bd + 1
            } else if tokens[q].kind == "OP" && tokens[q].lexeme == "}" {
              bd = bd - 1
            }
            q = q + 1
          }
          if bd != 0 {
            return empty_err(
              "parse-error",
              "unclosed implementation body for " + fn_name,
            )
          }
          let body_close = q - 1
          matches.push((body_open + 1, body_close, params))
          i = q
          continue
        }
      }
    }
    i = i + 1
  }

  if matches.length() == 0 {
    return empty_err("missing-symbol", "function '" + fn_name + "' not found")
  }
  if matches.length() > 1 {
    return empty_err(
      "ambiguous-symbol",
      "function '" +
      fn_name +
      "' declared " +
      matches.length().to_string() +
      " times",
    )
  }

  let (b_start, b_end, params) = matches[0]
  let param_map : Map[String, String] = Map([])
  if alpha_rename_params {
    for idx = 0; idx < params.length(); idx = idx + 1 {
      param_map[params[idx]] = "$P" + idx.to_string()
    }
  }
  let shadow_stack : Array[Map[String, Bool]] = [Map([])]
  let is_shadowed = fn(name : String) -> Bool {
    for f = 0; f < shadow_stack.length(); f = f + 1 {
      match shadow_stack[f].get(name) {
        Some(true) => return true
        _ => ()
      }
    }
    false
  }
  let binder_indices : Map[Int, Bool] = Map([])
  // Per-block pending `let` shadow frames activate ONLY at statement end (`;`,
  // or a newline where prev token cannot continue an expression and next token
  // is not `else`, `.`, `|>`, or a binary op) (`R2B-N2`).
  let pending_let_stack : Array[PendingLetFrame] = [
    { names: [], active: false, depth: 0, saw_eq: false },
  ]
  // Pending `for` loop shadows keyed strictly to the exact loop-body `{` token index (`R2B-N2`)
  let pending_for_by_brace : Map[Int, Array[String]] = Map([])
  // C-style `for init; cond; step { body }`: activate binder shadow after clause-1 `;`
  // and pop it when the loop-body `}` closes (`R2B-N2`).
  let pending_for_after_semi : Map[Int, Array[String]] = Map([])
  let extra_shadow_pop_at_close : Map[Int, Int] = Map([])
  let mut delim_depth = 0
  let flush_pending_let = fn() {
    let cur_pl = pending_let_stack[pending_let_stack.length() - 1]
    if cur_pl.active && cur_pl.names.length() > 0 {
      let top = shadow_stack[shadow_stack.length() - 1]
      for nm in cur_pl.names {
        top[nm] = true
      }
      cur_pl.names.clear()
      cur_pl.active = false
      cur_pl.saw_eq = false
    }
  }

  let sb = StringBuilder()
  let mut count = 0
  for idx = b_start; idx < b_end; idx = idx + 1 {
    let tok = tokens[idx]
    if alpha_rename_params {
      let cur_pl = pending_let_stack[pending_let_stack.length() - 1]
      if cur_pl.active &&
        cur_pl.saw_eq &&
        delim_depth == cur_pl.depth &&
        idx > b_start {
        let prev_tok = tokens[idx - 1]
        if tok.line > prev_tok.line &&
          !mbt_prev_token_continues_expr(prev_tok) &&
          !mbt_next_token_continues_expr(tok) {
          flush_pending_let()
        }
      }
      if tok.kind == "OP" &&
        tok.lexeme == ";" &&
        cur_pl.active &&
        delim_depth == cur_pl.depth {
        flush_pending_let()
      }
      if tok.kind == "OP" && tok.lexeme == ";" {
        match pending_for_after_semi.get(idx) {
          Some(cfor_names) => {
            let cf : Map[String, Bool] = Map([])
            for nm in cfor_names {
              cf[nm] = true
            }
            shadow_stack.push(cf)
          }
          None => ()
        }
      }
      if tok.kind == "OP" && tok.lexeme == "{" {
        let frame : Map[String, Bool] = Map([])
        match pending_for_by_brace.get(idx) {
          Some(for_names) =>
            for nm in for_names {
              frame[nm] = true
            }
          None => ()
        }
        shadow_stack.push(frame)
        pending_let_stack.push({
          names: [],
          active: false,
          depth: delim_depth + 1,
          saw_eq: false,
        })
        delim_depth = delim_depth + 1
      } else if tok.kind == "OP" && tok.lexeme == "}" {
        if cur_pl.active && delim_depth == cur_pl.depth {
          flush_pending_let()
        }
        if shadow_stack.length() > 1 {
          let _ = shadow_stack.pop()
        }
        match extra_shadow_pop_at_close.get(idx) {
          Some(pops) =>
            for _k = 0; _k < pops; _k = _k + 1 {
              if shadow_stack.length() > 1 {
                let _ = shadow_stack.pop()
              }
            }
          None => ()
        }
        if pending_let_stack.length() > 1 {
          let _ = pending_let_stack.pop()
        }
        if delim_depth > 0 {
          delim_depth = delim_depth - 1
        }
      } else if tok.kind == "OP" && (tok.lexeme == "(" || tok.lexeme == "[") {
        delim_depth = delim_depth + 1
      } else if tok.kind == "OP" && (tok.lexeme == ")" || tok.lexeme == "]") {
        if delim_depth > 0 {
          delim_depth = delim_depth - 1
        }
      } else if tok.kind == "OP" &&
        tok.lexeme == "=" &&
        cur_pl.active &&
        !cur_pl.saw_eq &&
        delim_depth == cur_pl.depth {
        cur_pl.saw_eq = true
      } else if tok.kind == "ID" && tok.lexeme == "let" {
        flush_pending_let()
        let pl = pending_let_stack[pending_let_stack.length() - 1]
        let mut p = idx + 1
        if p < b_end && tokens[p].kind == "ID" && tokens[p].lexeme == "mut" {
          p = p + 1
        }
        if p < b_end && tokens[p].kind == "ID" {
          binder_indices[p] = true
          pl.names.push(tokens[p].lexeme)
          pl.active = true
          pl.depth = delim_depth
          pl.saw_eq = false
        } else if p < b_end && tokens[p].kind == "OP" && tokens[p].lexeme == "(" {
          let mut td = 1
          p = p + 1
          while p < b_end && td > 0 {
            if tokens[p].kind == "OP" && tokens[p].lexeme == "(" {
              td = td + 1
            } else if tokens[p].kind == "OP" && tokens[p].lexeme == ")" {
              td = td - 1
            } else if td == 1 && tokens[p].kind == "ID" {
              binder_indices[p] = true
              pl.names.push(tokens[p].lexeme)
            }
            p = p + 1
          }
          if pl.names.length() > 0 {
            pl.active = true
            pl.depth = delim_depth
            pl.saw_eq = false
          }
        }
      } else if tok.kind == "ID" && tok.lexeme == "for" {
        let body_brace = find_for_loop_body_brace(tokens, idx, b_end)
        if body_brace > idx {
          let (for_names, first_semi) = collect_for_binders(
            tokens,
            idx,
            body_brace,
            binder_indices,
          )
          if for_names.length() > 0 {
            if first_semi > idx && first_semi < body_brace {
              let body_close = find_matching_brace(tokens, body_brace, b_end)
              if body_close > body_brace {
                pending_for_after_semi[first_semi] = for_names
                let prev_pops = match extra_shadow_pop_at_close.get(body_close) {
                  Some(v) => v
                  None => 0
                }
                extra_shadow_pop_at_close[body_close] = prev_pops + 1
              } else {
                pending_for_by_brace[body_brace] = for_names
              }
            } else {
              pending_for_by_brace[body_brace] = for_names
            }
          }
        }
      }
    }

    let is_member_access = idx > b_start &&
      tokens[idx - 1].kind == "OP" &&
      (tokens[idx - 1].lexeme == "." || tokens[idx - 1].lexeme == "::")
    let is_field_or_typed_label = idx + 1 < b_end &&
      tokens[idx + 1].kind == "OP" &&
      tokens[idx + 1].lexeme == ":"
    let is_binder = match binder_indices.get(idx) {
      Some(true) => true
      _ => false
    }
    let lex = if alpha_rename_params &&
      tok.kind == "ID" &&
      !is_member_access &&
      !is_field_or_typed_label &&
      !is_binder &&
      !is_shadowed(tok.lexeme) {
      match param_map.get(tok.lexeme) {
        Some(alias_name) => alias_name
        None => tok.lexeme
      }
    } else {
      tok.lexeme
    }
    let byte_len = @utf8.encode(lex).length()
    sb.write_string(tok.kind)
    sb.write_char(':')
    sb.write_string(byte_len.to_string())
    sb.write_char(':')
    sb.write_string(lex)
    sb.write_char('\n')
    count = count + 1
  }
  let canonical = sb.to_string()
  {
    ok: true,
    error_kind: "",
    error_detail: "",
    token_count: count,
    canonical_tokens: canonical,
    sha256: sha256_utf8_hex(canonical),
  }
}

///| Strict digest equality helper: two failed or non-64-hex digests NEVER compare equal (`R1-21`).
fn body_digests_equal(a : BodyTokenDigest, b : BodyTokenDigest) -> Bool {
  a.ok &&
  b.ok &&
  is_exact_sha256_lower_hex(a.sha256) &&
  is_exact_sha256_lower_hex(b.sha256) &&
  a.sha256 == b.sha256
}

///| Strip leading comment slashes (`///|`, `///`, `//`) and whitespace from a line.
fn strip_mbt_comment_prefix(line : String) -> String {
  let mut s = trim_ascii(line)
  if s.has_prefix("///|") {
    s = trim_ascii(slice_bytes_from(s, 4))
  } else if s.has_prefix("///") {
    s = trim_ascii(slice_bytes_from(s, 3))
  } else if s.has_prefix("//") {
    s = trim_ascii(slice_bytes_from(s, 2))
  }
  s
}

///| Split ASCII string on whitespace runs into non-empty tokens.
fn split_ascii_ws_tokens(s : String) -> Array[String] {
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  let out : Array[String] = []
  let mut i = 0
  while i < len {
    while i < len && is_ascii_ws_byte(raw[i]) {
      i = i + 1
    }
    let start = i
    while i < len && !is_ascii_ws_byte(raw[i]) {
      i = i + 1
    }
    if i > start {
      out.push(slice_ascii(s, start, i))
    }
  }
  out
}

///| Split `path::symbol` into `(path, symbol)` using the first `::`.
fn split_path_symbol(spec : String) -> (String, String)? {
  let raw = to_fixed_bytes(spec)
  let len = raw.length()
  for i = 0; i + 1 < len; i = i + 1 {
    if raw[i] == b':' && raw[i + 1] == b':' {
      let lhs = trim_ascii(slice_ascii(spec, 0, i))
      let rhs = trim_ascii(slice_bytes_from(spec, i + 2))
      if lhs != "" && rhs != "" {
        return Some((lhs, rhs))
      }
      return None
    }
  }
  None
}

///| Check whether a `moon.pkg` file enables `proof_enabled = true`.
pub fn moon_pkg_is_proof_enabled(pkg_content : String) -> Bool {
  for line in split_lines(pkg_content) {
    let compact = compact_ascii_ws(line)
    if compact == "proof_enabled=true" {
      return true
    }
  }
  false
}

///| Auto-discover declared proof-mirror scopes, file-level digest pins, and
/// function-level `@mirror-of` bindings from a proof-enabled MoonBit file.
pub fn discover_proof_scope(file : ProofScopeFile) -> DiscoveredProofScope {
  let norm_path = normalize_rel_path(file.path)
  let file_mirrors : Array[(String, String)] = []
  let fn_mirrors : Array[ProofMirrorBinding] = []
  let decl_errors : Array[String] = []
  let mut scope_kind = ""
  let mut has_decl = false
  let mut saw_coord_counterpart_doc = false

  let lines = split_lines(file.content)
  for line in lines {
    let trimmed = trim_ascii(line)
    if !trimmed.has_prefix("//") {
      continue
    }
    let body = strip_mbt_comment_prefix(trimmed)
    // 1. Explicit `@proof-scope <model-only|direct-import|direct-kernel|mirror>`
    if body.has_prefix("@proof-scope") {
      let toks = split_ascii_ws_tokens(body)
      if toks.length() >= 2 {
        let k = toks[1]
        if k == "model-only" ||
          k == "direct-import" ||
          k == "direct-kernel" ||
          k == "mirror" {
          scope_kind = k
          has_decl = true
        } else {
          decl_errors.push("unknown @proof-scope value '" + k + "'")
        }
      } else {
        decl_errors.push("empty @proof-scope directive")
      }
    }
    // 2. Explicit `@mirror-of <prod_path>::<prod_fn> [as <proof_fn>] [alpha-params]`
    if body.has_prefix("@mirror-of") {
      let toks = split_ascii_ws_tokens(body)
      if toks.length() >= 2 {
        match split_path_symbol(toks[1]) {
          Some((prod_p, prod_sym)) => {
            let mut proof_sym = prod_sym
            let mut alpha = false
            let mut idx = 2
            while idx < toks.length() {
              if toks[idx] == "as" && idx + 1 < toks.length() {
                proof_sym = toks[idx + 1]
                idx = idx + 2
              } else if toks[idx] == "alpha-params" ||
                toks[idx] == "mode=alpha-params" {
                alpha = true
                idx = idx + 1
              } else {
                idx = idx + 1
              }
            }
            fn_mirrors.push({
              proof_path: norm_path,
              proof_symbol: proof_sym,
              prod_path: normalize_rel_path(prod_p),
              prod_symbol: prod_sym,
              alpha_params: alpha,
            })
            if scope_kind == "" {
              scope_kind = "mirror"
            }
            has_decl = true
          }
          None =>
            decl_errors.push(
              "malformed @mirror-of target '" +
              toks[1] +
              "' (expected <prod_path>::<symbol>)",
            )
        }
      } else {
        decl_errors.push("empty @mirror-of directive")
      }
    }
    // 3. Existing `MIRROR_SOURCE_SHA256 <prod_path> <64-hex>` header marker
    if body.has_prefix("MIRROR_SOURCE_SHA256") {
      let toks = split_ascii_ws_tokens(body)
      if toks.length() >= 3 {
        let prod_p = normalize_rel_path(toks[1])
        let expected_sha = toks[2]
        file_mirrors.push((prod_p, expected_sha))
        if scope_kind == "" {
          scope_kind = "mirror"
        }
        has_decl = true
      } else {
        decl_errors.push(
          "malformed MIRROR_SOURCE_SHA256 directive (expected <prod_path> <64-hex-sha256>)",
        )
      }
    }
    // 4. Existing shipped scope boundary declarations in standalone proof files
    if body.contains("SCOPE & PROOF BOUNDARY") ||
      body.contains("PACKAGE TAXONOMY & SCOPE BOUNDARY") {
      if scope_kind == "" {
        scope_kind = "model-only"
      }
      has_decl = true
    }
    if body.contains(
        "libs/crypto_execution/coordinator.mbt::advance_monotonic_counter_checked",
      ) {
      saw_coord_counterpart_doc = true
    }
  }

  // Bind existing coordinator ticket-fence guard automatically via AST/token parity
  if saw_coord_counterpart_doc && norm_path == "proofs/crypto/crypto_kernels.mbt" {
    let mut already = false
    for m in fn_mirrors {
      if m.prod_path == "libs/crypto_execution/coordinator.mbt" &&
        m.prod_symbol == "advance_monotonic_counter_checked" {
        already = true
      }
    }
    if !already {
      fn_mirrors.push({
        proof_path: norm_path,
        proof_symbol: "advance_ticket_fence",
        prod_path: "libs/crypto_execution/coordinator.mbt",
        prod_symbol: "advance_monotonic_counter_checked",
        alpha_params: true,
      })
    }
  }

  // 5. Direct-import delegation (`proofs/*/moon.pkg` importing a `/kernels` pkg)
  //    or in-place `libs/*/kernels` / `proof_enabled = true` direct kernel package.
  let pkg_enabled = moon_pkg_is_proof_enabled(file.pkg_moon_pkg)
  if !has_decl && pkg_enabled {
    if norm_path.has_prefix("proofs/") &&
      file.pkg_moon_pkg.contains("/kernels\"") {
      scope_kind = "direct-import"
      has_decl = true
    } else if norm_path.has_prefix("libs/") {
      scope_kind = "direct-kernel"
      has_decl = true
    }
  }

  {
    path: norm_path,
    scope_kind,
    has_declaration: has_decl,
    file_mirrors,
    fn_mirrors,
    declaration_errors: decl_errors,
  }
}

///| Evaluate V032-H-039 proof-mirror auto-registration across discovered proof files
/// and their production source files.
/// Emits HIGH `WD-DRIFT-001` on:
/// - Missing or malformed proof-scope declaration in any proof-enabled module (`proofs/*`, `libs/*/kernels`)
/// - Missing/unresolved production file or symbol in any `@mirror-of` binding
/// - Lex/parse errors or duplicate/ambiguous symbols in source or mirror
/// - Semantic body-token digest mismatch between source and mirror functions
pub fn check_proof_mirror_auto_registration(
  proof_files : Array[ProofScopeFile],
  prod_sources : Map[String, String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  for pf in proof_files {
    let disc = discover_proof_scope(pf)
    for derr in disc.declaration_errors {
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title: "Malformed proof-mirror or proof-scope declaration",
        evidence: disc.path + ": " + derr,
        remediation: "Fix the `@mirror-of` or `@proof-scope` directive syntax in " +
        disc.path +
        ".",
      })
    }
    if !disc.has_declaration {
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title: "Proof-enabled module lacks declared proof-mirror or model-only scope",
        evidence: disc.path +
        ": missing @mirror-of, @proof-scope, MIRROR_SOURCE_SHA256, or proof_enabled direct-kernel declaration",
        remediation: "Add `/// @mirror-of <prod_path>::<symbol>`, `/// @proof-scope model-only`, or move pure kernels into a directly imported `proof_enabled = true` package.",
      })
      continue
    }
    // Validate EVERY discovered file-level `MIRROR_SOURCE_SHA256` pin (`R1-21`)
    for fm in disc.file_mirrors {
      let (prod_p, expected_sha) = fm
      if prod_p == "" {
        findings.push({
          id: "WD-DRIFT-001",
          category: "formal-mirror-drift",
          severity: Severity::High,
          title: "Empty production path in discovered MIRROR_SOURCE_SHA256 pin",
          evidence: disc.path + ": empty MIRROR_SOURCE_SHA256 target path",
          remediation: "Specify a valid repository-relative production path and 64-hex SHA-256 digest in " +
          disc.path +
          ".",
        })
      } else if !is_exact_sha256_lower_hex(expected_sha) {
        findings.push({
          id: "WD-DRIFT-001",
          category: "formal-mirror-drift",
          severity: Severity::High,
          title: "Invalid 64-hex SHA-256 digest in discovered MIRROR_SOURCE_SHA256 pin",
          evidence: disc.path +
          " -> " +
          prod_p +
          ": invalid pinned digest '" +
          expected_sha +
          "'",
          remediation: "Pin a full 64-character lowercase hex SHA-256 digest for " +
          prod_p +
          " in " +
          disc.path +
          ".",
        })
      } else {
        match prod_sources.get(prod_p) {
          None =>
            findings.push({
              id: "WD-DRIFT-001",
              category: "formal-mirror-drift",
              severity: Severity::High,
              title: "Unresolved production file for discovered MIRROR_SOURCE_SHA256 pin",
              evidence: prod_p +
              " -> " +
              disc.path +
              " (production source missing or unreadable)",
              remediation: "Restore the production source path or update the MIRROR_SOURCE_SHA256 pin in " +
              disc.path +
              ".",
            })
          Some(prod_src) => {
            let live_sha = sha256_utf8_hex(prod_src)
            if !is_exact_sha256_lower_hex(live_sha) || live_sha != expected_sha {
              findings.push({
                id: "WD-DRIFT-001",
                category: "formal-mirror-drift",
                severity: Severity::High,
                title: "Discovered file-level MIRROR_SOURCE_SHA256 content-digest drift detected",
                evidence: prod_p +
                " actual=" +
                slice_ascii(live_sha, 0, 12) +
                " != pinned=" +
                slice_ascii(expected_sha, 0, 12) +
                " (mirror=" +
                disc.path +
                ")",
                remediation: "Regenerate proof mirror " +
                disc.path +
                ", re-run formal verification, and update MIRROR_SOURCE_SHA256 for " +
                prod_p +
                ".",
              })
            }
          }
        }
      }
    }
    for bm in disc.fn_mirrors {
      match prod_sources.get(bm.prod_path) {
        None =>
          findings.push({
            id: "WD-DRIFT-001",
            category: "formal-mirror-drift",
            severity: Severity::High,
            title: "Unresolved production file for declared proof mirror",
            evidence: bm.prod_path +
            "::" +
            bm.prod_symbol +
            " -> " +
            bm.proof_path +
            "::" +
            bm.proof_symbol +
            " (production source missing)",
            remediation: "Restore the production source path or update the `@mirror-of` binding in " +
            bm.proof_path +
            ".",
          })
        Some(prod_src) => {
          let prod_dig = normalize_mbt_fn_body_digest(
            prod_src,
            bm.prod_symbol,
            bm.alpha_params,
          )
          let proof_dig = normalize_mbt_fn_body_digest(
            pf.content,
            bm.proof_symbol,
            bm.alpha_params,
          )
          if !prod_dig.ok {
            findings.push({
              id: "WD-DRIFT-001",
              category: "formal-mirror-drift",
              severity: Severity::High,
              title: "Production mirror symbol failed normalized body extraction (" +
              prod_dig.error_kind +
              ")",
              evidence: bm.prod_path +
              "::" +
              bm.prod_symbol +
              " (mirror " +
              bm.proof_path +
              "::" +
              bm.proof_symbol +
              "): " +
              prod_dig.error_detail,
              remediation: "Resolve the missing, ambiguous, or unparseable production symbol and re-verify proof mirror parity.",
            })
          }
          if !proof_dig.ok {
            findings.push({
              id: "WD-DRIFT-001",
              category: "formal-mirror-drift",
              severity: Severity::High,
              title: "Proof mirror symbol failed normalized body extraction (" +
              proof_dig.error_kind +
              ")",
              evidence: bm.proof_path +
              "::" +
              bm.proof_symbol +
              " (source " +
              bm.prod_path +
              "::" +
              bm.prod_symbol +
              "): " +
              proof_dig.error_detail,
              remediation: "Resolve the missing, ambiguous, or unparseable mirror symbol in " +
              bm.proof_path +
              ".",
            })
          }
          if prod_dig.ok && proof_dig.ok && !body_digests_equal(prod_dig, proof_dig) {
            findings.push({
              id: "WD-DRIFT-001",
              category: "formal-mirror-drift",
              severity: Severity::High,
              title: "Normalized function body token digest drift between production and proof mirror",
              evidence: bm.prod_path +
              "::" +
              bm.prod_symbol +
              " (digest=" +
              slice_ascii(prod_dig.sha256, 0, 12) +
              ", tokens=" +
              prod_dig.token_count.to_string() +
              ") != " +
              bm.proof_path +
              "::" +
              bm.proof_symbol +
              " (digest=" +
              slice_ascii(proof_dig.sha256, 0, 12) +
              ", tokens=" +
              proof_dig.token_count.to_string() +
              ")",
              remediation: "Synchronize " +
              bm.prod_path +
              "::" +
              bm.prod_symbol +
              " with " +
              bm.proof_path +
              "::" +
              bm.proof_symbol +
              " and re-run formal verification.",
            })
          }
        }
      }
    }
  }
  findings
}
