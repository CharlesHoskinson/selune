///|
/// 1-based source location span (`file:line:col`).
#derive(Eq, Debug)
pub(all) struct Span {
  file : String
  line : Int
  col : Int
}

///|
pub fn Span::new(file : String, line : Int, col : Int) -> Span {
  { file, line, col }
}

///|
/// Token classification produced by the MARS 1.0 stateful lexer.
#derive(Eq, Debug)
pub(all) enum TokenKind {
  Word(String)
  Ext(String)
  Range(String)
  Semver(String)
  Date(String)
  Nat(String)
  VersionNum(String)
  StringLit(String)
  HexString(String)
  EarsString(String)
  Term(String)
  Colon
  ColonEq
  Comma
  LBrace
  RBrace
  Eq
  Newline
  Eof
}

///|
#derive(Eq, Debug)
pub(all) struct Token {
  kind : TokenKind
  lexeme : String
  span : Span
}
