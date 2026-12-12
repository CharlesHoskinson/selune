///|
/// Strict Recursive-Descent Parser for MARS 1.0 (`GRAMMAR.ebnf`).
/// Enforces:
/// - Exact `mars 1.0` header (rejects unsupported versions)
/// - `module` or `delta` file structure
/// - All 5 directive forms with strict artifact SHA-256 digests and selector expansion
/// - All 8 block kinds (`requirement`, `statement`, `assumption`, `trust`,
///   `constants`, `quint`, `evidence`, `policy`) with block-kind-specific field grammars
/// - Zero trailing tokens on any directive or field line
/// - Unclosed block detection & duplicate block ID detection
/// - Canonical UTF-8 SHA-256 `row_hash` on every parsed `Block`.

///|
priv struct Parser {
  file : String
  tokens : Array[Token]
  mut pos : Int32
  diags : Array[Diagnostic]
  mut cur_block_id : String
  mut lang_version : String
}

///|
fn Parser::new(
  file : String,
  tokens : Array[Token],
  lex_diags : Array[Diagnostic],
) -> Parser {
  {
    file,
    tokens,
    pos: 0,
    diags: lex_diags.copy(),
    cur_block_id: "",
    lang_version: "1.0",
  }
}

///|
fn Parser::require_11(self : Parser, construct : String, span : Span) -> Unit {
  if self.lang_version != "1.1" {
    self.error(
      "MARS-E070",
      "construct '\{construct}' requires mars 1.1; if '\{construct}' was meant as an identifier, rename it",
      span,
      "Move the declaring module to `mars 1.1` or rename the identifier.",
    )
  }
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
fn Parser::advance(self : Parser) -> Token {
  let t = self.peek()
  if self.pos < self.tokens.length() - 1 {
    self.pos = self.pos + 1
  }
  t
}

///|
fn Parser::error(
  self : Parser,
  code : String,
  message : String,
  span : Span,
  hint : String,
) -> Unit {
  self.diags.push({
    severity: "error",
    code,
    message,
    span,
    block_id: self.cur_block_id,
    hint,
  })
}

///|
fn Parser::skip_newlines(self : Parser) -> Unit {
  for ;; {
    if self.peek().kind is Newline {
      ignore(self.advance())
    } else {
      break
    }
  }
}

///|
fn Parser::skip_to_eol(self : Parser) -> Unit {
  for ;; {
    match self.peek().kind {
      Newline | Eof => break
      _ => ignore(self.advance())
    }
  }
}

///|
/// Strictly enforce end-of-line after a directive or field line (no trailing tokens!).
fn Parser::expect_eol(self : Parser, context : String) -> Unit {
  match self.peek().kind {
    Newline => self.skip_newlines()
    Eof => ()
    _ => {
      let bad = self.peek()
      self.error(
        "E_PARSE_TRAILING_TOKEN",
        "unexpected trailing token '\{bad.lexeme}' on \{context} line",
        bad.span,
        "Remove unexpected trailing tokens before the end of the line.",
      )
      self.skip_to_eol()
      self.skip_newlines()
    }
  }
}

///|
fn Parser::match_word(self : Parser, expected : String) -> Bool {
  match self.peek().kind {
    Word(w) if w == expected => {
      ignore(self.advance())
      true
    }
    _ => false
  }
}

///|
fn Parser::expect_word(self : Parser, expected : String) -> Bool {
  if self.match_word(expected) {
    true
  } else {
    let tok = self.peek()
    self.error(
      "E_PARSE_EXPECTED_KEYWORD",
      "expected '\{expected}', found '\{tok.lexeme}'",
      tok.span,
      "Insert the keyword '\{expected}'.",
    )
    false
  }
}

///|
fn Parser::expect_id(self : Parser, label : String) -> String? {
  match self.peek().kind {
    Word(w) => {
      ignore(self.advance())
      Some(w)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_ID",
        "expected \{label} identifier, found '\{tok.lexeme}'",
        tok.span,
        "Provide a valid identifier matching [A-Za-z][A-Za-z0-9_.-]*.",
      )
      None
    }
  }
}

///|
fn Parser::expect_string(self : Parser, label : String) -> String? {
  match self.peek().kind {
    StringLit(s) | HexString(s) | EarsString(s) => {
      ignore(self.advance())
      Some(s)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_STRING",
        "expected \{label} string literal, found '\{tok.lexeme}'",
        tok.span,
        "Provide a double-quoted JSON-escaped string.",
      )
      None
    }
  }
}

///|
fn Parser::expect_digest(self : Parser) -> String? {
  match self.peek().kind {
    HexString(h) => {
      ignore(self.advance())
      Some(h)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_DIGEST",
        "expected 64-char lowercase hex sha256 digest, found '\{tok.lexeme}'",
        tok.span,
        "Provide a quoted 64-character lowercase hexadecimal SHA-256 string.",
      )
      None
    }
  }
}

///|
fn Parser::expect_ears_digest(self : Parser) -> String? {
  match self.peek().kind {
    EarsString(h) => {
      ignore(self.advance())
      Some(h)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_EARS_DIGEST",
        "expected sha256-ears-utf8-v1 digest, found '\{tok.lexeme}'",
        tok.span,
        "Provide a quoted \"sha256-ears-utf8-v1:<64-hex>\" digest.",
      )
      None
    }
  }
}

///|
fn Parser::expect_term(self : Parser, label : String) -> String? {
  match self.peek().kind {
    Term(t) => {
      ignore(self.advance())
      Some(t)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_TERM",
        "expected \{label} backtick term, found '\{tok.lexeme}'",
        tok.span,
        "Wrap the term expression in backticks (`...`).",
      )
      None
    }
  }
}

///|
fn Parser::expect_nat(self : Parser) -> String? {
  match self.peek().kind {
    Nat(n) => {
      ignore(self.advance())
      Some(n)
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_NAT",
        "expected non-negative integer, found '\{tok.lexeme}'",
        tok.span,
        "Provide an unsigned base-10 integer.",
      )
      None
    }
  }
}

///|
fn Parser::expect_punct(
  self : Parser,
  expected : TokenKind,
  sym : String,
) -> Bool {
  if self.peek().kind == expected {
    ignore(self.advance())
    true
  } else {
    let tok = self.peek()
    self.error(
      "E_PARSE_EXPECTED_PUNCT",
      "expected '\{sym}', found '\{tok.lexeme}'",
      tok.span,
      "Insert '\{sym}'.",
    )
    false
  }
}

///|
fn Parser::parse_artifact(self : Parser) -> ArtifactRef? {
  let sp = self.peek().span
  let path = match self.expect_string("artifact path") {
    Some(p) => p
    None => return None
  }
  if !self.expect_word("sha256") {
    return None
  }
  let sha = match self.expect_digest() {
    Some(d) => d
    None => return None
  }
  Some({ path, sha256: sha, span: sp, })
}

///|
fn Parser::parse_ids(self : Parser) -> Array[String] {
  let out : Array[String] = []
  match self.expect_id("list") {
    Some(first) => out.push(first)
    None => return out
  }
  for ;; {
    if self.peek().kind is Comma {
      ignore(self.advance())
      match self.expect_id("list") {
        Some(next_id) => out.push(next_id)
        None => break
      }
    } else {
      break
    }
  }
  out
}

///|
fn Parser::parse_bounds(self : Parser) -> Array[String] {
  let out : Array[String] = []
  if !self.expect_punct(LBrace, "{") {
    return out
  }
  for ;; {
    let k = match self.expect_id("bound key") {
      Some(id) => id
      None => break
    }
    if !self.expect_punct(Eq, "=") {
      break
    }
    let v = match self.expect_nat() {
      Some(n) => n
      None => break
    }
    out.push("\{k}=\{v}")
    if self.peek().kind is Comma {
      ignore(self.advance())
    } else {
      break
    }
  }
  ignore(self.expect_punct(RBrace, "}"))
  out
}

///|
fn Parser::parse_selector_raw(self : Parser) -> String? {
  match self.peek().kind {
    Range(r) => {
      ignore(self.advance())
      Some(r)
    }
    Word(base) => {
      ignore(self.advance())
      if self.peek().kind is LBrace {
        ignore(self.advance())
        let sb = StringBuilder()
        sb.write_string(base)
        sb.write_char('{')
        let mut count = 0
        for ;; {
          match self.expect_id("brace selector item") {
            Some(part) => {
              if count > 0 {
                sb.write_char(',')
              }
              sb.write_string(part)
              count = count + 1
            }
            None => break
          }
          if self.peek().kind is Comma {
            ignore(self.advance())
          } else {
            break
          }
        }
        ignore(self.expect_punct(RBrace, "}"))
        sb.write_char('}')
        Some(sb.to_string())
      } else {
        Some(base)
      }
    }
    _ => {
      let tok = self.peek()
      self.error(
        "E_PARSE_EXPECTED_SELECTOR",
        "expected selector (ID, RANGE, or brace pattern), found '\{tok.lexeme}'",
        tok.span,
        "Provide a valid source selector such as R-001, R-001..R-003, or R-010{A,B}.",
      )
      None
    }
  }
}

///|
fn Parser::parse_directive(self : Parser) -> Directive? {
  let sp = self.peek().span
  match self.peek().kind {
    Word("import") => {
      ignore(self.advance())
      let alias_name = match self.expect_id("import alias") {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      if !self.expect_word("from") {
        self.skip_to_eol()
        self.skip_newlines()
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      self.expect_eol("import directive")
      Some({
        kind: "import",
        alias_name,
        target_path: art.path,
        sha256: art.sha256,
        identities_path: "",
        identities_sha256: "",
        selectors: [],
        span: sp,
      })
    }
    Word("lean-import") => {
      ignore(self.advance())
      let alias_name = match self.expect_id("lean-import module") {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      if !self.expect_word("from") {
        self.skip_to_eol()
        self.skip_newlines()
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      self.expect_eol("lean-import directive")
      Some({
        kind: "lean-import",
        alias_name,
        target_path: art.path,
        sha256: art.sha256,
        identities_path: "",
        identities_sha256: "",
        selectors: [],
        span: sp,
      })
    }
    Word("toolchain") => {
      ignore(self.advance())
      self.require_11("toolchain", sp)
      if !self.expect_word("lean") {
        self.skip_to_eol()
        self.skip_newlines()
        return None
      }
      let tc = match self.expect_string("lean toolchain") {
        Some(s) => s
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      self.expect_eol("toolchain directive")
      Some({
        kind: "toolchain",
        alias_name: "lean",
        target_path: tc,
        sha256: "",
        identities_path: "",
        identities_sha256: "",
        selectors: [],
        span: sp,
      })
    }
    Word("ruling") => {
      ignore(self.advance())
      let alias_name = match self.expect_id("ruling ID") {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      if !self.expect_word("from") {
        self.skip_to_eol()
        self.skip_newlines()
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
      }
      self.expect_eol("ruling directive")
      Some({
        kind: "ruling",
        alias_name,
        target_path: art.path,
        sha256: art.sha256,
        identities_path: "",
        identities_sha256: "",
        selectors: [],
        span: sp,
      })
    }
    Word("source") => {
      ignore(self.advance())
      if self.match_word("drwatt") {
        let target_path = match self.expect_string("drwatt manifest path") {
          Some(p) => p
          None => {
            self.skip_to_eol()
            self.skip_newlines()
            return None
          }
        }
        let mut id_path = ""
        let mut id_sha = ""
        if self.match_word("identities") {
          match self.parse_artifact() {
            Some(art) => {
              id_path = art.path
              id_sha = art.sha256
            }
            None => {
              self.skip_to_eol()
              self.skip_newlines()
              return None
            }
          }
        }
        self.expect_eol("source drwatt directive")
        Some({
          kind: "source-drwatt",
          alias_name: "",
          target_path,
          sha256: "",
          identities_path: id_path,
          identities_sha256: id_sha,
          selectors: [],
          span: sp,
        })
      } else if self.match_word("markdown") {
        let target_path = match self.expect_string("markdown path") {
          Some(p) => p
          None => {
            self.skip_to_eol()
            self.skip_newlines()
            return None
          }
        }
        if !self.expect_word("ids") {
          self.skip_to_eol()
          self.skip_newlines()
          return None
        }
        let expanded_selectors : Array[String] = []
        for ;; {
          let sel_sp = self.peek().span
          match self.parse_selector_raw() {
            Some(raw_sel) => {
              let exp = expand_selector(raw_sel)
              if exp.is_empty() {
                self.error(
                  "E_PARSE_INVALID_SELECTOR",
                  "invalid selector '\{raw_sel}'",
                  sel_sp,
                  "Ranges must share prefix & decimal width and be non-decreasing.",
                )
              } else {
                for item in exp {
                  expanded_selectors.push(item)
                }
              }
            }
            None => break
          }
          if self.peek().kind is Comma {
            ignore(self.advance())
          } else {
            break
          }
        }
        self.expect_eol("source markdown directive")
        Some({
          kind: "source-markdown",
          alias_name: "",
          target_path,
          sha256: "",
          identities_path: "",
          identities_sha256: "",
          selectors: expanded_selectors,
          span: sp,
        })
      } else {
        let tok = self.peek()
        self.error(
          "E_PARSE_SOURCE_KIND",
          "expected 'drwatt' or 'markdown' after 'source', found '\{tok.lexeme}'",
          tok.span,
          "Use `source drwatt \"...\"` or `source markdown \"...\" ids ...`.",
        )
        self.skip_to_eol()
        self.skip_newlines()
        None
      }
    }
    _ => None
  }
}

///|
fn is_impl_proof_lane_word(w : String) -> Bool {
  w == "lean_bv_decide" ||
  w == "llvm_ct_smt" ||
  w == "cbmc" ||
  w == "binsec_rel" ||
  w == "cryptoline" ||
  w == "saw"
}

///|
fn is_blank_str(s : String) -> Bool {
  for ch in s {
    if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' {
      return false
    }
  }
  true
}

///|
fn Parser::parse_impl_proof_field(
  self : Parser,
  lane : String,
  sp : Span,
) -> FieldEntry? {
  match self.peek().kind {
    Term(_) => {
      let term = match self.expect_term(lane + " proof target") {
        Some(t) => t
        None => return None
      }
      let inner = if term.length() >= 2 &&
        term.has_prefix("`") &&
        term.has_suffix("`") {
        term[1:term.length() - 1].to_owned()
      } else {
        term
      }
      if is_blank_str(inner) {
        self.error(
          "E_PARSE_PROOF",
          "implementation proof lane '\{lane}' requires a non-empty target term",
          sp,
          "Use `proof \{lane} `<target>` receipt \"<path>\" sha256 \"<64-hex>\"`.",
        )
        return None
      }
      if !self.match_word("receipt") && !self.match_word("from") {
        let bad = self.peek()
        self.error(
          "E_PARSE_PROOF",
          "expected 'receipt' or 'from' after 'proof \{lane}' target, found '\{bad.lexeme}'",
          bad.span,
          "Pin an artifact receipt: `proof \{lane} `<target>` receipt \"<path>\" sha256 \"<64-hex>\"`.",
        )
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => return None
      }
      if is_blank_str(art.path) {
        self.error(
          "E_PARSE_PROOF",
          "implementation proof lane '\{lane}' artifact path cannot be empty",
          art.span,
          "Provide a non-empty relative path before `sha256`.",
        )
        return None
      }
      Some({
        key: "proof",
        raw_args: [lane, term, "artifact", art.path, "sha256", art.sha256],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    StringLit(_) | HexString(_) | EarsString(_) => {
      let art = match self.parse_artifact() {
        Some(a) => a
        None => return None
      }
      if is_blank_str(art.path) {
        self.error(
          "E_PARSE_PROOF",
          "implementation proof lane '\{lane}' artifact path cannot be empty",
          art.span,
          "Provide a non-empty relative path before `sha256`.",
        )
        return None
      }
      let target = if self.match_word("symbol") {
        match self.expect_string(lane + " symbol") {
          Some(sym) =>
            if is_blank_str(sym) {
              self.error(
                "E_PARSE_PROOF",
                "implementation proof lane '\{lane}' symbol cannot be empty",
                sp,
                "Provide a non-empty symbol name after `symbol`.",
              )
              return None
            } else {
              sym
            }
          None => return None
        }
      } else if self.match_word("target") {
        match self.expect_term(lane + " target") {
          Some(t) => t
          None => return None
        }
      } else {
        art.path
      }
      Some({
        key: "proof",
        raw_args: [lane, target, "artifact", art.path, "sha256", art.sha256],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      let bad = self.peek()
      self.error(
        "E_PARSE_PROOF",
        "expected backtick target or pinned artifact path after 'proof \{lane}', found '\{bad.lexeme}'",
        bad.span,
        "Use `proof \{lane} `<target>` receipt \"<path>\" sha256 \"<64-hex>\"` or `proof \{lane} \"<path>\" sha256 \"<64-hex>\" [symbol \"<sym>\"]`.",
      )
      None
    }
  }
}

///|
fn is_block_keyword(w : String) -> Bool {
  w == "requirement" ||
  w == "statement" ||
  w == "assumption" ||
  w == "trust" ||
  w == "constants" ||
  w == "quint" ||
  w == "evidence" ||
  w == "policy"
}

///|
fn Parser::parse_common_or_shared_field(
  self : Parser,
  allow_trace : Bool,
  allow_cover : Bool,
  allow_subject : Bool,
  allow_error : Bool,
  allow_model : Bool,
) -> FieldEntry? {
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Ext(ext_key) => {
      ignore(self.advance())
      match self.expect_string("extension value") {
        Some(v) =>
          Some({
            key: ext_key,
            raw_args: [v],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("note") => {
      ignore(self.advance())
      match self.expect_string("note") {
        Some(v) =>
          Some({
            key: "note",
            raw_args: [v],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("trace") if allow_trace => {
      ignore(self.advance())
      match self.expect_string("trace") {
        Some(v) =>
          Some({
            key: "trace",
            raw_args: [v],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("pin") if allow_trace => {
      ignore(self.advance())
      let first_id = match self.expect_id("pin") {
        Some(id) => id
        None => return None
      }
      if first_id == "file" && self.peek().kind is Eq {
        ignore(self.advance())
        let path = match self.expect_string("pin file path") {
          Some(p) => p
          None => return None
        }
        if !self.expect_word("sha256") {
          return None
        }
        if self.peek().kind is Eq {
          ignore(self.advance())
        }
        let sha = match self.expect_digest() {
          Some(d) => d
          None => return None
        }
        if !self.expect_word("symbol") {
          return None
        }
        if self.peek().kind is Eq {
          ignore(self.advance())
        }
        let sym = match self.expect_string("pin symbol") {
          Some(s) => s
          None => return None
        }
        let cp_args : Array[String] = [path, sha, "symbol", sym]
        if self.match_word("receipt-input-sha256") {
          if self.peek().kind is Eq {
            ignore(self.advance())
          }
          let rsha = match self.expect_digest() {
            Some(d) => d
            None => return None
          }
          cp_args.push("receipt-input-sha256")
          cp_args.push(rsha)
        }
        Some({
          key: "code_pin",
          raw_args: cp_args,
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        match self.expect_string("pin value") {
          Some(v) =>
            Some({
              key: "pin",
              raw_args: [first_id, v],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      }
    }
    Word("also-read") if allow_trace => {
      ignore(self.advance())
      match
        (self.expect_id("also-read"), self.expect_string("also-read value")) {
        (Some(id), Some(v)) =>
          Some({
            key: "also-read",
            raw_args: [id, v],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        _ => None
      }
    }
    Word("covers") if allow_cover => {
      ignore(self.advance())
      match self.peek().kind {
        StringLit(_) | HexString(_) | EarsString(_) => {
          let uid = match self.expect_string("covers uid") {
            Some(u) => u
            None => return None
          }
          if !self.expect_word("digest") {
            return None
          }
          let dig = match self.expect_ears_digest() {
            Some(d) => d
            None => return None
          }
          Some({
            key: "covers",
            raw_args: [uid, "digest", dig],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        }
        _ => {
          let ids = self.parse_ids()
          Some({
            key: "covers",
            raw_args: ids,
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        }
      }
    }
    Word("subject") if allow_subject => {
      ignore(self.advance())
      let name = match self.expect_id("subject") {
        Some(n) => n
        None => return None
      }
      if !self.expect_punct(Colon, ":") {
        return None
      }
      let ty = match self.expect_term("subject type") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "subject",
        raw_args: [name, ty],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("error") if allow_error => {
      ignore(self.advance())
      if self.match_word("exact") {
        Some({
          key: "error",
          raw_args: ["exact"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("negligible") {
        Some({
          key: "error",
          raw_args: ["negligible"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("bounded") {
        let bound_term = match self.expect_term("error bound") {
          Some(t) => t
          None => return None
        }
        if self.match_word("bits") {
          Some({
            key: "error",
            raw_args: ["bounded", bound_term, "bits"],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        } else if self.match_word("probability") {
          Some({
            key: "error",
            raw_args: ["bounded", bound_term, "probability"],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        } else {
          let bad = self.peek()
          self.error(
            "E_PARSE_ERROR_UNIT",
            "expected 'bits' or 'probability', found '\{bad.lexeme}'",
            bad.span,
            "Specify 'bits' or 'probability' after `error bounded <term>`.",
          )
          None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_ERROR_KIND",
          "expected 'exact', 'negligible', or 'bounded', found '\{bad.lexeme}'",
          bad.span,
          "Use `error exact`, `error negligible`, or `error bounded <term> bits|probability`.",
        )
        None
      }
    }
    Word("checks") if allow_model => {
      ignore(self.advance())
      Some({
        key: "checks",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("witness") if allow_model => {
      ignore(self.advance())
      match self.expect_id("witness") {
        Some(id) =>
          Some({
            key: "witness",
            raw_args: [id],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("state-constraint") if allow_model => {
      ignore(self.advance())
      match self.expect_id("state-constraint") {
        Some(id) =>
          Some({
            key: "state-constraint",
            raw_args: [id],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("mode") if allow_model => {
      ignore(self.advance())
      if self.match_word("bounded") {
        Some({
          key: "mode",
          raw_args: ["bounded"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("exhaustive") {
        Some({
          key: "mode",
          raw_args: ["exhaustive"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("simulation") {
        Some({
          key: "mode",
          raw_args: ["simulation"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_MODE",
          "expected 'bounded', 'exhaustive', or 'simulation', found '\{bad.lexeme}'",
          bad.span,
          "Use a valid model-checking mode.",
        )
        None
      }
    }
    Word("bounds") if allow_model => {
      ignore(self.advance())
      Some({
        key: "bounds",
        raw_args: self.parse_bounds(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => None
  }
}

///|
fn Parser::parse_req_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(true, true, true, true, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("status") => {
      ignore(self.advance())
      if self.match_word("open") {
        Some({
          key: "status",
          raw_args: ["open"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("signature") {
        Some({
          key: "status",
          raw_args: ["signature"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("stubbed") {
        Some({
          key: "status",
          raw_args: ["stubbed"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("blocked") {
        match self.expect_string("blocked reason") {
          Some(r) =>
            Some({
              key: "status",
              raw_args: ["blocked", r],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_STATUS",
          "invalid requirement status '\{bad.lexeme}'",
          bad.span,
          "Use open, signature, stubbed, or blocked \"reason\".",
        )
        None
      }
    }
    Word("priority") => {
      ignore(self.advance())
      if self.match_word("MUST") {
        Some({
          key: "priority",
          raw_args: ["MUST"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("SHOULD") {
        Some({
          key: "priority",
          raw_args: ["SHOULD"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("MAY") {
        Some({
          key: "priority",
          raw_args: ["MAY"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_PRIORITY",
          "invalid priority '\{bad.lexeme}'",
          bad.span,
          "Use MUST, SHOULD, or MAY.",
        )
        None
      }
    }
    Word("role") => {
      ignore(self.advance())
      if self.expect_word("gap") {
        Some({
          key: "role",
          raw_args: ["gap"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        None
      }
    }
    Word("owner") => {
      ignore(self.advance())
      if self.match_word("unset") {
        Some({
          key: "owner",
          raw_args: ["unset"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        match self.expect_string("owner") {
          Some(o) =>
            Some({
              key: "owner",
              raw_args: [o],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      }
    }
    Word("due") => {
      ignore(self.advance())
      if self.match_word("unset") {
        Some({
          key: "due",
          raw_args: ["unset"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        match self.peek().kind {
          Date(d) => {
            ignore(self.advance())
            Some({
              key: "due",
              raw_args: [d],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          }
          _ => {
            let bad = self.peek()
            self.error(
              "E_PARSE_DUE",
              "expected YYYY-MM-DD date or 'unset', found '\{bad.lexeme}'",
              bad.span,
              "Use YYYY-MM-DD or unset.",
            )
            None
          }
        }
      }
    }
    Word("scope") => {
      ignore(self.advance())
      if self.match_word("model") {
        Some({
          key: "scope",
          raw_args: ["model"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("implementation") {
        Some({
          key: "scope",
          raw_args: ["implementation"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_SCOPE",
          "expected 'model' or 'implementation', found '\{bad.lexeme}'",
          bad.span,
          "Use `scope model` or `scope implementation`.",
        )
        None
      }
    }
    Word("grade") => {
      ignore(self.advance())
      if self.match_word("KNOWN") {
        Some({
          key: "grade",
          raw_args: ["KNOWN"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("NEW-ROUTINE") {
        Some({
          key: "grade",
          raw_args: ["NEW-ROUTINE"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("NEW-PLAUSIBLE") {
        Some({
          key: "grade",
          raw_args: ["NEW-PLAUSIBLE"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("OPEN-HARD") {
        Some({
          key: "grade",
          raw_args: ["OPEN-HARD"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_GRADE",
          "invalid grade '\{bad.lexeme}'",
          bad.span,
          "Use KNOWN, NEW-ROUTINE, NEW-PLAUSIBLE, or OPEN-HARD.",
        )
        None
      }
    }
    Word("fidelity") => {
      ignore(self.advance())
      if self.match_word("exact") {
        Some({
          key: "fidelity",
          raw_args: ["exact"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("equivalent") {
        match self.expect_string("fidelity reason") {
          Some(s) =>
            Some({
              key: "fidelity",
              raw_args: ["equivalent", s],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else if self.match_word("strengthened") {
        match self.expect_string("fidelity reason") {
          Some(s) =>
            Some({
              key: "fidelity",
              raw_args: ["strengthened", s],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else if self.match_word("weakened") {
        match self.expect_string("fidelity reason") {
          Some(s) =>
            Some({
              key: "fidelity",
              raw_args: ["weakened", s],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_FIDELITY",
          "invalid fidelity '\{bad.lexeme}'",
          bad.span,
          "Use exact, or equivalent|strengthened|weakened \"reason\".",
        )
        None
      }
    }
    Word("GIVEN") => {
      ignore(self.advance())
      Some({
        key: "GIVEN",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("USES") => {
      ignore(self.advance())
      if self.match_word("ANY") {
        self.require_11("USES ANY", sp)
        let members = self.parse_ids()
        if members.length() < 2 {
          self.error(
            "E_PARSE_USES_ANY", "USES ANY requires at least two distinct members",
            sp, "Use `USES ANY A, B` with at least two members.",
          )
        }
        Some({
          key: "USES_ANY",
          raw_args: members,
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        Some({
          key: "USES",
          raw_args: self.parse_ids(),
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      }
    }
    Word("universes") => {
      ignore(self.advance())
      self.require_11("universes", sp)
      Some({
        key: "universes",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("sanity") => {
      ignore(self.advance())
      self.require_11("sanity", sp)
      let sname = match self.expect_id("sanity name") {
        Some(i) => i
        None => return None
      }
      if !self.expect_punct(Colon, ":") {
        return None
      }
      let prop = match self.expect_term("sanity proposition") {
        Some(t) => t
        None => return None
      }
      if self.match_word("proof") {
        if !self.expect_word("lean") {
          return None
        }
        match self.expect_term("sanity proof declaration") {
          Some(d) =>
            Some({
              key: "sanity",
              raw_args: [sname, prop, "lean", d],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else if self.match_word("by") {
        self.error(
          "E_PARSE_SANITY_TACTIC", "sanity binding must name a Lean declaration; a tactic is a syntax error",
          sp, "Use `sanity NAME : `prop` proof lean `Decl``.",
        )
        None
      } else {
        Some({
          key: "sanity",
          raw_args: [sname, prop],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      }
    }
    Word("rebinds") => {
      ignore(self.advance())
      let src_id = match self.expect_id("rebinds source") {
        Some(i) => i
        None => return None
      }
      if !self.expect_word("to") {
        return None
      }
      let dst_id = match self.peek().kind {
        Term(t) => {
          ignore(self.advance())
          self.require_11("rebinds to term", sp)
          t
        }
        _ =>
          match self.expect_id("rebinds target") {
            Some(i) => i
            None => return None
          }
      }
      let reason = match self.expect_string("rebinds reason") {
        Some(r) => r
        None => return None
      }
      Some({
        key: "rebinds",
        raw_args: [src_id, dst_id, reason],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("FOR") => {
      ignore(self.advance())
      let args : Array[String] = []
      if self.match_word("ALL") {
        args.push("ALL")
        match self.expect_id("quantifier var") {
          Some(v) => args.push(v)
          None => return None
        }
        if !self.expect_punct(Colon, ":") {
          return None
        }
        match self.expect_term("quantifier type") {
          Some(t) => args.push(t)
          None => return None
        }
      } else if self.match_word("SOME") {
        args.push("SOME")
        match self.expect_id("quantifier var") {
          Some(v) => args.push(v)
          None => return None
        }
        if !self.expect_punct(Colon, ":") {
          return None
        }
        match self.expect_term("quantifier type") {
          Some(t) => args.push(t)
          None => return None
        }
        if self.match_word("INEFFECTIVE") {
          args.push("INEFFECTIVE")
        } else if self.expect_punct(ColonEq, ":=") {
          match self.expect_term("witness term") {
            Some(wt) => args.push(wt)
            None => return None
          }
          if self.match_word("EFFECTIVE") {
            args.push("EFFECTIVE")
          } else if self.match_word("EXPLICIT") {
            args.push("EXPLICIT")
          } else {
            let bad = self.peek()
            self.error(
              "E_PARSE_QUANT",
              "expected EFFECTIVE or EXPLICIT, found '\{bad.lexeme}'",
              bad.span,
              "Add EFFECTIVE or EXPLICIT after `:= <term>`.",
            )
            return None
          }
        } else {
          return None
        }
      } else if self.match_word("EVENTUALLY") || self.match_word("FREQUENTLY") {
        let qk = self.tokens[self.pos - 1].lexeme
        args.push(qk)
        match self.expect_id("temporal var") {
          Some(v) => args.push(v)
          None => return None
        }
        if !self.expect_punct(Colon, ":") {
          return None
        }
        match self.expect_term("temporal type") {
          Some(t) => args.push(t)
          None => return None
        }
        if !self.expect_word("IN") {
          return None
        }
        match self.expect_term("temporal domain") {
          Some(d) => args.push(d)
          None => return None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_QUANT",
          "invalid FOR quantifier '\{bad.lexeme}'",
          bad.span,
          "Use ALL, SOME, EVENTUALLY, or FREQUENTLY.",
        )
        return None
      }
      Some({
        key: "FOR",
        raw_args: args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("WHERE") => {
      ignore(self.advance())
      let name = match self.expect_id("WHERE premise") {
        Some(n) => n
        None => return None
      }
      if !self.expect_punct(Colon, ":") {
        return None
      }
      let term = match self.expect_term("WHERE predicate") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "WHERE",
        raw_args: [name, term],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("THE") => {
      ignore(self.advance())
      let subj = match self.expect_term("THE subject") {
        Some(t) => t
        None => return None
      }
      if !self.expect_word("SHALL") {
        return None
      }
      let args : Array[String] = [subj, "SHALL"]
      if self.match_word("PROVE") ||
        self.match_word("REFUTE") ||
        self.match_word("ACCEPT") ||
        self.match_word("CERTIFY") {
        let verb = self.tokens[self.pos - 1].lexeme
        args.push(verb)
        match self.peek().kind {
          Term(t) => {
            ignore(self.advance())
            args.push(t)
            args.push("form:term")
          }
          StringLit(s) | HexString(s) | EarsString(s) => {
            ignore(self.advance())
            args.push(s)
            args.push("form:string")
          }
          _ => {
            let bad = self.peek()
            self.error(
              "E_PARSE_OBJECT",
              "expected term or string after '\{verb}', found '\{bad.lexeme}'",
              bad.span,
              "Provide a backtick term or quoted string.",
            )
            return None
          }
        }
      } else if self.match_word("REFUSE") {
        args.push("REFUSE")
        match self.peek().kind {
          Term(t) => {
            ignore(self.advance())
            args.push(t)
            if self.match_word("ONLY") {
              args.push("ONLY")
            }
            args.push("form:term")
          }
          StringLit(s) | HexString(s) | EarsString(s) => {
            ignore(self.advance())
            args.push(s)
            if self.match_word("ONLY") {
              args.push("ONLY")
            }
            args.push("form:string")
          }
          _ => {
            let bad = self.peek()
            self.error(
              "E_PARSE_OBJECT",
              "expected term or string after REFUSE, found '\{bad.lexeme}'",
              bad.span,
              "Provide a backtick term or quoted string.",
            )
            return None
          }
        }
      } else if self.match_word("DEFINE") {
        args.push("DEFINE")
        if self.match_word("STRUCTURE") {
          args.push("STRUCTURE")
        } else {
          if self.match_word("INSTANCE") {
            args.push("INSTANCE")
          }
          if !self.expect_punct(Colon, ":") {
            return None
          }
          match self.expect_term("DEFINE type") {
            Some(ty) => args.push(ty)
            None => return None
          }
          if self.peek().kind is ColonEq {
            ignore(self.advance())
            match self.expect_term("DEFINE body") {
              Some(b) => {
                args.push(":=")
                args.push(b)
              }
              None => return None
            }
          }
        }
        args.push("form:define")
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_VERB",
          "expected PROVE, REFUTE, ACCEPT, CERTIFY, REFUSE, or DEFINE, found '\{bad.lexeme}'",
          bad.span,
          "Use a valid normative verb after SHALL.",
        )
        return None
      }
      Some({
        key: "THE",
        raw_args: args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("FIELD") => {
      ignore(self.advance())
      let lhs = match self.expect_term("FIELD name") {
        Some(t) => t
        None => return None
      }
      if !self.expect_punct(Colon, ":") {
        return None
      }
      let rhs = match self.expect_term("FIELD type") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "FIELD",
        raw_args: [lhs, rhs],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("LAW") => {
      ignore(self.advance())
      let lhs = match self.expect_term("LAW name") {
        Some(t) => t
        None => return None
      }
      if !self.expect_punct(Colon, ":") {
        return None
      }
      let rhs = match self.expect_term("LAW proposition") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "LAW",
        raw_args: [lhs, rhs],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("USING") => {
      ignore(self.advance())
      if !self.expect_word("ONLY") {
        return None
      }
      if !self.expect_punct(LBrace, "{") {
        return None
      }
      let ids : Array[String] = if self.peek().kind is RBrace {
        []
      } else {
        self.parse_ids()
      }
      ignore(self.expect_punct(RBrace, "}"))
      Some({
        key: "USING",
        raw_args: ids,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("BY") => {
      ignore(self.advance())
      if self.match_word("KERNEL") {
        Some({
          key: "BY",
          raw_args: ["KERNEL"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("COMPILER") {
        Some({
          key: "BY",
          raw_args: ["COMPILER"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("CHECKER") {
        let checker_t = match self.expect_term("CHECKER term") {
          Some(t) => t
          None => return None
        }
        if !self.expect_word("SOUND") {
          return None
        }
        let sound_t = match self.expect_term("SOUND theorem") {
          Some(t) => t
          None => return None
        }
        if !self.expect_word("ON") {
          return None
        }
        let on_path = match self.expect_string("ON artifact path") {
          Some(s) => s
          None => return None
        }
        if !self.expect_word("SHA256") {
          return None
        }
        let sha = match self.expect_digest() {
          Some(d) => d
          None => return None
        }
        Some({
          key: "BY",
          raw_args: [
            "CHECKER", checker_t, "SOUND", sound_t, "ON", on_path, "SHA256", sha,
          ],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_BY",
          "expected KERNEL, COMPILER, or CHECKER, found '\{bad.lexeme}'",
          bad.span,
          "Use BY KERNEL, BY COMPILER, or BY CHECKER ...",
        )
        None
      }
    }
    Word("conclusion") => {
      ignore(self.advance())
      match self.expect_term("conclusion") {
        Some(t) =>
          Some({
            key: "conclusion",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("intent") => {
      ignore(self.advance())
      match self.expect_string("intent") {
        Some(s) =>
          Some({
            key: "intent",
            raw_args: [s],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("proof") => {
      ignore(self.advance())
      let direction = if self.match_word("PROVE") {
        "PROVE"
      } else if self.match_word("REFUTE") {
        "REFUTE"
      } else {
        ""
      }
      if direction != "" {
        self.require_11("proof direction", sp)
      }
      if self.match_word("lean") {
        match self.expect_term("lean proof") {
          Some(t) =>
            Some({
              key: "proof",
              raw_args: if direction == "" {
                ["lean", t]
              } else {
                [direction, "lean", t]
              },
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else if self.match_word("veil") {
        let term = match self.expect_term("veil proof") {
          Some(t) => t
          None => return None
        }
        if !self.expect_word("from") || !self.expect_word("quint") {
          return None
        }
        let qid = match self.expect_id("quint block") {
          Some(q) => q
          None => return None
        }
        if !self.expect_word("invariant") {
          return None
        }
        let inv = match self.expect_id("invariant") {
          Some(iv) => iv
          None => return None
        }
        Some({
          key: "proof",
          raw_args: ["veil", term, "from", "quint", qid, "invariant", inv],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        match self.peek().kind {
          Word(lane) if is_impl_proof_lane_word(lane) => {
            ignore(self.advance())
            self.parse_impl_proof_field(lane, sp)
          }
          _ => {
            let bad = self.peek()
            self.error(
              "E_PARSE_PROOF",
              "expected 'lean', 'veil', or implementation proof lane after 'proof', found '\{bad.lexeme}'",
              bad.span,
              "Use `proof lean <term>`, `proof veil <term> from quint <id> invariant <id>`, or `proof <lean_bv_decide|llvm_ct_smt|cbmc|binsec_rel|cryptoline|saw> <target|path> ... sha256 \"<64-hex>\"`.",
            )
            None
          }
        }
      }
    }
    Word("trust") => {
      ignore(self.advance())
      Some({
        key: "trust",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("witness") => {
      ignore(self.advance())
      match self.expect_term("witness") {
        Some(t) =>
          Some({
            key: "witness",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("drop") => {
      ignore(self.advance())
      let prem = match self.expect_id("drop premise") {
        Some(p) => p
        None => return None
      }
      let term = match self.expect_term("drop witness") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "drop",
        raw_args: [prem, term],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("trivial") => {
      ignore(self.advance())
      match self.expect_string("trivial reason") {
        Some(s) =>
          Some({
            key: "trivial",
            raw_args: [s],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("waiver") => {
      ignore(self.advance())
      match self.expect_id("waiver") {
        Some(w) =>
          Some({
            key: "waiver",
            raw_args: [w],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("gap-waiver") => {
      ignore(self.advance())
      match self.peek().kind {
        StringLit(s) => {
          ignore(self.advance())
          Some({
            key: "gap-waiver",
            raw_args: [s],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        }
        _ =>
          match self.expect_id("gap-waiver") {
            Some(w) =>
              Some({
                key: "gap-waiver",
                raw_args: [w],
                raw_tokens: [],
                token_kinds: [],
                span: sp,
              })
            None => None
          }
      }
    }
    Word("code_pin") => {
      ignore(self.advance())
      let path = if self.match_word("file") {
        if self.peek().kind is Eq {
          ignore(self.advance())
        }
        match self.expect_string("code_pin file path") {
          Some(p) => p
          None => return None
        }
      } else {
        match self.expect_string("code_pin file path") {
          Some(p) => p
          None => return None
        }
      }
      if !self.expect_word("sha256") {
        return None
      }
      if self.peek().kind is Eq {
        ignore(self.advance())
      }
      let sha = match self.expect_digest() {
        Some(d) => d
        None => return None
      }
      if !self.expect_word("symbol") {
        return None
      }
      if self.peek().kind is Eq {
        ignore(self.advance())
      }
      let sym = match self.expect_string("code_pin symbol") {
        Some(s) => s
        None => return None
      }
      let cp_args : Array[String] = [path, sha, "symbol", sym]
      if self.match_word("receipt-input-sha256") {
        if self.peek().kind is Eq {
          ignore(self.advance())
        }
        let rsha = match self.expect_digest() {
          Some(d) => d
          None => return None
        }
        cp_args.push("receipt-input-sha256")
        cp_args.push(rsha)
      }
      Some({
        key: "code_pin",
        raw_args: cp_args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in requirement block",
        sp,
        "Check allowed requirement fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_statement_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(true, true, true, true, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("status") => {
      ignore(self.advance())
      if self.match_word("open") ||
        self.match_word("claimed") ||
        self.match_word("assumed") ||
        self.match_word("proved") ||
        self.match_word("refuted") {
        Some({
          key: "status",
          raw_args: [self.tokens[self.pos - 1].lexeme],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_STATUS",
          "invalid statement status '\{bad.lexeme}'",
          bad.span,
          "Use open, claimed, assumed, proved, or refuted.",
        )
        None
      }
    }
    Word("lean") => {
      ignore(self.advance())
      match self.expect_term("lean statement") {
        Some(t) =>
          Some({
            key: "lean",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("universes") => {
      ignore(self.advance())
      self.require_11("universes", sp)
      Some({
        key: "universes",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("proof") => {
      ignore(self.advance())
      let direction = if self.match_word("PROVE") {
        "PROVE"
      } else if self.match_word("REFUTE") {
        "REFUTE"
      } else {
        ""
      }
      if direction != "" {
        self.require_11("proof direction", sp)
      }
      if self.match_word("lean") {
        match self.expect_term("lean proof") {
          Some(t) =>
            Some({
              key: "proof",
              raw_args: if direction == "" {
                ["lean", t]
              } else {
                [direction, "lean", t]
              },
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else {
        match self.peek().kind {
          Word(lane) if is_impl_proof_lane_word(lane) => {
            ignore(self.advance())
            self.parse_impl_proof_field(lane, sp)
          }
          _ => {
            let bad = self.peek()
            self.error(
              "E_PARSE_PROOF",
              "expected 'lean' or implementation proof lane after 'proof', found '\{bad.lexeme}'",
              bad.span,
              "Use `proof lean <term>` or `proof <lean_bv_decide|llvm_ct_smt|cbmc|binsec_rel|cryptoline|saw> <target|path> ... sha256 \"<64-hex>\"`.",
            )
            None
          }
        }
      }
    }
    Word("trust") => {
      ignore(self.advance())
      Some({
        key: "trust",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("witness") => {
      ignore(self.advance())
      match self.expect_term("witness") {
        Some(t) =>
          Some({
            key: "witness",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("drop") => {
      ignore(self.advance())
      let prem = match self.expect_id("drop premise") {
        Some(p) => p
        None => return None
      }
      let term = match self.expect_term("drop witness") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "drop",
        raw_args: [prem, term],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in statement block",
        sp,
        "Check allowed statement fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_assumption_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(true, false, true, true, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("cites") => {
      ignore(self.advance())
      let work = match self.expect_string("cites work") {
        Some(s) => s
        None => return None
      }
      if !self.expect_word("version") {
        return None
      }
      let ver = match self.expect_string("cites version") {
        Some(s) => s
        None => return None
      }
      if !self.expect_word("theorem") {
        return None
      }
      let thm = match self.expect_string("cites theorem") {
        Some(s) => s
        None => return None
      }
      if !self.expect_word("proposition") {
        return None
      }
      let prop = match self.expect_term("cites proposition") {
        Some(t) => t
        None => return None
      }
      Some({
        key: "cites",
        raw_args: [work, ver, thm, prop],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("instantiation") => {
      ignore(self.advance())
      match self.expect_id("instantiation") {
        Some(id) =>
          Some({
            key: "instantiation",
            raw_args: [id],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in assumption block",
        sp,
        "Check allowed assumption fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_trust_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(false, false, false, false, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("admits") => {
      ignore(self.advance())
      Some({
        key: "admits",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("smt") => {
      ignore(self.advance())
      let solver = match self.expect_id("smt solver") {
        Some(s) => s
        None => return None
      }
      let ver = match self.expect_string("smt version") {
        Some(v) => v
        None => return None
      }
      if self.match_word("trusted") {
        Some({
          key: "smt",
          raw_args: [solver, ver, "trusted"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else if self.match_word("replayed") {
        Some({
          key: "smt",
          raw_args: [solver, ver, "replayed"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_SMT_MODE",
          "expected 'trusted' or 'replayed', found '\{bad.lexeme}'",
          bad.span,
          "Specify 'trusted' or 'replayed' after smt version.",
        )
        None
      }
    }
    Word("model-checker") => {
      ignore(self.advance())
      let mc = match self.expect_id("model-checker") {
        Some(s) => s
        None => return None
      }
      let ver = match self.expect_string("model-checker version") {
        Some(v) => v
        None => return None
      }
      if !self.expect_word("bounded") {
        return None
      }
      let args : Array[String] = [mc, ver, "bounded"]
      for b in self.parse_bounds() {
        args.push(b)
      }
      Some({
        key: "model-checker",
        raw_args: args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("compiler") => {
      ignore(self.advance())
      if self.expect_word("native_decide") {
        Some({
          key: "compiler",
          raw_args: ["native_decide"],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        None
      }
    }
    Word("axiom") => {
      ignore(self.advance())
      match self.expect_term("axiom") {
        Some(t) =>
          Some({
            key: "axiom",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("flag") => {
      ignore(self.advance())
      if self.match_word("extern") ||
        self.match_word("implemented_by") ||
        self.match_word("unsafe") ||
        self.match_word("partial") {
        let fk = self.tokens[self.pos - 1].lexeme
        match self.expect_term("flag target") {
          Some(t) =>
            Some({
              key: "flag",
              raw_args: [fk, t],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_FLAG",
          "invalid trust flag kind '\{bad.lexeme}'",
          bad.span,
          "Use extern, implemented_by, unsafe, or partial.",
        )
        None
      }
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in trust block",
        sp,
        "Check allowed trust fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_constants_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(false, false, false, false, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("extract") => {
      ignore(self.advance())
      let cid = match self.expect_id("constant") {
        Some(c) => c
        None => return None
      }
      if !self.expect_word("from") {
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => return None
      }
      Some({
        key: "extract",
        raw_args: [cid, art.path, art.sha256],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("math") => {
      ignore(self.advance())
      let nums : Array[String] = []
      match self.expect_nat() {
        Some(n) => nums.push(n)
        None => return None
      }
      for ;; {
        if self.peek().kind is Comma {
          ignore(self.advance())
          match self.expect_nat() {
            Some(n) => nums.push(n)
            None => break
          }
        } else {
          break
        }
      }
      Some({
        key: "math",
        raw_args: nums,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in constants block",
        sp,
        "Use `extract <id> from <artifact>`, `math <naturals>`, `note`, or an extension.",
      )
      None
    }
  }
}

///|
fn Parser::parse_quint_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(false, false, false, false, true) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("file") | Word("ir") | Word("proofs") => {
      let k = tok.lexeme
      ignore(self.advance())
      match self.parse_artifact() {
        Some(art) =>
          Some({
            key: k,
            raw_args: [art.path, art.sha256],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("main") => {
      ignore(self.advance())
      match self.expect_id("quint main module") {
        Some(m) =>
          Some({
            key: "main",
            raw_args: [m],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("version") => {
      ignore(self.advance())
      match self.expect_string("quint version") {
        Some(v) =>
          Some({
            key: "version",
            raw_args: [v],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("models") => {
      ignore(self.advance())
      match (self.expect_id("invariant"), self.expect_id("requirement")) {
        (Some(inv), Some(req)) =>
          Some({
            key: "models",
            raw_args: [inv, req],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        _ => None
      }
    }
    Word("conjunction") => {
      ignore(self.advance())
      let target = match self.expect_id("conjunction invariant") {
        Some(id) => id
        None => return None
      }
      if !self.expect_punct(Eq, "=") {
        return None
      }
      let args : Array[String] = [target]
      for m in self.parse_ids() {
        args.push(m)
      }
      Some({
        key: "conjunction",
        raw_args: args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("mutant") => {
      ignore(self.advance())
      let label = match self.expect_string("mutant label") {
        Some(s) => s
        None => return None
      }
      let mut mut_main = ""
      if self.match_word("main") {
        match self.expect_id("mutant main module") {
          Some(m) => mut_main = m
          None => return None
        }
      }
      if !self.expect_word("file") {
        return None
      }
      let art = match self.parse_artifact() {
        Some(a) => a
        None => return None
      }
      if mut_main == "" && self.match_word("main") {
        match self.expect_id("mutant main module") {
          Some(m) => mut_main = m
          None => return None
        }
      }
      if !self.expect_word("expect") || !self.expect_word("violates") {
        return None
      }
      let args : Array[String] = [label, art.path, art.sha256]
      if mut_main != "" {
        args.push("main")
        args.push(mut_main)
      }
      args.push("violates")
      for inv in self.parse_ids() {
        args.push(inv)
      }
      Some({
        key: "mutant",
        raw_args: args,
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in quint block",
        sp,
        "Check allowed quint block fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_evidence_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(true, true, false, false, true) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("kind") => {
      ignore(self.advance())
      match self.peek().kind {
        Word(k) if k == "model-check" ||
          k == "simulation" ||
          k == "test" ||
          k == "key-check" ||
          k == "lab-run" ||
          k == "counterexample" ||
          k == "conformance" ||
          is_impl_proof_lane_word(k) => {
          ignore(self.advance())
          Some({
            key: "kind",
            raw_args: [k],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        }
        Ext(ext_k) => {
          ignore(self.advance())
          Some({
            key: "kind",
            raw_args: [ext_k],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        }
        _ => {
          let bad = self.peek()
          self.error(
            "E_PARSE_EVIDENCE_KIND",
            "invalid evidence kind '\{bad.lexeme}'",
            bad.span,
            "Use model-check, simulation, test, key-check, lab-run, counterexample, conformance, lean_bv_decide, llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw, or x-*.*.",
          )
          None
        }
      }
    }
    Word("label") => {
      ignore(self.advance())
      if self.match_word("measured") ||
        self.match_word("derived") ||
        self.match_word("design") ||
        self.match_word("historical") {
        Some({
          key: "label",
          raw_args: [self.tokens[self.pos - 1].lexeme],
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_EVIDENCE_LABEL",
          "invalid evidence label '\{bad.lexeme}'",
          bad.span,
          "Use measured, derived, design, or historical.",
        )
        None
      }
    }
    Word("tool") => {
      ignore(self.advance())
      match self.expect_id("tool") {
        Some(t) =>
          Some({
            key: "tool",
            raw_args: [t],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("backs") => {
      ignore(self.advance())
      Some({
        key: "backs",
        raw_args: self.parse_ids(),
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("file") => {
      ignore(self.advance())
      match self.parse_artifact() {
        Some(art) =>
          if is_blank_str(art.path) {
            self.error(
              "E_PARSE_ARTIFACT_PATH",
              "evidence artifact path cannot be empty",
              art.span,
              "Provide a non-empty relative path before `sha256`.",
            )
            None
          } else {
            Some({
              key: "file",
              raw_args: [art.path, art.sha256],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          }
        None => None
      }
    }
    Word("receipt") => {
      ignore(self.advance())
      let art = match self.parse_artifact() {
        Some(a) => a
        None => return None
      }
      if !self.expect_word("tree") {
        return None
      }
      let tree_str = match self.expect_string("tree digest") {
        Some(s) => s
        None => return None
      }
      Some({
        key: "receipt",
        raw_args: [art.path, art.sha256, "tree", tree_str],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    Word("refutes") => {
      ignore(self.advance())
      match self.expect_id("refutes target") {
        Some(id) =>
          Some({
            key: "refutes",
            raw_args: [id],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("itf") => {
      ignore(self.advance())
      match self.parse_artifact() {
        Some(art) =>
          Some({
            key: "itf",
            raw_args: [art.path, art.sha256],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        None => None
      }
    }
    Word("conforms") => {
      ignore(self.advance())
      let qid = match self.expect_id("conforms model") {
        Some(id) => id
        None => return None
      }
      if !self.expect_word("trace-dir") {
        return None
      }
      let trace_dir = match self.expect_string("trace-dir") {
        Some(s) => s
        None => return None
      }
      if !self.expect_word("runner") {
        return None
      }
      let runner = match self.expect_string("runner") {
        Some(s) => s
        None => return None
      }
      Some({
        key: "conforms",
        raw_args: [qid, "trace-dir", trace_dir, "runner", runner],
        raw_tokens: [],
        token_kinds: [],
        span: sp,
      })
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in evidence block",
        sp,
        "Check allowed evidence block fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn Parser::parse_policy_field(self : Parser) -> FieldEntry? {
  match self.parse_common_or_shared_field(false, false, false, false, false) {
    Some(f) => return Some(f)
    None => ()
  }
  let tok = self.peek()
  let sp = tok.span
  match tok.kind {
    Word("THE") => {
      ignore(self.advance())
      if !self.expect_word("MODULE") || !self.expect_word("SHALL") {
        return None
      }
      if self.peek().kind is Word("DEPEND") {
        ignore(self.advance())
        if !self.expect_word("ONLY") || !self.expect_word("ON") {
          return None
        }
        self.require_11("DEPEND ONLY ON", sp)
        let names = self.parse_ids()
        let args : Array[String] = ["MODULE", "SHALL", "DEPEND", "ONLY", "ON"]
        for n in names {
          args.push(n)
        }
        args.push("form:policy")
        return Some({
          key: "THE",
          raw_args: args,
          raw_tokens: [],
          token_kinds: [],
          span: sp,
        })
      }
      if !self.expect_word("NOT") {
        return None
      }
      if self.match_word("USE") {
        match self.expect_term("forbidden symbol") {
          Some(t) =>
            Some({
              key: "THE",
              raw_args: ["MODULE", "SHALL", "NOT", "USE", t, "form:policy"],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else if self.match_word("DECLARE") {
        if self.expect_word("axioms") {
          Some({
            key: "THE",
            raw_args: [
              "MODULE", "SHALL", "NOT", "DECLARE", "axioms", "form:policy",
            ],
            raw_tokens: [],
            token_kinds: [],
            span: sp,
          })
        } else {
          None
        }
      } else if self.match_word("DEPEND") {
        if !self.expect_word("ON") {
          return None
        }
        match self.expect_term("forbidden dependency") {
          Some(t) =>
            Some({
              key: "THE",
              raw_args: [
                "MODULE", "SHALL", "NOT", "DEPEND", "ON", t, "form:policy",
              ],
              raw_tokens: [],
              token_kinds: [],
              span: sp,
            })
          None => None
        }
      } else {
        let bad = self.peek()
        self.error(
          "E_PARSE_POLICY",
          "expected USE, DECLARE, or DEPEND after NOT, found '\{bad.lexeme}'",
          bad.span,
          "Use USE <term>, DECLARE axioms, or DEPEND ON <term>.",
        )
        None
      }
    }
    _ => {
      self.error(
        "E_PARSE_UNKNOWN_FIELD",
        "unexpected field '\{tok.lexeme}' in policy block",
        sp,
        "Check allowed policy fields in MARS 1.0 grammar.",
      )
      None
    }
  }
}

///|
fn extract_line_tokens(
  tokens : Array[Token],
  start_idx : Int32,
  end_idx : Int32,
) -> (Array[String], Array[String]) {
  let vals : Array[String] = []
  let kinds : Array[String] = []
  let limit = if end_idx < tokens.length() { end_idx } else { tokens.length() }
  for i = start_idx; i < limit; i = i + 1 {
    match tokens[i].kind {
      Newline | Eof => break
      Word(w)
      | Ext(w)
      | Range(w)
      | Semver(w)
      | Date(w)
      | Nat(w)
      | VersionNum(w) => {
        vals.push(w)
        kinds.push("word")
      }
      StringLit(s) | HexString(s) | EarsString(s) => {
        vals.push(s)
        kinds.push("string")
      }
      Term(t) => {
        vals.push(t)
        kinds.push("term")
      }
      Colon => {
        vals.push(":")
        kinds.push("punct")
      }
      Comma => {
        vals.push(",")
        kinds.push("punct")
      }
      LBrace => {
        vals.push("{")
        kinds.push("punct")
      }
      RBrace => {
        vals.push("}")
        kinds.push("punct")
      }
      Eq => {
        vals.push("=")
        kinds.push("punct")
      }
      ColonEq => {
        // Match reference lexer which emits `:` and `=` as separate punct tokens.
        vals.push(":")
        kinds.push("punct")
        vals.push("=")
        kinds.push("punct")
      }
    }
  }
  (vals, kinds)
}

///|
fn Parser::parse_block(self : Parser) -> Block? {
  let kind_tok = self.peek()
  let kind = match kind_tok.kind {
    Word(w) if is_block_keyword(w) => {
      ignore(self.advance())
      w
    }
    _ => return None
  }
  let sp = kind_tok.span
  let id = match self.expect_id("\{kind} block") {
    Some(i) => i
    None => {
      self.skip_to_eol()
      self.skip_newlines()
      return None
    }
  }
  let prev_bid = self.cur_block_id
  self.cur_block_id = id
  let title = match self.peek().kind {
    StringLit(s) | HexString(s) | EarsString(s) => {
      ignore(self.advance())
      s
    }
    _ => ""
  }
  ignore(self.expect_punct(Colon, ":"))
  self.expect_eol("\{kind} heading")

  let fields : Array[FieldEntry] = []
  let mut closed = false
  for ;; {
    self.skip_newlines()
    match self.peek().kind {
      Eof => break
      Word("end") => {
        ignore(self.advance())
        self.expect_eol("block end")
        closed = true
        break
      }
      _ => {
        let line_start = self.pos
        let field_opt = match kind {
          "requirement" => self.parse_req_field()
          "statement" => self.parse_statement_field()
          "assumption" => self.parse_assumption_field()
          "trust" => self.parse_trust_field()
          "constants" => self.parse_constants_field()
          "quint" => self.parse_quint_field()
          "evidence" => self.parse_evidence_field()
          "policy" => self.parse_policy_field()
          _ => None
        }
        let line_end = self.pos
        match field_opt {
          Some(f) => {
            let (raw_tokens, token_kinds) = extract_line_tokens(
              self.tokens,
              line_start + 1,
              line_end,
            )
            fields.push({ ..f, raw_tokens, token_kinds, })
            self.expect_eol("\{kind}.\{f.key} field")
          }
          None => {
            self.skip_to_eol()
            self.skip_newlines()
          }
        }
      }
    }
  }

  if !closed {
    self.error(
      "E_PARSE_UNCLOSED_BLOCK",
      "unclosed \{kind} block '\{id}' (missing 'end')",
      sp,
      "Terminate block '\{id}' with an `end` line.",
    )
  }
  self.cur_block_id = prev_bid

  let draft : Block = { kind, id, title, fields, row_hash: "", span: sp, }
  let hash = canonical_row_hash(draft)
  Some({ ..draft, row_hash: hash, })
}

///|
fn is_delta_section_word(w : String) -> Bool {
  w == "ADDED" || w == "MODIFIED" || w == "REMOVED" || w == "RENAMED"
}

///|
fn Parser::parse_delta_file(self : Parser) -> (String, Array[DeltaItem]) {
  ignore(self.advance()) // consume `delta`
  let name = match self.expect_id("delta") {
    Some(n) => n
    None => ""
  }
  ignore(self.expect_punct(Colon, ":"))
  self.expect_eol("delta header")

  let items : Array[DeltaItem] = []
  let mut closed = false
  let mut saw_section = false
  for ;; {
    self.skip_newlines()
    match self.peek().kind {
      Eof => break
      Word("end") => {
        ignore(self.advance())
        self.expect_eol("delta end")
        closed = true
        break
      }
      Word("ADDED") => {
        saw_section = true
        let sec_sp = self.peek().span
        ignore(self.advance())
        self.expect_eol("ADDED section")
        let mut count = 0
        for ;; {
          self.skip_newlines()
          match self.peek().kind {
            Word(w) if is_block_keyword(w) =>
              match self.parse_block() {
                Some(blk) => {
                  items.push({
                    section: "ADDED",
                    block: Some(blk),
                    target_id: blk.id,
                    reason: "",
                    successor: "",
                    rename_to: "",
                    auth_id: "",
                    auth_sha256: "",
                    span: blk.span,
                  })
                  count = count + 1
                }
                None => break
              }
            _ => break
          }
        }
        if count == 0 {
          self.error(
            "E_PARSE_EMPTY_DELTA_SECTION", "ADDED section must contain at least one block",
            sec_sp, "Add one or more blocks under ADDED.",
          )
        }
      }
      Word("MODIFIED") => {
        saw_section = true
        let sec_sp = self.peek().span
        ignore(self.advance())
        self.expect_eol("MODIFIED section")
        let mut count = 0
        for ;; {
          self.skip_newlines()
          match self.peek().kind {
            Word(w) if is_block_keyword(w) =>
              match self.parse_block() {
                Some(blk) => {
                  self.skip_newlines()
                  let mut auth_id = ""
                  let mut auth_sha = ""
                  if self.match_word("authorized-by") {
                    match self.expect_id("authorized-by ruling") {
                      Some(aid) => auth_id = aid
                      None => ()
                    }
                    if self.expect_word("sha256") {
                      match self.expect_digest() {
                        Some(d) => auth_sha = d
                        None => ()
                      }
                    }
                    self.expect_eol("authorized-by")
                  }
                  items.push({
                    section: "MODIFIED",
                    block: Some(blk),
                    target_id: blk.id,
                    reason: "",
                    successor: "",
                    rename_to: "",
                    auth_id,
                    auth_sha256: auth_sha,
                    span: blk.span,
                  })
                  count = count + 1
                }
                None => break
              }
            _ => break
          }
        }
        if count == 0 {
          self.error(
            "E_PARSE_EMPTY_DELTA_SECTION", "MODIFIED section must contain at least one block",
            sec_sp, "Add one or more modified blocks under MODIFIED.",
          )
        }
      }
      Word("REMOVED") => {
        saw_section = true
        let sec_sp = self.peek().span
        ignore(self.advance())
        self.expect_eol("REMOVED section")
        let mut count = 0
        for ;; {
          self.skip_newlines()
          match self.peek().kind {
            Word(w) if w != "end" && !is_delta_section_word(w) => {
              let item_sp = self.peek().span
              ignore(self.advance())
              let mut reason = ""
              let mut successor = ""
              if self.match_word("reason") {
                match self.expect_string("removal reason") {
                  Some(r) => reason = r
                  None => ()
                }
              } else if self.match_word("successor") {
                match self.expect_id("successor") {
                  Some(s) => successor = s
                  None => ()
                }
              } else {
                let bad = self.peek()
                self.error(
                  "E_PARSE_REMOVED_CLAUSE",
                  "expected 'reason' or 'successor' after removed ID '\{w}', found '\{bad.lexeme}'",
                  bad.span,
                  "Provide `reason \"...\"` or `successor <id>`.",
                )
              }
              self.expect_eol("REMOVED entry")
              items.push({
                section: "REMOVED",
                block: None,
                target_id: w,
                reason,
                successor,
                rename_to: "",
                auth_id: "",
                auth_sha256: "",
                span: item_sp,
              })
              count = count + 1
            }
            _ => break
          }
        }
        if count == 0 {
          self.error(
            "E_PARSE_EMPTY_DELTA_SECTION", "REMOVED section must contain at least one entry",
            sec_sp, "Add one or more `<id> reason \"...\"` or `<id> successor <id>` lines.",
          )
        }
      }
      Word("RENAMED") => {
        saw_section = true
        let sec_sp = self.peek().span
        ignore(self.advance())
        self.expect_eol("RENAMED section")
        let mut count = 0
        for ;; {
          self.skip_newlines()
          match self.peek().kind {
            Word(w) if w != "end" && !is_delta_section_word(w) => {
              let item_sp = self.peek().span
              ignore(self.advance())
              let mut rename_to = ""
              if self.expect_word("to") {
                match self.expect_id("rename target") {
                  Some(dst) => rename_to = dst
                  None => ()
                }
              }
              self.expect_eol("RENAMED entry")
              items.push({
                section: "RENAMED",
                block: None,
                target_id: w,
                reason: "",
                successor: "",
                rename_to,
                auth_id: "",
                auth_sha256: "",
                span: item_sp,
              })
              count = count + 1
            }
            _ => break
          }
        }
        if count == 0 {
          self.error(
            "E_PARSE_EMPTY_DELTA_SECTION", "RENAMED section must contain at least one entry",
            sec_sp, "Add one or more `<old_id> to <new_id>` lines.",
          )
        }
      }
      _ => {
        let bad = self.peek()
        self.error(
          "E_PARSE_DELTA_SECTION",
          "unexpected token '\{bad.lexeme}' inside delta file",
          bad.span,
          "Expected ADDED, MODIFIED, REMOVED, RENAMED, or end.",
        )
        self.skip_to_eol()
        self.skip_newlines()
      }
    }
  }
  if !saw_section {
    self.error(
      "E_PARSE_EMPTY_DELTA",
      "delta file must contain at least one section",
      Span::new(self.file, 1, 1),
      "Add an ADDED, MODIFIED, REMOVED, or RENAMED section before `end`.",
    )
  }
  if !closed {
    self.error(
      "E_PARSE_UNCLOSED_DELTA",
      "unclosed delta '\{name}' (missing 'end')",
      Span::new(self.file, 1, 1),
      "Terminate the delta file with an `end` line.",
    )
  }
  (name, items)
}

///|
/// Parse a complete MARS 1.0 source file into `MarsDocument` (never panics;
/// records all lexical and grammatical errors in `doc.diagnostics`).
pub fn parse_mars(file : String, source : String) -> MarsDocument {
  let src_sha = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode(source)),
  )
  let (tokens, lex_diags) = lex_mars(file, source)
  let p = Parser::new(file, tokens, lex_diags)
  p.skip_newlines()

  // 1. Mandatory `mars 1.0` header
  let mut lang_version = ""
  if p.expect_word("mars") {
    match p.peek().kind {
      VersionNum(v) => {
        lang_version = v
        let vsp = p.peek().span
        ignore(p.advance())
        if v != "1.0" && v != "1.1" {
          p.error(
            "E_PARSE_UNSUPPORTED_VERSION",
            "unsupported MARS language version '\{v}'; expected '1.0' or '1.1'",
            vsp,
            "Begin the file with `mars 1.0`.",
          )
        }
      }
      Semver(v) => {
        lang_version = v
        let vsp = p.peek().span
        ignore(p.advance())
        p.error(
          "E_PARSE_UNSUPPORTED_VERSION",
          "unsupported MARS language version '\{v}'; expected '1.0' or '1.1'",
          vsp,
          "Begin the file with `mars 1.0`.",
        )
      }
      _ => {
        let bad = p.peek()
        p.error(
          "E_PARSE_MISSING_VERSION",
          "expected '1.0' or '1.1' after 'mars', found '\{bad.lexeme}'",
          bad.span,
          "Begin the file with `mars 1.0`.",
        )
      }
    }
    p.expect_eol("mars header")
    p.lang_version = lang_version
  } else {
    p.skip_to_eol()
    p.skip_newlines()
  }

  p.skip_newlines()

  // 2. Branch on `delta` vs `module`
  if p.peek().kind == Word("delta") {
    let (delta_name, delta_items) = p.parse_delta_file()
    p.skip_newlines()
    if !(p.peek().kind is Eof) {
      let bad = p.peek()
      p.error(
        "E_PARSE_TRAILING_TOPLEVEL",
        "unexpected token '\{bad.lexeme}' after delta end",
        bad.span,
        "Remove trailing content after the closing `end`.",
      )
    }
    return {
      lang_version,
      is_delta: true,
      name: delta_name,
      version: "",
      source_sha256: src_sha,
      directives: [],
      blocks: [],
      delta_items,
      diagnostics: p.diags,
    }
  }

  // `module <id> version <SEMVER>`
  let mut mod_name = ""
  let mut mod_version = ""
  if p.expect_word("module") {
    match p.expect_id("module") {
      Some(n) => mod_name = n
      None => ()
    }
    if p.expect_word("version") {
      match p.peek().kind {
        Semver(sv) => {
          mod_version = sv
          ignore(p.advance())
        }
        _ => {
          let bad = p.peek()
          p.error(
            "E_PARSE_EXPECTED_SEMVER",
            "expected semantic version MAJOR.MINOR.PATCH, found '\{bad.lexeme}'",
            bad.span,
            "Provide a SemVer such as `1.0.0`.",
          )
        }
      }
    }
    p.expect_eol("module header")
  } else {
    p.skip_to_eol()
    p.skip_newlines()
  }

  // 3. Directives
  let directives : Array[Directive] = []
  for ;; {
    p.skip_newlines()
    match p.peek().kind {
      Word("import")
      | Word("lean-import")
      | Word("source")
      | Word("ruling")
      | Word("toolchain") =>
        match p.parse_directive() {
          Some(d) => directives.push(d)
          None => ()
        }
      _ => break
    }
  }

  // 4. Blocks (with strict duplicate block ID detection!)
  let blocks : Array[Block] = []
  let seen_ids : Map[String, Span] = Map([])
  for ;; {
    p.skip_newlines()
    match p.peek().kind {
      Eof => break
      Word(w) if is_block_keyword(w) =>
        match p.parse_block() {
          Some(blk) => {
            match seen_ids.get(blk.id) {
              Some(prev_sp) =>
                p.diags.push({
                  severity: "error",
                  code: "E_PARSE_DUPLICATE_BLOCK_ID",
                  message: "duplicate block ID '\{blk.id}' (first declared at line \{prev_sp.line})",
                  span: blk.span,
                  block_id: blk.id,
                  hint: "Give every block in a module a unique local ID.",
                })
              None => seen_ids[blk.id] = blk.span
            }
            blocks.push(blk)
          }
          None => ()
        }
      _ => {
        let bad = p.peek()
        p.error(
          "E_PARSE_UNEXPECTED_TOPLEVEL",
          "unexpected top-level token '\{bad.lexeme}'",
          bad.span,
          "Expected a block keyword (requirement, statement, assumption, trust, constants, quint, evidence, policy).",
        )
        p.skip_to_eol()
        p.skip_newlines()
      }
    }
  }

  {
    lang_version,
    is_delta: false,
    name: mod_name,
    version: mod_version,
    source_sha256: src_sha,
    directives,
    blocks,
    delta_items: [],
    diagnostics: p.diags,
  }
}
