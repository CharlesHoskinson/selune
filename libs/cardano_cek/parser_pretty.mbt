///|
/// Pure MoonBit UPLC text lexer, parser (with Name -> 1-based DeBruijn conversion),
/// and Plutus conformance pretty-printer.

///|
priv enum TokenKind {
  LParen
  RParen
  LBracket
  RBracket
  Dot
  Comma
  UnitLit
  Number(String)
  ByteStr(Bytes)
  StrLit(String)
  Ident(String)
  Eof
  LexError(String)
}

///|
priv struct Lexer {
  bytes : Bytes
  mut pos : Int
}

///|
fn is_ws(b : Int) -> Bool {
  b == 32 || b == 9 || b == 10 || b == 13
}

///|
fn is_digit(b : Int) -> Bool {
  b >= 48 && b <= 57
}

///|
fn is_alpha(b : Int) -> Bool {
  (b >= 65 && b <= 90) || (b >= 97 && b <= 122)
}

///|
fn hex_nibble(b : Int) -> Int? {
  if b >= 48 && b <= 57 {
    Some(b - 48)
  } else if b >= 65 && b <= 70 {
    Some(b - 55)
  } else if b >= 97 && b <= 102 {
    Some(b - 87)
  } else {
    None
  }
}

///|
fn is_ident_continue(b : Int) -> Bool {
  is_alpha(b) || is_digit(b) || b == 95 || b == 39 || b == 45
}

///|
fn Lexer::skip_ws(self : Lexer) -> Unit {
  let n = self.bytes.length()
  while self.pos < n {
    let b = self.bytes[self.pos].to_int() & 0xff
    if is_ws(b) {
      self.pos = self.pos + 1
    } else if b == 45 &&
      self.pos + 1 < n &&
      (self.bytes[self.pos + 1].to_int() & 0xff) == 45 {
      self.pos = self.pos + 2
      while self.pos < n && (self.bytes[self.pos].to_int() & 0xff) != 10 {
        self.pos = self.pos + 1
      }
    } else {
      break
    }
  }
}

///|
fn bytes_slice_to_ascii(bytes : Bytes, start : Int, end : Int) -> String {
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    let b = bytes[i].to_int() & 0xff
    if b <= 0x7f {
      sb.write_char(Int::unsafe_to_char(b))
    } else {
      sb.write_char('?')
    }
  }
  sb.to_string()
}

///|
fn named_escape_byte(name : String) -> Int? {
  match name {
    "NUL" => Some(0)
    "SOH" => Some(1)
    "STX" => Some(2)
    "ETX" => Some(3)
    "EOT" => Some(4)
    "ENQ" => Some(5)
    "ACK" => Some(6)
    "BEL" => Some(7)
    "BS" => Some(8)
    "HT" => Some(9)
    "LF" => Some(10)
    "VT" => Some(11)
    "FF" => Some(12)
    "CR" => Some(13)
    "SO" => Some(14)
    "SI" => Some(15)
    "DLE" => Some(16)
    "DC1" => Some(17)
    "DC2" => Some(18)
    "DC3" => Some(19)
    "DC4" => Some(20)
    "NAK" => Some(21)
    "SYN" => Some(22)
    "ETB" => Some(23)
    "CAN" => Some(24)
    "EM" => Some(25)
    "SUB" => Some(26)
    "ESC" => Some(27)
    "FS" => Some(28)
    "GS" => Some(29)
    "RS" => Some(30)
    "US" => Some(31)
    "SP" => Some(32)
    "DEL" => Some(0x7f)
    _ => None
  }
}

///|
fn push_unicode_scalar(raw : Array[Byte], cp : Int) -> Bool {
  if cp < 0 || cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff) {
    return false
  }
  for eb in @utf8.encode(Int::unsafe_to_char(cp).to_string()) {
    raw.push(eb)
  }
  true
}

///|
fn Lexer::read_string(self : Lexer) -> TokenKind {
  let raw : Array[Byte] = []
  let n = self.bytes.length()
  while self.pos < n {
    let b = self.bytes[self.pos].to_int() & 0xff
    if b == 34 {
      self.pos = self.pos + 1
      try {
        return StrLit(strict_utf8_decode(Bytes::from_array(raw)))
      } catch {
        Syntax(e) => return LexError(e)
        FreeVar(_, m) => return LexError(m)
      }
    } else if b == 92 {
      self.pos = self.pos + 1
      if self.pos >= n {
        return LexError("unterminated escape sequence in string literal")
      }
      let esc = self.bytes[self.pos].to_int() & 0xff
      self.pos = self.pos + 1
      match esc {
        92 => raw.push((92).to_byte())
        34 => raw.push((34).to_byte())
        39 => raw.push((39).to_byte())
        110 => raw.push((10).to_byte())
        116 => raw.push((9).to_byte())
        114 => raw.push((13).to_byte())
        97 => raw.push((7).to_byte())
        98 => raw.push((8).to_byte())
        102 => raw.push((12).to_byte())
        118 => raw.push((11).to_byte())
        38 => ()
        120 => {
          let mut val = 0
          let mut count = 0
          while self.pos < n {
            match hex_nibble(self.bytes[self.pos].to_int() & 0xff) {
              Some(d) => {
                val = (val << 4) | d
                if val > 0x10ffff {
                  return LexError("\\x escape exceeds Unicode scalar range")
                }
                self.pos = self.pos + 1
                count = count + 1
              }
              None => break
            }
          }
          if count == 0 || !push_unicode_scalar(raw, val) {
            return LexError("invalid \\x escape in string literal")
          }
        }
        111 => {
          let mut val = 0
          let mut count = 0
          while self.pos < n {
            let ob = self.bytes[self.pos].to_int() & 0xff
            if ob >= 48 && ob <= 55 {
              val = (val << 3) | (ob - 48)
              if val > 0x10ffff {
                return LexError("\\o escape exceeds Unicode scalar range")
              }
              self.pos = self.pos + 1
              count = count + 1
            } else {
              break
            }
          }
          if count == 0 || !push_unicode_scalar(raw, val) {
            return LexError("invalid \\o escape in string literal")
          }
        }
        117 => {
          let mut val = 0
          let mut count = 0
          while self.pos < n && count < 4 {
            match hex_nibble(self.bytes[self.pos].to_int() & 0xff) {
              Some(d) => {
                val = (val << 4) | d
                self.pos = self.pos + 1
                count = count + 1
              }
              None => break
            }
          }
          if count == 0 || !push_unicode_scalar(raw, val) {
            return LexError("invalid \\u escape in string literal")
          }
        }
        _ =>
          if is_digit(esc) {
            let mut cp = esc - 48
            while self.pos < n && is_digit(self.bytes[self.pos].to_int() & 0xff) {
              cp = cp * 10 + ((self.bytes[self.pos].to_int() & 0xff) - 48)
              if cp > 0x10ffff {
                return LexError("decimal escape exceeds Unicode scalar range")
              }
              self.pos = self.pos + 1
            }
            if !push_unicode_scalar(raw, cp) {
              return LexError("invalid decimal escape in string literal")
            }
          } else if is_alpha(esc) {
            let start = self.pos - 1
            let mut matched : (Int, Int)? = None
            if start + 3 <= n {
              match
                named_escape_byte(bytes_slice_to_ascii(self.bytes, start, start + 3)) {
                Some(code) => matched = Some((code, 2))
                None => ()
              }
            }
            if matched is None && start + 2 <= n {
              match
                named_escape_byte(bytes_slice_to_ascii(self.bytes, start, start + 2)) {
                Some(code) => matched = Some((code, 1))
                None => ()
              }
            }
            match matched {
              Some((code, extra)) => {
                self.pos = self.pos + extra
                raw.push(code.to_byte())
              }
              None => return LexError("unknown named escape in string literal")
            }
          } else {
            return LexError("unknown escape sequence in string literal")
          }
      }
    } else {
      raw.push(b.to_byte())
      self.pos = self.pos + 1
    }
  }
  LexError("unterminated string literal")
}

///|
fn Lexer::next_token(self : Lexer) -> TokenKind {
  self.skip_ws()
  let n = self.bytes.length()
  if self.pos >= n {
    return Eof
  }
  let c = self.bytes[self.pos].to_int() & 0xff
  self.pos = self.pos + 1
  match c {
    40 =>
      if self.pos < n && (self.bytes[self.pos].to_int() & 0xff) == 41 {
        self.pos = self.pos + 1
        UnitLit
      } else {
        LParen
      }
    41 => RParen
    91 => LBracket
    93 => RBracket
    46 => Dot
    44 => Comma
    34 => self.read_string()
    35 => {
      let start = self.pos
      while self.pos < n {
        match hex_nibble(self.bytes[self.pos].to_int() & 0xff) {
          Some(_) => self.pos = self.pos + 1
          None => break
        }
      }
      let hex_len = self.pos - start
      if hex_len % 2 != 0 {
        return LexError("bytestring literal must have even hex length")
      }
      let out = Array::makei(hex_len / 2, fn(i) {
        let hi = hex_nibble(self.bytes[start + i * 2].to_int() & 0xff).unwrap()
        let lo = hex_nibble(self.bytes[start + i * 2 + 1].to_int() & 0xff).unwrap()
        ((hi << 4) | lo).to_byte()
      })
      ByteStr(Bytes::from_array(out))
    }
    _ =>
      if is_digit(c) {
        let start = self.pos - 1
        while self.pos < n && is_digit(self.bytes[self.pos].to_int() & 0xff) {
          self.pos = self.pos + 1
        }
        Number(bytes_slice_to_ascii(self.bytes, start, self.pos))
      } else if c == 45 || c == 43 {
        let start = self.pos - 1
        if self.pos < n && is_digit(self.bytes[self.pos].to_int() & 0xff) {
          while self.pos < n && is_digit(self.bytes[self.pos].to_int() & 0xff) {
            self.pos = self.pos + 1
          }
          Number(bytes_slice_to_ascii(self.bytes, start, self.pos))
        } else {
          while self.pos < n &&
                is_ident_continue(self.bytes[self.pos].to_int() & 0xff) {
            self.pos = self.pos + 1
          }
          Ident(bytes_slice_to_ascii(self.bytes, start, self.pos))
        }
      } else if is_alpha(c) || c == 95 {
        let start = self.pos - 1
        while self.pos < n &&
              is_ident_continue(self.bytes[self.pos].to_int() & 0xff) {
          self.pos = self.pos + 1
        }
        Ident(bytes_slice_to_ascii(self.bytes, start, self.pos))
      } else {
        LexError("unexpected character in UPLC input")
      }
  }
}

///|
let k_max_parse_depth : Int = 512

///|
priv struct Parser {
  variant : BuiltinVariant
  lexer : Lexer
  mut cur : TokenKind
  scopes : Array[String]
  mut version : Version
  mut depth : Int32
}

///|
fn Parser::advance(self : Parser) -> Unit {
  self.cur = self.lexer.next_token()
}

///|
fn Parser::enter_depth(self : Parser) -> Unit raise CodecErr {
  if self.depth >= k_max_parse_depth {
    codec_err("UPLC parser recursion depth exceeds limit")
  }
  self.depth = self.depth + 1
}

///|
fn Parser::leave_depth(self : Parser) -> Unit {
  self.depth = self.depth - 1
}

///|
fn Parser::is_before_v1_1_0(self : Parser) -> Bool {
  self.version.major < 1U ||
  (self.version.major == 1U && self.version.minor < 1U)
}

///|
fn Parser::lookup_debruijn(self : Parser, name : String) -> Int? {
  let mut i = self.scopes.length() - 1
  let mut idx = 1
  while i >= 0 {
    if self.scopes[i] == name {
      return Some(idx)
    }
    i = i - 1
    idx = idx + 1
  }
  None
}

///|
fn parse_decimal_bigint(s : String) -> BigInt raise CodecErr {
  if s.length() == 0 {
    codec_err("empty integer literal")
  }
  let mut start = 0
  let mut neg = false
  if s[0] == '-' {
    neg = true
    start = 1
  } else if s[0] == '+' {
    start = 1
  }
  if start >= s.length() {
    codec_err("invalid integer literal: " + s)
  }
  let ten = @bigint.BigInt::from_int(10)
  let mut acc = k_bigint_zero
  for i = start; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      codec_err("invalid digit in integer literal: " + s)
    }
    acc = acc * ten + @bigint.BigInt::from_int(ch - 48)
  }
  if neg { -acc } else { acc }
}

///|
fn parse_uint_decimal(s : String) -> UInt raise CodecErr {
  if s.length() == 0 {
    codec_err("empty uint literal")
  }
  let max_u = 4294967295U
  let mut acc = 0U
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      codec_err("invalid unsigned integer: " + s)
    }
    let d = (ch - 48).reinterpret_as_uint()
    if acc > (max_u - d) / 10U {
      codec_err("unsigned integer overflows u32: " + s)
    }
    acc = acc * 10U + d
  }
  acc
}

///|
fn parse_uint64_decimal(s : String) -> UInt64 raise CodecErr {
  if s.length() == 0 {
    codec_err("empty uint64 literal")
  }
  let max_u64 = 18446744073709551615UL
  let mut acc = 0UL
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      codec_err("invalid u64 integer: " + s)
    }
    let d = (ch - 48).to_uint64()
    if acc > (max_u64 - d) / 10UL {
      codec_err("unsigned integer overflows u64: " + s)
    }
    acc = acc * 10UL + d
  }
  acc
}

///|
fn Parser::expect_ident(self : Parser) -> String raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    Ident(s) => {
      self.advance()
      s
    }
    _ => codec_err("expected identifier")
  }
}

///|
fn Parser::expect_keyword(self : Parser, kw : String) -> Unit raise CodecErr {
  let s = self.expect_ident()
  if s != kw {
    codec_err("expected keyword '" + kw + "', got '" + s + "'")
  }
}

///|
fn Parser::expect_lparen(self : Parser) -> Unit raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    LParen => self.advance()
    _ => codec_err("expected '('")
  }
}

///|
fn Parser::expect_rparen(self : Parser) -> Unit raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    RParen => self.advance()
    _ => codec_err("expected ')'")
  }
}

///|
fn Parser::expect_lbracket(self : Parser) -> Unit raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    LBracket => self.advance()
    _ => codec_err("expected '['")
  }
}

///|
fn Parser::expect_comma(self : Parser) -> Unit raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    Comma => self.advance()
    _ => codec_err("expected ','")
  }
}

///|
fn Parser::expect_dot(self : Parser) -> Unit raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    Dot => self.advance()
    _ => codec_err("expected '.'")
  }
}

///|
fn Parser::expect_number(self : Parser) -> String raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    Number(s) => {
      self.advance()
      s
    }
    _ => codec_err("expected number")
  }
}

///|
fn Parser::expect_bytestring(self : Parser) -> Bytes raise CodecErr {
  match self.cur {
    LexError(e) => codec_err(e)
    ByteStr(bs) => {
      self.advance()
      bs
    }
    _ => codec_err("expected #bytestring")
  }
}

///|
fn[T] Parser::parse_bracket_seq(
  self : Parser,
  item_fn : (Parser) -> T raise CodecErr,
) -> Array[T] raise CodecErr {
  self.expect_lbracket()
  let items : Array[T] = []
  while true {
    match self.cur {
      RBracket => {
        self.advance()
        return items
      }
      Eof => codec_err("unexpected EOF inside '[...]'")
      LexError(e) => codec_err(e)
      _ => {
        items.push(item_fn(self))
        match self.cur {
          Comma => self.advance()
          _ => ()
        }
      }
    }
  }
  items
}

///|
fn Parser::parse_type(self : Parser) -> PlutusType raise CodecErr {
  self.enter_depth()
  errdefer self.leave_depth()
  let res = match self.cur {
    LexError(e) => codec_err(e)
    Ident(name) => {
      self.advance()
      match name {
        "integer" => PlutusType::Integer
        "bytestring" => PlutusType::ByteString
        "string" => PlutusType::String
        "bool" => PlutusType::Bool
        "unit" => PlutusType::Unit
        "data" => PlutusType::Data
        "value" => PlutusType::Value
        "bls12_381_G1_element" => PlutusType::Bls12_381_G1_Element
        "bls12_381_G2_element" => PlutusType::Bls12_381_G2_Element
        "bls12_381_mlresult" => PlutusType::Bls12_381_MlResult
        _ => codec_err("unknown UPLC type: " + name)
      }
    }
    LParen => {
      self.advance()
      let res = match self.expect_ident() {
        "list" => PlutusType::List(self.parse_type())
        "array" => PlutusType::Array(self.parse_type())
        "pair" => {
          let fst = self.parse_type()
          let snd = self.parse_type()
          PlutusType::Pair(fst, snd)
        }
        ctor => codec_err("expected list, array, or pair, got: " + ctor)
      }
      self.expect_rparen()
      res
    }
    _ => codec_err("expected UPLC type")
  }
  self.depth = self.depth - 1
  res
}

///|
fn Parser::parse_plutus_data(self : Parser) -> PlutusData raise CodecErr {
  self.enter_depth()
  errdefer self.leave_depth()
  let res = match self.expect_ident() {
    "I" => PlutusData::I(parse_decimal_bigint(self.expect_number()))
    "B" => PlutusData::B(self.expect_bytestring())
    "List" => PlutusData::List(self.parse_bracket_seq(Parser::parse_plutus_data))
    "Map" =>
      PlutusData::Map(
        self.parse_bracket_seq(fn(p) raise CodecErr {
          p.expect_lparen()
          let k = p.parse_plutus_data()
          p.expect_comma()
          let v = p.parse_plutus_data()
          p.expect_rparen()
          (k, v)
        }),
      )
    "Constr" => {
      let tag = parse_uint64_decimal(self.expect_number())
      let fields = self.parse_bracket_seq(Parser::parse_plutus_data)
      PlutusData::Constr(tag, fields)
    }
    kw => codec_err("expected PlutusData constructor, got: " + kw)
  }
  self.depth = self.depth - 1
  res
}

///|
fn Parser::parse_value_constant(self : Parser) -> Constant raise CodecErr {
  let entries = self.parse_bracket_seq(fn(p) raise CodecErr {
    p.expect_lparen()
    let ccy = p.expect_bytestring()
    if ccy.length() > 32 {
      codec_err("currency symbol exceeds 32 bytes")
    }
    p.expect_comma()
    let toks = p.parse_bracket_seq(fn(q) raise CodecErr {
      q.expect_lparen()
      let tok = q.expect_bytestring()
      if tok.length() > 32 {
        codec_err("token name exceeds 32 bytes")
      }
      q.expect_comma()
      let qty = parse_decimal_bigint(q.expect_number())
      if !is_valid_value_quantity(qty) {
        codec_err("value quantity out of 128-bit range")
      }
      q.expect_rparen()
      (tok, qty)
    })
    p.expect_rparen()
    (ccy, toks)
  })
  if self.variant is Conway {
    let mut val = LedgerValue::empty()
    for entry in entries {
      for tok_pair in entry.1 {
        let sum = val.lookup_coin(entry.0, tok_pair.0) + tok_pair.1
        match val.insert_coin(entry.0, tok_pair.0, sum) {
          Err(e) => codec_err(e)
          Ok(nv) => val = nv
        }
      }
    }
    return Constant::Value(val)
  }
  // Upstream accepts only the canonical form: currencies and the tokens of
  // each currency in strictly ascending order, no empty token list, and no
  // zero quantity.
  let zero = @bigint.BigInt::from_int(0)
  let out : Array[LedgerCurrencyEntry] = []
  let mut total = 0
  for i = 0; i < entries.length(); i = i + 1 {
    let (ccy, toks) = entries[i]
    if i > 0 && compare_bytes(entries[i - 1].0, ccy) >= 0 {
      codec_err("value currency symbols are not in strictly ascending order")
    }
    if toks.length() == 0 {
      codec_err("value currency has an empty token list")
    }
    let tokens : Array[LedgerTokenEntry] = []
    for j = 0; j < toks.length(); j = j + 1 {
      let (name, quantity) = toks[j]
      if j > 0 && compare_bytes(toks[j - 1].0, name) >= 0 {
        codec_err("value token names are not in strictly ascending order")
      }
      if quantity == zero {
        codec_err("value quantity is zero")
      }
      tokens.push({ name, quantity, })
    }
    total = total + tokens.length()
    out.push({ currency: ccy, tokens, })
  }
  Constant::Value({ entries: out, size: total, })
}

///|
fn Parser::parse_constant_of_type(
  self : Parser,
  typ : PlutusType,
) -> Constant raise CodecErr {
  self.enter_depth()
  errdefer self.leave_depth()
  let res = match typ {
    Integer => Constant::Integer(parse_decimal_bigint(self.expect_number()))
    ByteString => Constant::ByteString(self.expect_bytestring())
    String =>
      match self.cur {
        LexError(e) => codec_err(e)
        StrLit(s) => {
          self.advance()
          Constant::String(s)
        }
        _ => codec_err("expected string constant")
      }
    Bool =>
      match self.expect_ident() {
        "True" => Constant::Boolean(true)
        "False" => Constant::Boolean(false)
        other => codec_err("expected True or False, got: " + other)
      }
    Unit =>
      match self.cur {
        UnitLit => {
          self.advance()
          Constant::Unit
        }
        _ => codec_err("expected '()'")
      }
    Data =>
      match self.cur {
        LParen => {
          self.advance()
          let pd = self.parse_plutus_data()
          self.expect_rparen()
          Constant::Data(pd)
        }
        _ => Constant::Data(self.parse_plutus_data())
      }
    List(inner) =>
      Constant::ProtoList(
        inner,
        self.parse_bracket_seq(fn(p) raise CodecErr {
          p.parse_constant_of_type(inner)
        }),
      )
    Array(inner) =>
      Constant::ProtoArray(
        inner,
        self.parse_bracket_seq(fn(p) raise CodecErr {
          p.parse_constant_of_type(inner)
        }),
      )
    Pair(fst_t, snd_t) => {
      self.expect_lparen()
      let fst = self.parse_constant_of_type(fst_t)
      self.expect_comma()
      let snd = self.parse_constant_of_type(snd_t)
      self.expect_rparen()
      Constant::ProtoPair(fst_t, snd_t, fst, snd)
    }
    Value => self.parse_value_constant()
    Bls12_381_G1_Element | Bls12_381_G2_Element | Bls12_381_MlResult =>
      codec_err("BLS12-381 literal constants are unsupported")
  }
  self.depth = self.depth - 1
  res
}

///|
fn Parser::parse_term(self : Parser) -> Term raise CodecErr {
  self.enter_depth()
  errdefer self.leave_depth()
  let res = match self.cur {
    LexError(e) => codec_err(e)
    LParen => self.parse_paren_term()
    LBracket => self.parse_apply()
    Ident(name) => {
      self.advance()
      match self.lookup_debruijn(name) {
        Some(idx) => Term::Var(idx)
        None => raise FreeVar(0, name)
      }
    }
    _ => codec_err("expected UPLC term")
  }
  self.depth = self.depth - 1
  res
}

///|
fn Parser::parse_apply(self : Parser) -> Term raise CodecErr {
  self.expect_lbracket()
  let mut acc = Term::Apply(self.parse_term(), self.parse_term())
  while true {
    match self.cur {
      RBracket => {
        self.advance()
        return acc
      }
      Eof => codec_err("unexpected EOF in application")
      LexError(e) => codec_err(e)
      _ => acc = Term::Apply(acc, self.parse_term())
    }
  }
  acc
}

///|
fn Parser::parse_paren_term(self : Parser) -> Term raise CodecErr {
  self.expect_lparen()
  let term = match self.expect_ident() {
    "lam" => {
      let param = self.expect_ident()
      self.scopes.push(param)
      errdefer ignore(self.scopes.pop())
      let body = self.parse_term()
      ignore(self.scopes.pop())
      Term::Lambda(body)
    }
    "delay" => Term::Delay(self.parse_term())
    "force" => Term::Force(self.parse_term())
    "con" => Term::Constant(self.parse_constant_of_type(self.parse_type()))
    "builtin" => {
      let bname = self.expect_ident()
      match DefaultFunction::from_name(bname) {
        Some(f) if self.variant.admits_builtin(V3, f) => Term::Builtin(f)
        Some(_) => codec_err("unknown builtin: " + bname)
        None => codec_err("unknown builtin: " + bname)
      }
    }
    "error" => Term::Error
    "constr" => {
      if self.is_before_v1_1_0() {
        codec_err("constr is only allowed in UPLC >= 1.1.0")
      }
      let tag = parse_uint64_decimal(self.expect_number())
      let fields : Array[Term] = []
      while true {
        match self.cur {
          RParen | Eof | LexError(_) => break
          _ => fields.push(self.parse_term())
        }
      }
      Term::Constr(tag, fields)
    }
    "case" => {
      if self.is_before_v1_1_0() {
        codec_err("case is only allowed in UPLC >= 1.1.0")
      }
      let scrut = self.parse_term()
      let branches : Array[Term] = []
      while true {
        match self.cur {
          RParen | Eof | LexError(_) => break
          _ => branches.push(self.parse_term())
        }
      }
      Term::Case(scrut, branches)
    }
    kw => codec_err("unknown UPLC form: " + kw)
  }
  self.expect_rparen()
  term
}

///|
fn parse_uplc_program_raising(
  src : String,
  variant~ : BuiltinVariant = Conway,
) -> Program raise CodecErr {
  let lexer : Lexer = { bytes: @utf8.encode(src), pos: 0, }
  let p : Parser = {
    variant,
    lexer,
    cur: Eof,
    scopes: [],
    version: Version::v1_0_0(),
    depth: 0,
  }
  p.advance()
  p.expect_lparen()
  p.expect_keyword("program")
  let major = parse_uint_decimal(p.expect_number())
  p.expect_dot()
  let minor = parse_uint_decimal(p.expect_number())
  p.expect_dot()
  let patch = parse_uint_decimal(p.expect_number())
  let version : Version = { major, minor, patch, }
  p.version = version
  let term = p.parse_term()
  p.expect_rparen()
  match p.cur {
    Eof => { version, term, }
    LexError(e) => codec_err(e)
    _ => codec_err("trailing tokens after UPLC program")
  }
}

///|
/// Parse UPLC source code into a DeBruijn-indexed `Program`.
pub fn parse_uplc_program(src : String) -> Result[Program, String] {
  try {
    Ok(parse_uplc_program_raising(src))
  } catch {
    Syntax(e) => Err(e)
    FreeVar(_, name) => Err("free variable: " + name)
  }
}

///|
/// Parse an upstream conformance test, requiring canonical Value constants.
pub fn parse_upstream_test_program(src : String) -> Result[Program, String] {
  Ok(parse_uplc_program_raising(src, variant=VariantG)) catch {
    Syntax(e) => Err(e)
    FreeVar(_, name) => Err("free variable: " + name)
  }
}

///|
fn write_hex_bytes(sb : StringBuilder, bs : Bytes) -> Unit {
  let digits = "0123456789abcdef"
  for b in bs {
    let v = b.to_int() & 0xff
    sb.write_char(digits[v >> 4].to_int().unsafe_to_char())
    sb.write_char(digits[v & 0x0f].to_int().unsafe_to_char())
  }
}

///|
fn write_escaped_string_unicode(sb : StringBuilder, s : String) -> Unit {
  let hex_digits = "0123456789abcdef"
  for ch in s {
    let c = ch.to_int()
    if c == 92 {
      sb.write_string("\\\\")
    } else if c == 34 {
      sb.write_string("\\\"")
    } else if c == 10 {
      sb.write_string("\\n")
    } else if c == 9 {
      sb.write_string("\\t")
    } else if c == 13 {
      sb.write_string("\\r")
    } else if c == 7 {
      sb.write_string("\\a")
    } else if c == 8 {
      sb.write_string("\\b")
    } else if c == 12 {
      sb.write_string("\\f")
    } else if c == 11 {
      sb.write_string("\\v")
    } else if c == 0x7f {
      sb.write_string("\\DEL")
    } else if c < 0x20 {
      sb.write_string("\\x")
      sb.write_char(hex_digits[c >> 4].to_int().unsafe_to_char())
      sb.write_char(hex_digits[c & 0x0f].to_int().unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
}

///|
fn write_plutus_type(sb : StringBuilder, t : PlutusType) -> Unit {
  match t {
    Bool => sb.write_string("bool")
    Integer => sb.write_string("integer")
    String => sb.write_string("string")
    ByteString => sb.write_string("bytestring")
    Unit => sb.write_string("unit")
    Data => sb.write_string("data")
    Value => sb.write_string("value")
    Bls12_381_G1_Element => sb.write_string("bls12_381_G1_element")
    Bls12_381_G2_Element => sb.write_string("bls12_381_G2_element")
    Bls12_381_MlResult => sb.write_string("bls12_381_mlresult")
    List(inner) => {
      sb.write_string("(list ")
      write_plutus_type(sb, inner)
      sb.write_string(")")
    }
    Array(inner) => {
      sb.write_string("(array ")
      write_plutus_type(sb, inner)
      sb.write_string(")")
    }
    Pair(fst, snd) => {
      sb.write_string("(pair ")
      write_plutus_type(sb, fst)
      sb.write_string(" ")
      write_plutus_type(sb, snd)
      sb.write_string(")")
    }
  }
}

///|
fn write_plutus_data(sb : StringBuilder, d : PlutusData) -> Unit {
  match d {
    I(n) => {
      sb.write_string("I ")
      sb.write_string(n.to_string())
    }
    B(bs) => {
      sb.write_string("B #")
      write_hex_bytes(sb, bs)
    }
    List(items) => {
      sb.write_string("List [")
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        write_plutus_data(sb, items[i])
      }
      sb.write_string("]")
    }
    Map(pairs) => {
      sb.write_string("Map [")
      for i = 0; i < pairs.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        sb.write_string("(")
        write_plutus_data(sb, pairs[i].0)
        sb.write_string(", ")
        write_plutus_data(sb, pairs[i].1)
        sb.write_string(")")
      }
      sb.write_string("]")
    }
    Constr(tag, fields) => {
      sb.write_string("Constr ")
      sb.write_string(tag.to_string())
      sb.write_string(" [")
      for i = 0; i < fields.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        write_plutus_data(sb, fields[i])
      }
      sb.write_string("]")
    }
  }
}

///|
fn write_constant_value(sb : StringBuilder, c : Constant) -> Unit {
  match c {
    Integer(n) => sb.write_string(n.to_string())
    ByteString(bs) => {
      sb.write_string("#")
      write_hex_bytes(sb, bs)
    }
    String(s) => {
      sb.write_string("\"")
      write_escaped_string_unicode(sb, s)
      sb.write_string("\"")
    }
    Boolean(b) => sb.write_string(if b { "True" } else { "False" })
    Unit => sb.write_string("()")
    Data(d) => write_plutus_data(sb, d)
    ProtoList(_, items) | ProtoArray(_, items) => {
      sb.write_string("[")
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        write_constant_value(sb, items[i])
      }
      sb.write_string("]")
    }
    ProtoPair(_, _, fst, snd) => {
      sb.write_string("(")
      write_constant_value(sb, fst)
      sb.write_string(", ")
      write_constant_value(sb, snd)
      sb.write_string(")")
    }
    Bls12_381_G1_Element(bs) | Bls12_381_G2_Element(bs) => {
      sb.write_string("0x")
      write_hex_bytes(sb, bs)
    }
    Bls12_381_MlResult(_) => sb.write_string("...")
    Value(v) => {
      sb.write_string("[")
      for ci = 0; ci < v.entries.length(); ci = ci + 1 {
        if ci > 0 {
          sb.write_string(", ")
        }
        let ce = v.entries[ci]
        sb.write_string("(#")
        write_hex_bytes(sb, ce.currency)
        sb.write_string(", [")
        for ti = 0; ti < ce.tokens.length(); ti = ti + 1 {
          if ti > 0 {
            sb.write_string(", ")
          }
          let te = ce.tokens[ti]
          sb.write_string("(#")
          write_hex_bytes(sb, te.name)
          sb.write_string(", ")
          sb.write_string(te.quantity.to_string())
          sb.write_string(")")
        }
        sb.write_string("])")
      }
      sb.write_string("]")
    }
  }
}

///|
fn write_constant(sb : StringBuilder, c : Constant) -> Unit {
  write_plutus_type(sb, c.type_of())
  sb.write_string(" ")
  match c {
    Data(d) => {
      sb.write_string("(")
      write_plutus_data(sb, d)
      sb.write_string(")")
    }
    _ => write_constant_value(sb, c)
  }
}

///|
fn write_term_at(sb : StringBuilder, term : Term, depth : Int) -> Unit {
  match term {
    Var(idx) =>
      if idx >= 1 && idx <= depth {
        sb.write_string("x")
        sb.write_string((depth - idx).to_string())
      } else {
        sb.write_string("free_")
        sb.write_string(idx.to_string())
      }
    Lambda(body) => {
      sb.write_string("(lam x")
      sb.write_string(depth.to_string())
      sb.write_string(" ")
      write_term_at(sb, body, depth + 1)
      sb.write_string(")")
    }
    Apply(f, a) => {
      sb.write_string("[")
      write_term_at(sb, f, depth)
      sb.write_string(" ")
      write_term_at(sb, a, depth)
      sb.write_string("]")
    }
    Delay(inner) => {
      sb.write_string("(delay ")
      write_term_at(sb, inner, depth)
      sb.write_string(")")
    }
    Force(inner) => {
      sb.write_string("(force ")
      write_term_at(sb, inner, depth)
      sb.write_string(")")
    }
    Constr(tag, fields) => {
      sb.write_string("(constr ")
      sb.write_string(tag.to_string())
      for f in fields {
        sb.write_string(" ")
        write_term_at(sb, f, depth)
      }
      sb.write_string(")")
    }
    Case(scrut, branches) => {
      sb.write_string("(case ")
      write_term_at(sb, scrut, depth)
      for b in branches {
        sb.write_string(" ")
        write_term_at(sb, b, depth)
      }
      sb.write_string(")")
    }
    Constant(c) => {
      sb.write_string("(con ")
      write_constant(sb, c)
      sb.write_string(")")
    }
    Builtin(b) => {
      sb.write_string("(builtin ")
      sb.write_string(b.name())
      sb.write_string(")")
    }
    Error => sb.write_string("(error)")
  }
}

///|
fn write_term(sb : StringBuilder, term : Term) -> Unit {
  write_term_at(sb, term, 0)
}

///|
/// Pretty-print a UPLC term in Plutus conformance format.
pub fn pretty_term(term : Term) -> String {
  let sb = StringBuilder()
  write_term(sb, term)
  sb.to_string()
}

///|
/// Pretty-print a UPLC program in Plutus conformance format.
pub fn pretty_program(program : Program) -> String {
  let sb = StringBuilder()
  sb.write_string("(program ")
  sb.write_string(program.version.major.to_string())
  sb.write_string(".")
  sb.write_string(program.version.minor.to_string())
  sb.write_string(".")
  sb.write_string(program.version.patch.to_string())
  sb.write_string(" ")
  write_term(sb, program.term)
  sb.write_string(")")
  sb.to_string()
}
