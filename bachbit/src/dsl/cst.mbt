///|
#derive(Debug, Eq)
pub(all) enum TokenKind {
  Whitespace
  Newline
  LineComment
  BlockComment
  Ident
  Number
  StringLit
  Colon
  Dot
  Comma
  LParen
  RParen
  LBrace
  RBrace
  LBracket
  RBracket
  Plus
  Pipe
  Arrow
  Equals
  At
  Semicolon
  ErrorTok
}

///|
#derive(Debug, Eq)
pub(all) struct CstToken {
  kind : TokenKind
  text : String
  span : TextSpan
}

///|
#derive(Debug, Eq)
pub(all) enum NodeKind {
  SourceFile
  HeaderDirective
  MasterBlock
  MasterEntry
  TrackDecl
  ExprChain
  CallExpr
  MethodCall
  ArgList
  Arg
  Literal
  IdentRef
  TempoMapBlock
  HarmonyBlock
  MotifDecl
  LetDecl
  FugueBlock
  CanonBlock
  SectionBlock
  ArrangeStmt
  StageBlock
  NamedArg
  BinaryExpr
  ParenExpr
  ArrayLit
  BlockEntry
  ErrorNode
}

///|
#derive(Debug, Eq)
pub(all) enum CstElement {
  Tok(CstToken)
  Node(CstNode)
}

///|
#derive(Debug, Eq)
pub(all) struct CstNode {
  kind : NodeKind
  span : TextSpan
  children : Array[CstElement]
}

///|
#derive(Debug, Eq)
pub(all) struct ParseResult {
  root : CstNode
  diagnostics : Array[Diagnostic]
}

///|
fn is_ident_start(cu : Int) -> Bool {
  (cu >= 65 && cu <= 90) || (cu >= 97 && cu <= 122) || cu == 95
}

///|
fn is_ident_cont(cu : Int) -> Bool {
  is_ident_start(cu) || (cu >= 48 && cu <= 57)
}

///|
fn is_digit(cu : Int) -> Bool {
  cu >= 48 && cu <= 57
}

///|
fn is_horiz_space(cu : Int) -> Bool {
  cu == 32 || cu == 9 || cu == 13
}

///|
pub fn lex_wzr(source : String) -> (Array[CstToken], Array[Diagnostic]) {
  let tokens : Array[CstToken] = []
  let diags : Array[Diagnostic] = []
  let n = source.length()
  let mut cu_i = 0
  let mut byte_i = 0
  while cu_i < n {
    let start_cu = cu_i
    let start_byte = byte_i
    let cu = source[cu_i].to_int()
    if cu == 10 {
      cu_i = cu_i + 1
      byte_i = byte_i + 1
      tokens.push({
        kind: Newline,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else if is_horiz_space(cu) {
      while cu_i < n && is_horiz_space(source[cu_i].to_int()) {
        cu_i = cu_i + 1
        byte_i = byte_i + 1
      }
      tokens.push({
        kind: Whitespace,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else if cu == 47 && cu_i + 1 < n && source[cu_i + 1].to_int() == 47 {
      // Line comment // ...
      cu_i = cu_i + 2
      byte_i = byte_i + 2
      while cu_i < n && source[cu_i].to_int() != 10 {
        let (step, blen) = cu_utf8_len(source, cu_i)
        cu_i = cu_i + step
        byte_i = byte_i + blen
      }
      tokens.push({
        kind: LineComment,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else if cu == 47 && cu_i + 1 < n && source[cu_i + 1].to_int() == 42 {
      // Block comment /* ... */
      cu_i = cu_i + 2
      byte_i = byte_i + 2
      let mut closed = false
      while cu_i < n {
        if source[cu_i].to_int() == 42 &&
          cu_i + 1 < n &&
          source[cu_i + 1].to_int() == 47 {
          cu_i = cu_i + 2
          byte_i = byte_i + 2
          closed = true
          break
        }
        let (step, blen) = cu_utf8_len(source, cu_i)
        cu_i = cu_i + step
        byte_i = byte_i + blen
      }
      let span = TextSpan::new(start_byte, byte_i)
      if !closed {
        diags.push({
          code: SyntaxError,
          severity: Error,
          message: "Unterminated block comment.",
          primary_span: span,
          secondary_spans: [],
          notes: ["Close block comments with '*/'."],
          fixes: [
            {
              title: "Append closing '*/'",
              applicability: MachineApplicable,
              edits: [{ span: TextSpan::new(byte_i, byte_i), replacement: "*/" }],
            },
          ],
        })
      }
      tokens.push({
        kind: BlockComment,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span,
      })
    } else if cu == 34 || cu == 39 || cu == 96 {
      // String literal ("...", '...', `...`)
      let quote = cu
      cu_i = cu_i + 1
      byte_i = byte_i + 1
      let mut closed = false
      while cu_i < n {
        let ch = source[cu_i].to_int()
        if ch == 92 && cu_i + 1 < n {
          // Escaped character
          cu_i = cu_i + 1
          byte_i = byte_i + 1
          let (step, blen) = cu_utf8_len(source, cu_i)
          cu_i = cu_i + step
          byte_i = byte_i + blen
        } else if ch == quote {
          cu_i = cu_i + 1
          byte_i = byte_i + 1
          closed = true
          break
        } else if ch == 10 && quote != 96 {
          // Non-backtick strings stop at newline on error for better recovery.
          break
        } else {
          let (step, blen) = cu_utf8_len(source, cu_i)
          cu_i = cu_i + step
          byte_i = byte_i + blen
        }
      }
      let span = TextSpan::new(start_byte, byte_i)
      if !closed {
        let qstr = source.unsafe_substring(start=start_cu, end=start_cu + 1)
        diags.push({
          code: UnterminatedString,
          severity: Error,
          message: "Unterminated string literal.",
          primary_span: span,
          secondary_spans: [],
          notes: ["Add a matching closing quote " + qstr + "."],
          fixes: [
            {
              title: "Insert closing quote " + qstr,
              applicability: MachineApplicable,
              edits: [{ span: TextSpan::new(byte_i, byte_i), replacement: qstr }],
            },
          ],
        })
      }
      tokens.push({
        kind: StringLit,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span,
      })
    } else if is_ident_start(cu) {
      while cu_i < n && is_ident_cont(source[cu_i].to_int()) {
        cu_i = cu_i + 1
        byte_i = byte_i + 1
      }
      tokens.push({
        kind: Ident,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else if cu == 45 && cu_i + 1 < n && source[cu_i + 1].to_int() == 62 {
      // Arrow `->`
      cu_i = cu_i + 2
      byte_i = byte_i + 2
      tokens.push({
        kind: Arrow,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else if is_digit(cu) ||
      (cu == 46 && cu_i + 1 < n && is_digit(source[cu_i + 1].to_int())) ||
      (cu == 45 &&
        cu_i + 1 < n &&
        (is_digit(source[cu_i + 1].to_int()) ||
          (source[cu_i + 1].to_int() == 46 &&
            cu_i + 2 < n &&
            is_digit(source[cu_i + 2].to_int())))) {
      if cu == 45 {
        cu_i = cu_i + 1
        byte_i = byte_i + 1
      }
      while cu_i < n && is_digit(source[cu_i].to_int()) {
        cu_i = cu_i + 1
        byte_i = byte_i + 1
      }
      if cu_i < n &&
        source[cu_i].to_int() == 46 &&
        cu_i + 1 < n &&
        is_digit(source[cu_i + 1].to_int()) {
        cu_i = cu_i + 1
        byte_i = byte_i + 1
        while cu_i < n && is_digit(source[cu_i].to_int()) {
          cu_i = cu_i + 1
          byte_i = byte_i + 1
        }
      }
      tokens.push({
        kind: Number,
        text: source.unsafe_substring(start=start_cu, end=cu_i),
        span: { start: start_byte, end: byte_i },
      })
    } else {
      let kind : TokenKind = match cu {
        58 => Colon
        46 => Dot
        44 => Comma
        40 => LParen
        41 => RParen
        123 => LBrace
        125 => RBrace
        91 => LBracket
        93 => RBracket
        43 => Plus
        124 => Pipe
        61 => Equals
        64 => At
        59 => Semicolon
        _ => ErrorTok
      }
      let (step, blen) = cu_utf8_len(source, cu_i)
      cu_i = cu_i + step
      byte_i = byte_i + blen
      let text = source.unsafe_substring(start=start_cu, end=cu_i)
      let span = TextSpan::new(start_byte, byte_i)
      if kind == ErrorTok {
        diags.push({
          code: UnexpectedToken,
          severity: Error,
          message: "Unexpected character '" + text + "' in .wzr source.",
          primary_span: span,
          secondary_spans: [],
          notes: [],
          fixes: [
            {
              title: "Remove unexpected character '" + text + "'",
              applicability: MaybeIncorrect,
              edits: [{ span, replacement: "" }],
            },
          ],
        })
      }
      tokens.push({ kind, text, span })
    }
  }
  (tokens, diags)
}

///|
fn is_trivia(kind : TokenKind) -> Bool {
  match kind {
    Whitespace | Newline | LineComment | BlockComment => true
    _ => false
  }
}

///|
fn is_inline_trivia(kind : TokenKind) -> Bool {
  match kind {
    Whitespace | LineComment | BlockComment => true
    _ => false
  }
}

///|
fn span_of_elements(elems : Array[CstElement], fallback_pos : Int) -> TextSpan {
  if elems.length() == 0 {
    return { start: fallback_pos, end: fallback_pos }
  }
  let first = match elems[0] {
    Tok(t) => t.span.start
    Node(nd) => nd.span.start
  }
  let last = match elems[elems.length() - 1] {
    Tok(t) => t.span.end
    Node(nd) => nd.span.end
  }
  { start: first, end: last }
}

///|
priv struct Parser {
  tokens : Array[CstToken]
  mut pos : Int
  diags : Array[Diagnostic]
  total_bytes : Int
}

///|
fn Parser::cur_offset(self : Parser) -> Int {
  if self.pos < self.tokens.length() {
    self.tokens[self.pos].span.start
  } else {
    self.total_bytes
  }
}

///|
fn Parser::eof(self : Parser) -> Bool {
  self.pos >= self.tokens.length()
}

///|
fn Parser::bump(self : Parser, out : Array[CstElement]) -> CstToken {
  let tok = self.tokens[self.pos]
  self.pos = self.pos + 1
  out.push(Tok(tok))
  tok
}

///|
fn Parser::eat_inline_trivia(self : Parser, out : Array[CstElement]) -> Unit {
  while self.pos < self.tokens.length() && is_inline_trivia(self.tokens[self.pos].kind) {
    let _ = self.bump(out)
  }
}

///|
fn Parser::eat_all_trivia(self : Parser, out : Array[CstElement]) -> Unit {
  while self.pos < self.tokens.length() && is_trivia(self.tokens[self.pos].kind) {
    let _ = self.bump(out)
  }
}

///|
fn Parser::peek_non_inline(self : Parser, skip : Int) -> CstToken? {
  let mut idx = self.pos
  let mut seen = 0
  while idx < self.tokens.length() {
    let t = self.tokens[idx]
    if !is_inline_trivia(t.kind) {
      if seen == skip {
        return Some(t)
      }
      seen = seen + 1
    }
    idx = idx + 1
  }
  None
}

///|
fn Parser::peek_non_trivia(self : Parser, skip : Int) -> CstToken? {
  let mut idx = self.pos
  let mut seen = 0
  while idx < self.tokens.length() {
    let t = self.tokens[idx]
    if !is_trivia(t.kind) {
      if seen == skip {
        return Some(t)
      }
      seen = seen + 1
    }
    idx = idx + 1
  }
  None
}

///|
fn is_directive_keyword(name : String) -> Bool {
  name == "tempo" ||
  name == "bpm" ||
  name == "cpm" ||
  name == "bars" ||
  name == "scale" ||
  name == "tuning" ||
  name == "seed" ||
  name == "title" ||
  name == "master" ||
  name == "groove" ||
  name == "kth"
}

///|
fn Parser::parse_array_lit(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let lbrack = self.bump(children) // '['
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RBracket {
    let elem = self.parse_arg_value()
    children.push(Node(elem))
    self.eat_all_trivia(children)
    if !self.eof() && self.tokens[self.pos].kind == Comma {
      let _ = self.bump(children)
      self.eat_all_trivia(children)
    } else if !self.eof() && self.tokens[self.pos].kind != RBracket {
      let bad = self.bump(children)
      self.diags.push({
        code: SyntaxError,
        severity: Error,
        message: "Expected ',' or ']' in array literal, found '" + bad.text + "'.",
        primary_span: bad.span,
        secondary_spans: [{ span: lbrack.span, label: "array opened here" }],
        notes: [],
        fixes: [],
      })
      self.eat_all_trivia(children)
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RBracket {
    let _ = self.bump(children)
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '[' in array literal.",
      primary_span: TextSpan::new(lbrack.span.start, at),
      secondary_spans: [{ span: lbrack.span, label: "unclosed '['" }],
      notes: [],
      fixes: [
        {
          title: "Insert closing ']'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(at, at), replacement: "]" }],
        },
      ],
    })
  }
  { kind: ArrayLit, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_paren_expr(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let lparen = self.bump(children) // '('
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RParen {
    children.push(Node(self.parse_arg_value()))
    self.eat_all_trivia(children)
    if !self.eof() && self.tokens[self.pos].kind == Comma {
      let _ = self.bump(children)
      self.eat_all_trivia(children)
    } else if !self.eof() && self.tokens[self.pos].kind != RParen {
      break
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RParen {
    let _ = self.bump(children)
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '(' in parenthesized expression.",
      primary_span: TextSpan::new(lparen.span.start, at),
      secondary_spans: [{ span: lparen.span, label: "unclosed '('" }],
      notes: [],
      fixes: [
        {
          title: "Insert closing ')'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(at, at), replacement: ")" }],
        },
      ],
    })
  }
  { kind: ParenExpr, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_arg_value(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let t = self.tokens[self.pos]
  match t.kind {
    Number | StringLit => {
      let elems : Array[CstElement] = []
      let lit_tok = self.bump(elems)
      { kind: Literal, span: lit_tok.span, children: [Tok(lit_tok)] }
    }
    LBracket => self.parse_array_lit()
    LParen => {
      let p = self.parse_paren_expr()
      match self.peek_non_inline(0) {
        Some(nt) if nt.kind == Dot || nt.kind == Plus || nt.kind == Pipe => {
          let elems : Array[CstElement] = [Node(p)]
          self.parse_chain_tail_and_bin(elems, true)
          { kind: ExprChain, span: span_of_elements(elems, start_off), children: elems }
        }
        _ => p
      }
    }
    Ident =>
      match self.peek_non_inline(1) {
        Some(next_t) if next_t.kind == LParen => {
          let call_node = self.parse_call_expr()
          match self.peek_non_inline(0) {
            Some(nt) if nt.kind == Dot || nt.kind == Plus || nt.kind == Pipe => {
              let elems : Array[CstElement] = [Node(call_node)]
              self.parse_chain_tail_and_bin(elems, true)
              { kind: ExprChain, span: span_of_elements(elems, start_off), children: elems }
            }
            _ => call_node
          }
        }
        Some(next_t) if next_t.kind == Dot || next_t.kind == Plus || next_t.kind == Pipe => {
          let elems : Array[CstElement] = []
          let id_tok = self.bump(elems)
          let _ = elems.pop()
          elems.push(Node({ kind: IdentRef, span: id_tok.span, children: [Tok(id_tok)] }))
          self.parse_chain_tail_and_bin(elems, true)
          { kind: ExprChain, span: span_of_elements(elems, start_off), children: elems }
        }
        _ => {
          let elems : Array[CstElement] = []
          let id_tok = self.bump(elems)
          { kind: IdentRef, span: id_tok.span, children: [Tok(id_tok)] }
        }
      }
    _ => {
      let elems : Array[CstElement] = []
      let bad = self.bump(elems)
      self.diags.push({
        code: UnexpectedToken,
        severity: Error,
        message: "Unexpected token '" + bad.text + "' in argument list.",
        primary_span: bad.span,
        secondary_spans: [],
        notes: [],
        fixes: [],
      })
      { kind: ErrorNode, span: bad.span, children: [Tok(bad)] }
    }
  }
}

///|
fn Parser::parse_arg_list(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let lparen = self.bump(children)
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RParen {
    let arg_start = self.cur_offset()
    let arg_elems : Array[CstElement] = []
    let t = self.tokens[self.pos]
    let is_named = t.kind == Ident &&
      (match self.peek_non_inline(1) {
        Some(nt) if nt.kind == Colon => true
        _ => false
      })
    if is_named {
      let n_elems : Array[CstElement] = []
      let _ = self.bump(n_elems) // name Ident
      self.eat_inline_trivia(n_elems)
      let _ = self.bump(n_elems) // Colon
      self.eat_all_trivia(n_elems)
      if !self.eof() && self.tokens[self.pos].kind != RParen && self.tokens[self.pos].kind != Comma {
        n_elems.push(Node(self.parse_arg_value()))
      }
      arg_elems.push(
        Node({
          kind: NamedArg,
          span: span_of_elements(n_elems, arg_start),
          children: n_elems,
        }),
      )
    } else {
      arg_elems.push(Node(self.parse_arg_value()))
    }
    children.push(
      Node({
        kind: Arg,
        span: span_of_elements(arg_elems, arg_start),
        children: arg_elems,
      }),
    )
    self.eat_all_trivia(children)
    if !self.eof() && self.tokens[self.pos].kind == Comma {
      let _ = self.bump(children)
      self.eat_all_trivia(children)
    } else if !self.eof() && self.tokens[self.pos].kind != RParen {
      let bad = self.tokens[self.pos]
      self.diags.push({
        code: SyntaxError,
        severity: Error,
        message: "Expected ',' or ')' after argument, found '" + bad.text + "'.",
        primary_span: bad.span,
        secondary_spans: [{ span: lparen.span, label: "argument list opened here" }],
        notes: ["Separate arguments with ',' and close calls with ')'."],
        fixes: [
          {
            title: "Insert closing ')'",
            applicability: MaybeIncorrect,
            edits: [{ span: TextSpan::new(bad.span.start, bad.span.start), replacement: ")" }],
          },
        ],
      })
      if bad.kind == Newline {
        break
      }
      let _ = self.bump(children)
      self.eat_all_trivia(children)
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RParen {
    let _ = self.bump(children)
  } else {
    let end_off = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '(' in call argument list.",
      primary_span: TextSpan::new(lparen.span.start, end_off),
      secondary_spans: [{ span: lparen.span, label: "unclosed '('" }],
      notes: ["Add a matching ')' to close the argument list."],
      fixes: [
        {
          title: "Insert missing ')'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(end_off, end_off), replacement: ")" }],
        },
      ],
    })
  }
  { kind: ArgList, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_call_expr(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // Ident
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == LParen {
    children.push(Node(self.parse_arg_list()))
  }
  { kind: CallExpr, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_chain_tail_and_bin(
  self : Parser,
  children : Array[CstElement],
  allow_field : Bool,
) -> Unit {
  while true {
    let dot_next = if allow_field {
      match self.peek_non_inline(0) {
        Some(t) if t.kind == Dot => true
        _ => false
      }
    } else {
      match self.peek_non_trivia(0) {
        Some(t) if t.kind == Dot => true
        _ => false
      }
    }
    if dot_next {
      if allow_field {
        self.eat_inline_trivia(children)
      } else {
        self.eat_all_trivia(children)
      }
      let m_start = self.cur_offset()
      let m_children : Array[CstElement] = []
      let dot_tok = self.bump(m_children)
      self.eat_inline_trivia(m_children)
      if !self.eof() && self.tokens[self.pos].kind == Ident {
        let _ = self.bump(m_children)
        self.eat_inline_trivia(m_children)
        if !self.eof() && self.tokens[self.pos].kind == LParen {
          m_children.push(Node(self.parse_arg_list()))
        } else if !allow_field {
          let end_off = self.cur_offset()
          self.diags.push({
            code: SyntaxError,
            severity: Error,
            message: "Expected '(' after method name in control chain.",
            primary_span: TextSpan::new(m_start, end_off),
            secondary_spans: [],
            notes: ["Invoke controls with parentheses, e.g. '.rev()' or '.gain(0.8)'."],
            fixes: [
              {
                title: "Insert '()'",
                applicability: MachineApplicable,
                edits: [{ span: TextSpan::new(end_off, end_off), replacement: "()" }],
              },
            ],
          })
        }
      } else {
        self.diags.push({
          code: SyntaxError,
          severity: Error,
          message: "Expected control method name after '.'.",
          primary_span: dot_tok.span,
          secondary_spans: [],
          notes: [],
          fixes: [],
        })
      }
      children.push(
        Node({
          kind: MethodCall,
          span: span_of_elements(m_children, m_start),
          children: m_children,
        }),
      )
      continue
    }
    // Check inline binary combinator `+` (seq) or `|` (par)
    match self.peek_non_inline(0) {
      Some(t) if t.kind == Plus || t.kind == Pipe => {
        self.eat_inline_trivia(children)
        let b_start = self.cur_offset()
        let b_elems : Array[CstElement] = []
        let _ = self.bump(b_elems) // '+' or '|'
        self.eat_inline_trivia(b_elems)
        b_elems.push(Node(self.parse_single_atom_chain(allow_field)))
        children.push(
          Node({
            kind: BinaryExpr,
            span: span_of_elements(b_elems, b_start),
            children: b_elems,
          }),
        )
        continue
      }
      _ => break
    }
  }
}

///|
fn Parser::parse_single_atom_chain(
  self : Parser,
  allow_field : Bool,
) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  if self.eof() || self.tokens[self.pos].kind == Newline {
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected pattern expression after track label.",
      primary_span: TextSpan::new(start_off, start_off),
      secondary_spans: [],
      notes: ["Example: kick: s(\"bd*4\").gain(0.9)"],
      fixes: [],
    })
    return { kind: ErrorNode, span: { start: start_off, end: start_off }, children }
  }
  let head = self.tokens[self.pos]
  match head.kind {
    LParen => children.push(Node(self.parse_paren_expr()))
    Ident =>
      match self.peek_non_inline(1) {
        Some(next_t) if next_t.kind == LParen =>
          children.push(Node(self.parse_call_expr()))
        _ => {
          let id_tok = self.bump(children)
          let _ = children.pop()
          children.push(
            Node({ kind: IdentRef, span: id_tok.span, children: [Tok(id_tok)] }),
          )
        }
      }
    StringLit | Number => {
      let s_tok = self.bump(children)
      let _ = children.pop()
      children.push(
        Node({ kind: Literal, span: s_tok.span, children: [Tok(s_tok)] }),
      )
    }
    _ => {
      let bad = self.bump(children)
      self.diags.push({
        code: UnexpectedToken,
        severity: Error,
        message: "Expected pattern constructor (e.g. s(...), note(...)), found '" +
        bad.text +
        "'.",
        primary_span: bad.span,
        secondary_spans: [],
        notes: [],
        fixes: [],
      })
      let _ = children.pop()
      children.push(
        Node({ kind: ErrorNode, span: bad.span, children: [Tok(bad)] }),
      )
      return { kind: ExprChain, span: span_of_elements(children, start_off), children }
    }
  }
  // Parse postfix method chains on this atom before outer binary op
  while true {
    let dot_next = if allow_field {
      match self.peek_non_inline(0) {
        Some(t) if t.kind == Dot => true
        _ => false
      }
    } else {
      match self.peek_non_trivia(0) {
        Some(t) if t.kind == Dot => true
        _ => false
      }
    }
    if !dot_next {
      break
    }
    if allow_field {
      self.eat_inline_trivia(children)
    } else {
      self.eat_all_trivia(children)
    }
    let m_start = self.cur_offset()
    let m_children : Array[CstElement] = []
    let dot_tok = self.bump(m_children)
    self.eat_inline_trivia(m_children)
    if !self.eof() && self.tokens[self.pos].kind == Ident {
      let _ = self.bump(m_children)
      self.eat_inline_trivia(m_children)
      if !self.eof() && self.tokens[self.pos].kind == LParen {
        m_children.push(Node(self.parse_arg_list()))
      } else if !allow_field {
        let end_off = self.cur_offset()
        self.diags.push({
          code: SyntaxError,
          severity: Error,
          message: "Expected '(' after method name in control chain.",
          primary_span: TextSpan::new(m_start, end_off),
          secondary_spans: [],
          notes: ["Invoke controls with parentheses, e.g. '.rev()' or '.gain(0.8)'."],
          fixes: [
            {
              title: "Insert '()'",
              applicability: MachineApplicable,
              edits: [{ span: TextSpan::new(end_off, end_off), replacement: "()" }],
            },
          ],
        })
      }
    } else {
      self.diags.push({
        code: SyntaxError,
        severity: Error,
        message: "Expected control method name after '.'.",
        primary_span: dot_tok.span,
        secondary_spans: [],
        notes: [],
        fixes: [],
      })
    }
    children.push(
      Node({
        kind: MethodCall,
        span: span_of_elements(m_children, m_start),
        children: m_children,
      }),
    )
  }
  { kind: ExprChain, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_expr_chain(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let first = self.parse_single_atom_chain(false)
  let children : Array[CstElement] = []
  for el in first.children {
    children.push(el)
  }
  self.parse_chain_tail_and_bin(children, false)
  { kind: ExprChain, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_master_block(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // 'master'
  self.eat_all_trivia(children)
  if self.eof() || self.tokens[self.pos].kind != LBrace {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected '{' after 'master' directive.",
      primary_span: TextSpan::new(start_off, at),
      secondary_spans: [],
      notes: ["Example: master { ceiling: -1.0, drive: 0.2 }"],
      fixes: [],
    })
    return { kind: MasterBlock, span: span_of_elements(children, start_off), children }
  }
  let lbrace = self.bump(children)
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RBrace {
    let e_start = self.cur_offset()
    let e_children : Array[CstElement] = []
    if self.tokens[self.pos].kind == Ident {
      let _ = self.bump(e_children)
      self.eat_all_trivia(e_children)
      if !self.eof() && self.tokens[self.pos].kind == Colon {
        let _ = self.bump(e_children)
        self.eat_all_trivia(e_children)
        if !self.eof() &&
          (self.tokens[self.pos].kind == Number ||
            self.tokens[self.pos].kind == StringLit ||
            self.tokens[self.pos].kind == Ident) {
          let val_tok = self.bump(e_children)
          let _ = e_children.pop()
          e_children.push(
            Node({ kind: Literal, span: val_tok.span, children: [Tok(val_tok)] }),
          )
        } else {
          let at = self.cur_offset()
          self.diags.push({
            code: SyntaxError,
            severity: Error,
            message: "Expected value after ':' in master block.",
            primary_span: TextSpan::new(e_start, at),
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
        }
      } else {
        let at = self.cur_offset()
        self.diags.push({
          code: SyntaxError,
          severity: Error,
          message: "Expected ':' after master property name.",
          primary_span: TextSpan::new(e_start, at),
          secondary_spans: [],
          notes: [],
          fixes: [],
        })
      }
      children.push(
        Node({
          kind: MasterEntry,
          span: span_of_elements(e_children, e_start),
          children: e_children,
        }),
      )
      self.eat_all_trivia(children)
      if !self.eof() && self.tokens[self.pos].kind == Comma {
        let _ = self.bump(children)
        self.eat_all_trivia(children)
      }
    } else {
      let bad = self.bump(children)
      self.diags.push({
        code: UnexpectedToken,
        severity: Error,
        message: "Unexpected token '" + bad.text + "' in master block.",
        primary_span: bad.span,
        secondary_spans: [{ span: lbrace.span, label: "master block opened here" }],
        notes: [],
        fixes: [],
      })
      self.eat_all_trivia(children)
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RBrace {
    let _ = self.bump(children)
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '{' in master block.",
      primary_span: TextSpan::new(lbrace.span.start, at),
      secondary_spans: [{ span: lbrace.span, label: "unclosed '{'" }],
      notes: [],
      fixes: [
        {
          title: "Insert closing '}'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(at, at), replacement: "}" }],
        },
      ],
    })
  }
  { kind: MasterBlock, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_header_directive(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let kw = self.bump(children)
  self.eat_inline_trivia(children)
  if !self.eof() &&
    (self.tokens[self.pos].kind == Number ||
      self.tokens[self.pos].kind == StringLit ||
      self.tokens[self.pos].kind == Ident) {
    let val_tok = self.bump(children)
    let _ = children.pop()
    children.push(
      Node({ kind: Literal, span: val_tok.span, children: [Tok(val_tok)] }),
    )
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected value after directive '" + kw.text + "'.",
      primary_span: TextSpan::new(kw.span.start, at),
      secondary_spans: [],
      notes: [],
      fixes: [],
    })
  }
  { kind: HeaderDirective, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_track_decl(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // track label Ident
  self.eat_inline_trivia(children)
  let _ = self.bump(children) // Colon
  self.eat_inline_trivia(children)
  children.push(Node(self.parse_expr_chain()))
  { kind: TrackDecl, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_v2_track_keyword_decl(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // 'track'
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == Ident {
    let _ = self.bump(children) // track name Ident
  }
  self.eat_inline_trivia(children)
  if !self.eof() &&
    (self.tokens[self.pos].kind == Equals || self.tokens[self.pos].kind == Colon) {
    let _ = self.bump(children)
  }
  self.eat_inline_trivia(children)
  children.push(Node(self.parse_expr_chain()))
  { kind: TrackDecl, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_binding_decl(self : Parser, kind : NodeKind) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // 'motif' or 'let'
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == Ident {
    let _ = self.bump(children) // binding name
  }
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == Equals {
    let _ = self.bump(children) // '='
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected '=' in binding declaration.",
      primary_span: TextSpan::new(at, at),
      secondary_spans: [],
      notes: [],
      fixes: [],
    })
  }
  self.eat_inline_trivia(children)
  children.push(Node(self.parse_expr_chain()))
  { kind, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_kv_block(
  self : Parser,
  kind : NodeKind,
  has_name : Bool,
) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // keyword
  self.eat_all_trivia(children)
  if has_name && !self.eof() && self.tokens[self.pos].kind == Ident {
    let _ = self.bump(children) // block name
    self.eat_all_trivia(children)
  }
  if self.eof() || self.tokens[self.pos].kind != LBrace {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected '{' to open block.",
      primary_span: TextSpan::new(start_off, at),
      secondary_spans: [],
      notes: [],
      fixes: [],
    })
    return { kind, span: span_of_elements(children, start_off), children }
  }
  let lbrace = self.bump(children)
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RBrace {
    let e_start = self.cur_offset()
    let e_elems : Array[CstElement] = []
    let t = self.tokens[self.pos]
    if t.kind == Ident || t.kind == Number {
      let _ = self.bump(e_elems) // key (ident or bar number)
      self.eat_all_trivia(e_elems)
      if !self.eof() && self.tokens[self.pos].kind == Colon {
        let _ = self.bump(e_elems)
        self.eat_all_trivia(e_elems)
        if !self.eof() &&
          self.tokens[self.pos].kind != RBrace &&
          self.tokens[self.pos].kind != Comma &&
          self.tokens[self.pos].kind != Newline {
          e_elems.push(Node(self.parse_arg_value()))
          self.eat_inline_trivia(e_elems)
          // Support tempo_map ramp syntax: `14: 108 -> 82 (exp)`
          if !self.eof() && self.tokens[self.pos].kind == Arrow {
            let _ = self.bump(e_elems)
            self.eat_inline_trivia(e_elems)
            if !self.eof() && self.tokens[self.pos].kind != RBrace {
              e_elems.push(Node(self.parse_arg_value()))
            }
            self.eat_inline_trivia(e_elems)
          }
          if !self.eof() && self.tokens[self.pos].kind == LParen {
            e_elems.push(Node(self.parse_paren_expr()))
          }
        }
      }
      children.push(
        Node({
          kind: BlockEntry,
          span: span_of_elements(e_elems, e_start),
          children: e_elems,
        }),
      )
      self.eat_all_trivia(children)
      if !self.eof() &&
        (self.tokens[self.pos].kind == Comma || self.tokens[self.pos].kind == Semicolon) {
        let _ = self.bump(children)
        self.eat_all_trivia(children)
      }
    } else {
      let bad = self.bump(children)
      self.diags.push({
        code: UnexpectedToken,
        severity: Error,
        message: "Unexpected token '" + bad.text + "' in block.",
        primary_span: bad.span,
        secondary_spans: [{ span: lbrace.span, label: "block opened here" }],
        notes: [],
        fixes: [],
      })
      self.eat_all_trivia(children)
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RBrace {
    let _ = self.bump(children)
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '{' in block.",
      primary_span: TextSpan::new(lbrace.span.start, at),
      secondary_spans: [{ span: lbrace.span, label: "unclosed '{'" }],
      notes: [],
      fixes: [
        {
          title: "Insert closing '}'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(at, at), replacement: "}" }],
        },
      ],
    })
  }
  { kind, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_section_block(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // 'section'
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == Ident {
    let _ = self.bump(children) // section name
  }
  self.eat_inline_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == LParen {
    children.push(Node(self.parse_arg_list()))
  }
  self.eat_all_trivia(children)
  if self.eof() || self.tokens[self.pos].kind != LBrace {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected '{' in section declaration.",
      primary_span: TextSpan::new(start_off, at),
      secondary_spans: [],
      notes: [],
      fixes: [],
    })
    return { kind: SectionBlock, span: span_of_elements(children, start_off), children }
  }
  let lbrace = self.bump(children)
  self.eat_all_trivia(children)
  while !self.eof() && self.tokens[self.pos].kind != RBrace {
    let item_start = self.cur_offset()
    let t = self.tokens[self.pos]
    let is_kv = t.kind == Ident &&
      (match self.peek_non_inline(1) {
        Some(nt) if nt.kind == Colon || nt.kind == Equals => true
        _ => false
      })
    if is_kv {
      let e_elems : Array[CstElement] = []
      let _ = self.bump(e_elems)
      self.eat_inline_trivia(e_elems)
      let _ = self.bump(e_elems) // ':' or '='
      self.eat_inline_trivia(e_elems)
      e_elems.push(Node(self.parse_single_atom_chain(true)))
      self.parse_chain_tail_and_bin(e_elems, true)
      children.push(
        Node({
          kind: BlockEntry,
          span: span_of_elements(e_elems, item_start),
          children: e_elems,
        }),
      )
    } else if t.kind == Ident || t.kind == LParen {
      let atom = self.parse_single_atom_chain(true)
      let e_elems : Array[CstElement] = []
      for el in atom.children {
        e_elems.push(el)
      }
      self.parse_chain_tail_and_bin(e_elems, true)
      children.push(
        Node({
          kind: ExprChain,
          span: span_of_elements(e_elems, item_start),
          children: e_elems,
        }),
      )
    } else {
      let bad = self.bump(children)
      self.diags.push({
        code: UnexpectedToken,
        severity: Error,
        message: "Unexpected token '" + bad.text + "' inside section block.",
        primary_span: bad.span,
        secondary_spans: [{ span: lbrace.span, label: "section opened here" }],
        notes: [],
        fixes: [],
      })
    }
    self.eat_all_trivia(children)
    if !self.eof() &&
      (self.tokens[self.pos].kind == Comma || self.tokens[self.pos].kind == Semicolon) {
      let _ = self.bump(children)
      self.eat_all_trivia(children)
    }
  }
  if !self.eof() && self.tokens[self.pos].kind == RBrace {
    let _ = self.bump(children)
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Unclosed '{' in section block.",
      primary_span: TextSpan::new(lbrace.span.start, at),
      secondary_spans: [{ span: lbrace.span, label: "unclosed '{'" }],
      notes: [],
      fixes: [
        {
          title: "Insert closing '}'",
          applicability: MachineApplicable,
          edits: [{ span: TextSpan::new(at, at), replacement: "}" }],
        },
      ],
    })
  }
  { kind: SectionBlock, span: span_of_elements(children, start_off), children }
}

///|
fn Parser::parse_arrange_stmt(self : Parser) -> CstNode {
  let start_off = self.cur_offset()
  let children : Array[CstElement] = []
  let _ = self.bump(children) // 'arrange'
  self.eat_all_trivia(children)
  if !self.eof() && self.tokens[self.pos].kind == LBracket {
    children.push(Node(self.parse_array_lit()))
  } else {
    let at = self.cur_offset()
    self.diags.push({
      code: SyntaxError,
      severity: Error,
      message: "Expected '[' after 'arrange'.",
      primary_span: TextSpan::new(start_off, at),
      secondary_spans: [],
      notes: ["Example: arrange [intro, peak, coda]"],
      fixes: [],
    })
  }
  { kind: ArrangeStmt, span: span_of_elements(children, start_off), children }
}

///|
pub fn parse_cst(source : String) -> ParseResult {
  let (tokens, lex_diags) = lex_wzr(source)
  let p : Parser = {
    tokens,
    pos: 0,
    diags: lex_diags,
    total_bytes: utf8_byte_len(source),
  }
  let root_children : Array[CstElement] = []
  while !p.eof() {
    p.eat_all_trivia(root_children)
    if p.eof() {
      break
    }
    let tok = p.tokens[p.pos]
    match tok.kind {
      Ident =>
        match p.peek_non_inline(1) {
          Some(next_t) if next_t.kind == Colon =>
            root_children.push(Node(p.parse_track_decl()))
          _ =>
            if tok.text == "master" {
              root_children.push(Node(p.parse_master_block()))
            } else if tok.text == "tempo_map" {
              root_children.push(Node(p.parse_kv_block(TempoMapBlock, false)))
            } else if tok.text == "stage" {
              root_children.push(Node(p.parse_kv_block(StageBlock, false)))
            } else if tok.text == "harmony" {
              root_children.push(Node(p.parse_kv_block(HarmonyBlock, true)))
            } else if tok.text == "fugue" {
              root_children.push(Node(p.parse_kv_block(FugueBlock, true)))
            } else if tok.text == "canon" {
              root_children.push(Node(p.parse_kv_block(CanonBlock, true)))
            } else if tok.text == "motif" {
              root_children.push(Node(p.parse_binding_decl(MotifDecl)))
            } else if tok.text == "let" {
              root_children.push(Node(p.parse_binding_decl(LetDecl)))
            } else if tok.text == "track" {
              root_children.push(Node(p.parse_v2_track_keyword_decl()))
            } else if tok.text == "section" {
              root_children.push(Node(p.parse_section_block()))
            } else if tok.text == "arrange" {
              root_children.push(Node(p.parse_arrange_stmt()))
            } else if is_directive_keyword(tok.text) {
              root_children.push(Node(p.parse_header_directive()))
            } else {
              // Unknown top-level identifier or stray line; wrap in ErrorNode until newline.
              let err_start = p.cur_offset()
              let err_elems : Array[CstElement] = []
              let first_bad = p.bump(err_elems)
              while !p.eof() && p.tokens[p.pos].kind != Newline {
                let _ = p.bump(err_elems)
              }
              let err_span = span_of_elements(err_elems, err_start)
              p.diags.push({
                code: UnknownDirective,
                severity: Error,
                message: "Unexpected top-level statement starting with '" +
                first_bad.text +
                "'.",
                primary_span: first_bad.span,
                secondary_spans: [{ span: err_span, label: "ignored statement" }],
                notes: [
                  "Use a header directive (tempo, bars, scale, tuning, master, tempo_map, harmony, motif, fugue, canon, section, arrange, stage, groove, kth) or a labeled track (name: s(\"...\")).",
                ],
                fixes: [],
              })
              root_children.push(
                Node({ kind: ErrorNode, span: err_span, children: err_elems }),
              )
            }
        }
      _ => {
        let err_start = p.cur_offset()
        let err_elems : Array[CstElement] = []
        let first_bad = p.bump(err_elems)
        while !p.eof() && p.tokens[p.pos].kind != Newline {
          let _ = p.bump(err_elems)
        }
        let err_span = span_of_elements(err_elems, err_start)
        if first_bad.kind != ErrorTok {
          p.diags.push({
            code: UnexpectedToken,
            severity: Error,
            message: "Unexpected token '" + first_bad.text + "' at top level.",
            primary_span: first_bad.span,
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
        }
        root_children.push(
          Node({ kind: ErrorNode, span: err_span, children: err_elems }),
        )
      }
    }
  }
  let root : CstNode = {
    kind: SourceFile,
    span: { start: 0, end: p.total_bytes },
    children: root_children,
  }
  { root, diagnostics: p.diags }
}

///|
fn write_cst_node(buf : StringBuilder, node : CstNode) -> Unit {
  for el in node.children {
    match el {
      Tok(t) => buf.write_string(t.text)
      Node(child) => write_cst_node(buf, child)
    }
  }
}

///|
pub fn cst_print(node : CstNode) -> String {
  let buf = StringBuilder()
  write_cst_node(buf, node)
  buf.to_string()
}
