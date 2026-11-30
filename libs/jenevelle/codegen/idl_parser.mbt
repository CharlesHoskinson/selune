///|
/// Pure-MoonBit lexer and parser for the curated Selûne WebIDL subset (`SWB-002`, `SWB-022`).
/// Rejects unsupported WebIDL constructs fail-closed with typed `IdlError` diagnostics
/// carrying source path, line number, and offending declaration name.

///|
#derive(Eq, Debug)
pub(all) enum IdlErrorKind {
  SyntaxError
  UnsupportedConstruct
  UnsupportedType
  MissingAnnotation
  DuplicateOperation
  InvalidSignature
  IoError
}

///|
/// Typed filesystem / output-sink I/O error (`SWB-022`).
#derive(Eq, Debug)
pub(all) struct IoError {
  path : String
  message : String
}

///|
pub fn IoError::format(self : IoError) -> String {
  self.path + ": " + self.message
}

///|
#derive(Eq, Debug)
pub(all) struct IdlError {
  kind : IdlErrorKind
  path : String
  line : Int
  decl_name : String
  message : String
}

///|
pub fn IdlError::format(self : IdlError) -> String {
  self.path +
  ":" +
  self.line.to_string() +
  ": [" +
  self.decl_name +
  "] " +
  self.message
}

///|
#derive(Eq, Debug)
pub(all) enum IdlType {
  TBool
  TInt
  TDouble
  TString
  TStringOpt
  TDomEl
  TDomElOpt
  TAudioContext
  TAudioContextOpt
  TOscillatorNode
  TOscillatorNodeOpt
  TGainNode
  TGainNodeOpt
  TStereoPannerNode
  TStereoPannerNodeOpt
  TAudioDestinationNode
  TAudioDestinationNodeOpt
  TUnit
  TAbortHandle
  TVoidCallback
  TFrameCallback
  TEventCallback
  TTargetEventCallback
  TStringCallback
  TBoolCallback
  TStorageEventCallback
  TAsyncUnitCallback
  TAsyncStringCallback
}

///|
pub fn IdlType::is_callback(self : IdlType) -> Bool {
  match self {
    TVoidCallback
    | TFrameCallback
    | TEventCallback
    | TTargetEventCallback
    | TStringCallback
    | TBoolCallback
    | TStorageEventCallback
    | TAsyncUnitCallback
    | TAsyncStringCallback => true
    _ => false
  }
}

///|
pub fn IdlType::is_async_callback(self : IdlType) -> Bool {
  match self {
    TAsyncUnitCallback | TAsyncStringCallback => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct IdlParam {
  name : String
  ty : IdlType
}

///|
#derive(Eq, Debug)
pub(all) struct IdlOp {
  name : String
  params : Array[IdlParam]
  ret : IdlType
  js_expr : String
  default_expr : String?
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct IdlInterface {
  name : String
  ops : Array[IdlOp]
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct IdlManifest {
  path : String
  interfaces : Array[IdlInterface]
}

///|
priv enum TokKind {
  TIdent(String)
  TStr(String)
  TAt(String)
  TLBrace
  TRBrace
  TLParen
  TRParen
  TLBracket
  TRBracket
  TSemi
  TComma
  TQuestion
  TLess
  TGreater
  TColon
  TEquals
  TEllipsis
  TEof
}

///|
fn tok_label(kind : TokKind) -> String {
  match kind {
    TIdent(s) => s
    TStr(_) => "<string>"
    TAt(s) => "@" + s
    TLBrace => "{"
    TRBrace => "}"
    TLParen => "("
    TRParen => ")"
    TLBracket => "["
    TRBracket => "]"
    TSemi => ";"
    TComma => ","
    TQuestion => "?"
    TLess => "<"
    TGreater => ">"
    TColon => ":"
    TEquals => "="
    TEllipsis => "..."
    TEof => "<eof>"
  }
}

///|
priv struct Token {
  kind : TokKind
  line : Int
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_cont(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn make_err(
  kind : IdlErrorKind,
  path : String,
  line : Int,
  decl_name : String,
  message : String,
) -> IdlError {
  { kind, path, line, decl_name, message }
}

///|
fn tokenize(path : String, source : String) -> Result[Array[Token], IdlError] {
  let chars = source.to_array()
  let n = chars.length()
  let tokens : Array[Token] = []
  let mut i = 0
  let mut line = 1
  while i < n {
    let ch = chars[i]
    if ch == ' ' || ch == '\t' || ch == '\r' {
      i += 1
      continue
    }
    if ch == '\n' {
      line += 1
      i += 1
      continue
    }
    // Line comment //
    if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      i += 2
      while i < n && chars[i] != '\n' {
        i += 1
      }
      continue
    }
    // Block comment /* ... */
    if ch == '/' && i + 1 < n && chars[i + 1] == '*' {
      let start_line = line
      i += 2
      let mut closed = false
      while i + 1 < n {
        if chars[i] == '*' && chars[i + 1] == '/' {
          i += 2
          closed = true
          break
        }
        if chars[i] == '\n' {
          line += 1
        }
        i += 1
      }
      if !closed {
        return Err(
          make_err(
            SyntaxError,
            path,
            start_line,
            "<comment>",
            "unterminated block comment",
          ),
        )
      }
      continue
    }
    // Annotation @ident
    if ch == '@' {
      let start_line = line
      i += 1
      if i >= n || !is_ident_start(chars[i]) {
        return Err(
          make_err(
            SyntaxError,
            path,
            start_line,
            "@",
            "expected annotation identifier after '@'",
          ),
        )
      }
      let buf = StringBuilder()
      while i < n && is_ident_cont(chars[i]) {
        buf.write_char(chars[i])
        i += 1
      }
      tokens.push({ kind: TAt(buf.to_string()), line: start_line })
      continue
    }
    // String literal "..."
    if ch == '"' {
      let start_line = line
      i += 1
      let buf = StringBuilder()
      let mut closed = false
      while i < n {
        let c = chars[i]
        if c == '"' {
          i += 1
          closed = true
          break
        }
        if c == '\n' {
          return Err(
            make_err(
              SyntaxError,
              path,
              start_line,
              "<string>",
              "unterminated string literal before newline",
            ),
          )
        }
        if c == '\\' {
          i += 1
          if i >= n {
            return Err(
              make_err(
                SyntaxError,
                path,
                start_line,
                "<string>",
                "unterminated escape sequence in string literal",
              ),
            )
          }
          let esc = chars[i]
          match esc {
            '"' => buf.write_char('"')
            '\\' => buf.write_char('\\')
            'n' => buf.write_char('\n')
            'r' => buf.write_char('\r')
            't' => buf.write_char('\t')
            _ => {
              buf.write_char('\\')
              buf.write_char(esc)
            }
          }
          i += 1
        } else {
          buf.write_char(c)
          i += 1
        }
      }
      if !closed {
        return Err(
          make_err(
            SyntaxError,
            path,
            start_line,
            "<string>",
            "unterminated string literal",
          ),
        )
      }
      tokens.push({ kind: TStr(buf.to_string()), line: start_line })
      continue
    }
    // Ellipsis ...
    if ch == '.' && i + 2 < n && chars[i + 1] == '.' && chars[i + 2] == '.' {
      tokens.push({ kind: TEllipsis, line })
      i += 3
      continue
    }
    // Single-char punctuation
    match ch {
      '{' => {
        tokens.push({ kind: TLBrace, line })
        i += 1
        continue
      }
      '}' => {
        tokens.push({ kind: TRBrace, line })
        i += 1
        continue
      }
      '(' => {
        tokens.push({ kind: TLParen, line })
        i += 1
        continue
      }
      ')' => {
        tokens.push({ kind: TRParen, line })
        i += 1
        continue
      }
      '[' => {
        tokens.push({ kind: TLBracket, line })
        i += 1
        continue
      }
      ']' => {
        tokens.push({ kind: TRBracket, line })
        i += 1
        continue
      }
      ';' => {
        tokens.push({ kind: TSemi, line })
        i += 1
        continue
      }
      ',' => {
        tokens.push({ kind: TComma, line })
        i += 1
        continue
      }
      '?' => {
        tokens.push({ kind: TQuestion, line })
        i += 1
        continue
      }
      '<' => {
        tokens.push({ kind: TLess, line })
        i += 1
        continue
      }
      '>' => {
        tokens.push({ kind: TGreater, line })
        i += 1
        continue
      }
      ':' => {
        tokens.push({ kind: TColon, line })
        i += 1
        continue
      }
      '=' => {
        tokens.push({ kind: TEquals, line })
        i += 1
        continue
      }
      _ => ()
    }
    // Identifier
    if is_ident_start(ch) {
      let start_line = line
      let buf = StringBuilder()
      while i < n && is_ident_cont(chars[i]) {
        buf.write_char(chars[i])
        i += 1
      }
      tokens.push({ kind: TIdent(buf.to_string()), line: start_line })
      continue
    }
    return Err(
      make_err(
        SyntaxError,
        path,
        line,
        "<lexer>",
        "unexpected character '" + ch.to_string() + "'",
      ),
    )
  }
  tokens.push({ kind: TEof, line })
  Ok(tokens)
}

///|
priv struct Parser {
  path : String
  tokens : Array[Token]
  mut pos : Int
}

///|
fn Parser::peek(self : Parser) -> Token {
  if self.pos < self.tokens.length() {
    self.tokens[self.pos]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::peek_at(self : Parser, offset : Int) -> Token {
  let idx = self.pos + offset
  if idx >= 0 && idx < self.tokens.length() {
    self.tokens[idx]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::advance(self : Parser) -> Token {
  let tok = self.peek()
  if self.pos < self.tokens.length() - 1 {
    self.pos += 1
  }
  tok
}

///|
fn is_member_unsupported_kw(word : String) -> Bool {
  word == "attribute" ||
  word == "readonly" ||
  word == "static" ||
  word == "const" ||
  word == "constructor" ||
  word == "getter" ||
  word == "setter" ||
  word == "deleter" ||
  word == "iterable" ||
  word == "maplike" ||
  word == "setlike" ||
  word == "stringifier" ||
  word == "inherit"
}

///|
fn Parser::parse_type(
  self : Parser,
  decl_name : String,
) -> Result[IdlType, IdlError] {
  let tok = self.peek()
  match tok.kind {
    TLParen =>
      return Err(
        make_err(
          UnsupportedType,
          self.path,
          tok.line,
          decl_name,
          "union types '(A or B)' are outside the curated Selûne WebIDL subset",
        ),
      )
    TIdent(name) => {
      let _ = self.advance()
      if name == "Promise" {
        return Err(
          make_err(
            UnsupportedType,
            self.path,
            tok.line,
            decl_name,
            "Promise<T> is forbidden in the curated WebIDL subset; encapsulate JS Promises inside the JS adapter and use callback + AbortHandle",
          ),
        )
      }
      if name == "sequence" ||
        name == "record" ||
        name == "FrozenArray" ||
        name == "ObservableArray" {
        return Err(
          make_err(
            UnsupportedType,
            self.path,
            tok.line,
            decl_name,
            "generic container type '" +
            name +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      if name == "any" || name == "object" {
        return Err(
          make_err(
            UnsupportedType,
            self.path,
            tok.line,
            decl_name,
            "untyped WebIDL '" +
            name +
            "' is forbidden in the curated Selûne WebIDL subset",
          ),
        )
      }
      // Check unexpected generic `<`
      match self.peek().kind {
        TLess =>
          return Err(
            make_err(
              UnsupportedType,
              self.path,
              self.peek().line,
              decl_name,
              "parameterized type '" +
              name +
              "<...>' is outside the curated Selûne WebIDL subset",
            ),
          )
        _ => ()
      }
      let nullable = match self.peek().kind {
        TQuestion => {
          let _ = self.advance()
          true
        }
        _ => false
      }
      match (name, nullable) {
        ("boolean", false) => Ok(TBool)
        ("long", false) => Ok(TInt)
        ("double", false) => Ok(TDouble)
        ("DOMString", false) => Ok(TString)
        ("DOMString", true) => Ok(TStringOpt)
        ("DomEl", false) => Ok(TDomEl)
        ("DomEl", true) => Ok(TDomElOpt)
        ("AudioContext", false) => Ok(TAudioContext)
        ("AudioContext", true) => Ok(TAudioContextOpt)
        ("OscillatorNode", false) => Ok(TOscillatorNode)
        ("OscillatorNode", true) => Ok(TOscillatorNodeOpt)
        ("GainNode", false) => Ok(TGainNode)
        ("GainNode", true) => Ok(TGainNodeOpt)
        ("StereoPannerNode", false) => Ok(TStereoPannerNode)
        ("StereoPannerNode", true) => Ok(TStereoPannerNodeOpt)
        ("AudioDestinationNode", false) => Ok(TAudioDestinationNode)
        ("AudioDestinationNode", true) => Ok(TAudioDestinationNodeOpt)
        ("undefined", false) => Ok(TUnit)
        ("AbortHandle", false) => Ok(TAbortHandle)
        ("VoidCallback", false) => Ok(TVoidCallback)
        ("FrameCallback", false) => Ok(TFrameCallback)
        ("EventCallback", false) => Ok(TEventCallback)
        ("TargetEventCallback", false) => Ok(TTargetEventCallback)
        ("StringCallback", false) => Ok(TStringCallback)
        ("BoolCallback", false) => Ok(TBoolCallback)
        ("StorageEventCallback", false) => Ok(TStorageEventCallback)
        ("AsyncUnitCallback", false) => Ok(TAsyncUnitCallback)
        ("AsyncStringCallback", false) => Ok(TAsyncStringCallback)
        (_, true) =>
          Err(
            make_err(
              UnsupportedType,
              self.path,
              tok.line,
              decl_name,
              "nullable type '" +
              name +
              "?' is not supported in the curated Selûne WebIDL subset (only DOMString? and opaque handle types are allowed)",
            ),
          )
        (_, false) =>
          Err(
            make_err(
              UnsupportedType,
              self.path,
              tok.line,
              decl_name,
              "unknown or unsupported WebIDL type '" + name + "'",
            ),
          )
      }
    }
    _ =>
      Err(
        make_err(
          SyntaxError,
          self.path,
          tok.line,
          decl_name,
          "expected a WebIDL type name, found '" + tok_label(tok.kind) + "'",
        ),
      )
  }
}

///|
fn Parser::parse_annotation_str(
  self : Parser,
  annot_name : String,
  decl_name : String,
) -> Result[String, IdlError] {
  let lp = self.peek()
  match lp.kind {
    TLParen => {
      let _ = self.advance()
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          lp.line,
          decl_name,
          "expected '(' after @" + annot_name,
        ),
      )
  }
  let s_tok = self.peek()
  let val = match s_tok.kind {
    TStr(s) => {
      let _ = self.advance()
      s
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          s_tok.line,
          decl_name,
          "expected string literal inside @" + annot_name + "(...)",
        ),
      )
  }
  let rp = self.peek()
  match rp.kind {
    TRParen => {
      let _ = self.advance()
      Ok(val)
    }
    _ =>
      Err(
        make_err(
          SyntaxError,
          self.path,
          rp.line,
          decl_name,
          "expected ')' after @" + annot_name + "(...)",
        ),
      )
  }
}

///|
fn Parser::parse_operation(
  self : Parser,
  iface_name : String,
  seen_ops : Map[String, Bool],
) -> Result[IdlOp, IdlError] {
  let mut js_expr : String? = None
  let mut default_expr : String? = None
  // Parse leading @js(...) / @default(...) annotations
  while true {
    match self.peek().kind {
      TAt(aname) => {
        let atok = self.advance()
        if aname == "js" {
          if js_expr is Some(_) {
            return Err(
              make_err(
                SyntaxError,
                self.path,
                atok.line,
                iface_name,
                "duplicate @js annotation on operation",
              ),
            )
          }
          match self.parse_annotation_str("js", iface_name) {
            Ok(s) => js_expr = Some(s)
            Err(e) => return Err(e)
          }
        } else if aname == "default" {
          if default_expr is Some(_) {
            return Err(
              make_err(
                SyntaxError,
                self.path,
                atok.line,
                iface_name,
                "duplicate @default annotation on operation",
              ),
            )
          }
          match self.parse_annotation_str("default", iface_name) {
            Ok(s) => default_expr = Some(s)
            Err(e) => return Err(e)
          }
        } else {
          return Err(
            make_err(
              UnsupportedConstruct,
              self.path,
              atok.line,
              iface_name,
              "unsupported annotation '@" + aname + "'",
            ),
          )
        }
      }
      TLBracket =>
        return Err(
          make_err(
            UnsupportedConstruct,
            self.path,
            self.peek().line,
            iface_name,
            "WebIDL extended attributes '[...]' are outside the curated subset",
          ),
        )
      _ => break
    }
  }
  let start_tok = self.peek()
  let op_line = start_tok.line
  // Detect unsupported member kinds cleanly before parsing return type
  match start_tok.kind {
    TIdent(w) =>
      if is_member_unsupported_kw(w) {
        let member_hint = match self.peek_at(1).kind {
          TIdent(n1) =>
            match self.peek_at(2).kind {
              TIdent(n2) => iface_name + "." + n2
              _ => iface_name + "." + n1
            }
          _ => iface_name
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            self.path,
            op_line,
            member_hint,
            "interface member keyword '" +
            w +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
    _ => ()
  }
  // Peek ahead to try to identify the operation name for accurate diagnostics if return type fails
  let diag_hint = match (
    self.peek().kind,
    self.peek_at(1).kind,
    self.peek_at(2).kind,
  ) {
    (TIdent(_), TQuestion, TIdent(n)) => iface_name + "." + n
    (TIdent(_), TIdent(n), _) => iface_name + "." + n
    _ => iface_name
  }
  let ret_ty = match self.parse_type(diag_hint) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let op_name_tok = self.peek()
  let op_name = match op_name_tok.kind {
    TIdent(n) => {
      let _ = self.advance()
      n
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          op_name_tok.line,
          iface_name,
          "expected operation name after return type",
        ),
      )
  }
  if ret_ty.is_callback() {
    return Err(
      make_err(
        InvalidSignature,
        self.path,
        op_line,
        op_name,
        "callback types cannot be used as operation return types",
      ),
    )
  }
  if seen_ops.contains(op_name) {
    return Err(
      make_err(
        DuplicateOperation,
        self.path,
        op_line,
        op_name,
        "duplicate operation '" + op_name + "' across WebIDL manifest",
      ),
    )
  }
  seen_ops[op_name] = true
  // Parse parameter list (...)
  match self.peek().kind {
    TLParen => {
      let _ = self.advance()
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          self.peek().line,
          op_name,
          "expected '(' after operation name '" + op_name + "'",
        ),
      )
  }
  let params : Array[IdlParam] = []
  let seen_params : Map[String, Bool] = Map([])
  let mut first = true
  while true {
    match self.peek().kind {
      TRParen => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !first {
      match self.peek().kind {
        TComma => {
          let _ = self.advance()
        }
        _ =>
          return Err(
            make_err(
              SyntaxError,
              self.path,
              self.peek().line,
              op_name,
              "expected ',' or ')' in parameter list of '" + op_name + "'",
            ),
          )
      }
    }
    first = false
    // Detect `optional` and variadic `...` parameters explicitly
    match self.peek().kind {
      TIdent("optional") =>
        return Err(
          make_err(
            UnsupportedConstruct,
            self.path,
            self.peek().line,
            op_name,
            "optional parameters are outside the curated Selûne WebIDL subset",
          ),
        )
      TEllipsis =>
        return Err(
          make_err(
            UnsupportedConstruct,
            self.path,
            self.peek().line,
            op_name,
            "variadic '...' parameters are outside the curated Selûne WebIDL subset",
          ),
        )
      _ => ()
    }
    let pty = match self.parse_type(op_name) {
      Ok(t) => t
      Err(e) => return Err(e)
    }
    // Also detect variadic `Type... name`
    match self.peek().kind {
      TEllipsis =>
        return Err(
          make_err(
            UnsupportedConstruct,
            self.path,
            self.peek().line,
            op_name,
            "variadic '...' parameters are outside the curated Selûne WebIDL subset",
          ),
        )
      _ => ()
    }
    if pty == TUnit || pty == TAbortHandle {
      return Err(
        make_err(
          InvalidSignature,
          self.path,
          self.peek().line,
          op_name,
          "type cannot be used as a parameter type in '" + op_name + "'",
        ),
      )
    }
    let pname = match self.peek().kind {
      TIdent(n) => {
        let _ = self.advance()
        n
      }
      _ =>
        return Err(
          make_err(
            SyntaxError,
            self.path,
            self.peek().line,
            op_name,
            "expected parameter name in '" + op_name + "'",
          ),
        )
    }
    if seen_params.contains(pname) {
      return Err(
        make_err(
          InvalidSignature,
          self.path,
          op_line,
          op_name,
          "duplicate parameter name '" + pname + "' in '" + op_name + "'",
        ),
      )
    }
    seen_params[pname] = true
    params.push({ name: pname, ty: pty })
  }
  // Semicolon after operation
  match self.peek().kind {
    TSemi => {
      let _ = self.advance()
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          self.peek().line,
          op_name,
          "expected ';' after operation '" + op_name + "'",
        ),
      )
  }
  // Validate async callback + AbortHandle convention
  let mut async_cb_count = 0
  let mut async_cb_idx = -1
  for i = 0; i < params.length(); i = i + 1 {
    if params[i].ty.is_async_callback() {
      async_cb_count += 1
      async_cb_idx = i
    }
  }
  if ret_ty == TAbortHandle {
    if async_cb_count != 1 || async_cb_idx != params.length() - 1 {
      return Err(
        make_err(
          InvalidSignature,
          self.path,
          op_line,
          op_name,
          "AbortHandle-returning async operation '" +
          op_name +
          "' must take exactly one trailing AsyncUnitCallback or AsyncStringCallback",
        ),
      )
    }
  } else if async_cb_count > 0 {
    return Err(
      make_err(
        InvalidSignature,
        self.path,
        op_line,
        op_name,
        "operation '" +
        op_name +
        "' taking an async callback must return AbortHandle",
      ),
    )
  }
  let js_binding = match js_expr {
    Some(s) =>
      if s.is_empty() {
        return Err(
          make_err(
            MissingAnnotation,
            self.path,
            op_line,
            op_name,
            "@js(...) binding expression for '" + op_name + "' cannot be empty",
          ),
        )
      } else {
        s
      }
    None =>
      return Err(
        make_err(
          MissingAnnotation,
          self.path,
          op_line,
          op_name,
          "operation '" + op_name + "' is missing required @js(\"...\") binding",
        ),
      )
  }
  Ok({
    name: op_name,
    params,
    ret: ret_ty,
    js_expr: js_binding,
    default_expr,
    line: op_line,
  })
}

///|
fn Parser::parse_interface(
  self : Parser,
  seen_ops : Map[String, Bool],
) -> Result[IdlInterface, IdlError] {
  let kw = self.advance() // consumed "interface"
  // Reject `interface mixin Name`
  match self.peek().kind {
    TIdent("mixin") => {
      let _ = self.advance()
      let mname = match self.peek().kind {
        TIdent(n) => n
        _ => "<mixin>"
      }
      return Err(
        make_err(
          UnsupportedConstruct,
          self.path,
          kw.line,
          mname,
          "interface mixin '" +
          mname +
          "' is outside the curated Selûne WebIDL subset",
        ),
      )
    }
    _ => ()
  }
  let iface_name = match self.peek().kind {
    TIdent(n) => {
      let _ = self.advance()
      n
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          self.peek().line,
          "<interface>",
          "expected interface name after 'interface'",
        ),
      )
  }
  // Reject inheritance `interface A : B`
  match self.peek().kind {
    TColon =>
      return Err(
        make_err(
          UnsupportedConstruct,
          self.path,
          self.peek().line,
          iface_name,
          "interface inheritance on '" +
          iface_name +
          "' is outside the curated Selûne WebIDL subset",
        ),
      )
    _ => ()
  }
  match self.peek().kind {
    TLBrace => {
      let _ = self.advance()
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          self.peek().line,
          iface_name,
          "expected '{' to open interface '" + iface_name + "'",
        ),
      )
  }
  let ops : Array[IdlOp] = []
  while true {
    match self.peek().kind {
      TRBrace => {
        let _ = self.advance()
        break
      }
      TEof =>
        return Err(
          make_err(
            SyntaxError,
            self.path,
            self.peek().line,
            iface_name,
            "unexpected EOF inside interface '" + iface_name + "'",
          ),
        )
      _ =>
        match self.parse_operation(iface_name, seen_ops) {
          Ok(op) => ops.push(op)
          Err(e) => return Err(e)
        }
    }
  }
  match self.peek().kind {
    TSemi => {
      let _ = self.advance()
    }
    _ =>
      return Err(
        make_err(
          SyntaxError,
          self.path,
          self.peek().line,
          iface_name,
          "expected ';' after interface '" + iface_name + "' closing '}'",
        ),
      )
  }
  Ok({ name: iface_name, ops, line: kw.line })
}

///|
/// Parses a curated Selûne WebIDL manifest string into an `IdlManifest`.
/// Fails closed with a typed `IdlError` on any unsupported WebIDL construct or syntax error.
pub fn parse_idl(
  path : String,
  source : String,
) -> Result[IdlManifest, IdlError] {
  let tokens = match tokenize(path, source) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let p : Parser = { path, tokens, pos: 0 }
  let interfaces : Array[IdlInterface] = []
  let seen_ops : Map[String, Bool] = Map([])
  while true {
    let tok = p.peek()
    match tok.kind {
      TEof => break
      TLBracket =>
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            "<extended-attribute>",
            "WebIDL extended attributes '[...]' are outside the curated Selûne WebIDL subset",
          ),
        )
      TIdent("interface") =>
        match p.parse_interface(seen_ops) {
          Ok(iface) => interfaces.push(iface)
          Err(e) => return Err(e)
        }
      TIdent("partial") => {
        let dname = match (p.peek_at(1).kind, p.peek_at(2).kind) {
          (TIdent(_), TIdent(n)) => n
          (TIdent(n), _) => n
          _ => "<partial>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "partial declaration '" +
            dname +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent("callback") => {
        let dname = match (p.peek_at(1).kind, p.peek_at(2).kind) {
          (TIdent("interface"), TIdent(n)) => n
          (TIdent(n), _) => n
          _ => "<callback>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "callback / callback interface '" +
            dname +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent("dictionary") => {
        let dname = match p.peek_at(1).kind {
          TIdent(n) => n
          _ => "<dictionary>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "dictionary '" +
            dname +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent("enum") => {
        let dname = match p.peek_at(1).kind {
          TIdent(n) => n
          _ => "<enum>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "enum '" + dname + "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent("typedef") => {
        let dname = match p.peek_at(2).kind {
          TIdent(n) => n
          _ => "<typedef>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "typedef '" +
            dname +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent("namespace") => {
        let dname = match p.peek_at(1).kind {
          TIdent(n) => n
          _ => "<namespace>"
        }
        return Err(
          make_err(
            UnsupportedConstruct,
            path,
            tok.line,
            dname,
            "namespace '" +
            dname +
            "' is outside the curated Selûne WebIDL subset",
          ),
        )
      }
      TIdent(name) =>
        match p.peek_at(1).kind {
          TIdent("includes") =>
            return Err(
              make_err(
                UnsupportedConstruct,
                path,
                tok.line,
                name,
                "'includes' mixin statement for '" +
                name +
                "' is outside the curated Selûne WebIDL subset",
              ),
            )
          _ =>
            return Err(
              make_err(
                SyntaxError,
                path,
                tok.line,
                name,
                "unexpected top-level token '" + name + "' (expected 'interface')",
              ),
            )
        }
      _ =>
        return Err(
          make_err(
            SyntaxError,
            path,
            tok.line,
            "<top-level>",
            "unexpected top-level token (expected 'interface')",
          ),
        )
    }
  }
  Ok({ path, interfaces })
}
