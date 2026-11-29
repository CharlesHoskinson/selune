///| Structured syntax extraction types for `.mbt`, `.mbti`, `moon.pkg`, and `.mbtp`.
/// Matches the `moonbit-syntax-extract/1` JSON schema emitted by `libs/syntax/bridge/mbt-ts-bridge`.

///| Source file kind supported by the pinned `tree-sitter-moonbit` grammars.
#derive(Debug, Eq, Hash, Compare)
pub(all) enum FileKind {
  Mbt
  Mbti
  MoonPkg
  Mbtp
}

///|
pub fn FileKind::to_string(self : FileKind) -> String {
  match self {
    Mbt => "mbt"
    Mbti => "mbti"
    MoonPkg => "moon_pkg"
    Mbtp => "mbtp"
  }
}

///|
pub fn FileKind::from_string(s : String) -> FileKind? {
  match s {
    "mbt" => Some(Mbt)
    "mbti" => Some(Mbti)
    "moon_pkg" => Some(MoonPkg)
    "mbtp" => Some(Mbtp)
    _ => None
  }
}

///| Infer `FileKind` from a file path extension/name.
pub fn detect_file_kind(path : String) -> FileKind {
  if path.has_suffix(".mbtp") {
    Mbtp
  } else if path.has_suffix(".mbti") {
    Mbti
  } else if path.has_suffix("moon.pkg") {
    MoonPkg
  } else {
    Mbt
  }
}

///| Byte and 0-based row/column span from tree-sitter or the pure MoonBit extractor.
#derive(Debug, Eq)
pub(all) struct Span {
  start_byte : Int
  end_byte : Int
  start_row : Int
  start_col : Int
  end_row : Int
  end_col : Int
}

///| Edit target anchor (byte range + 1-based line numbers) for `libs/edit`.
#derive(Debug, Eq)
pub(all) struct EditAnchor {
  start_byte : Int
  end_byte : Int
  start_line : Int
  end_line : Int
}

///| Edit target anchors for a single declaration (`Rename`, `ChangeSignature`, `ReplaceBody`).
#derive(Debug, Eq)
pub(all) struct DeclAnchors {
  decl : EditAnchor
  name : EditAnchor?
  signature : EditAnchor?
  body : EditAnchor?
}

///| Selector for choosing a specific edit anchor on a declaration.
#derive(Debug, Eq)
pub(all) enum AnchorTarget {
  DeclAnchor
  NameAnchor
  SignatureAnchor
  BodyAnchor
}

///| Parse error location reported by the CST parser.
#derive(Debug, Eq)
pub(all) struct SyntaxError {
  kind : String
  span : Span
}

///| Package import entry extracted from `.mbti` or `moon.pkg`.
#derive(Debug, Eq)
pub(all) struct ImportEntry {
  pkg : String
  alias_ : String?
  for_kind : String
  span : Span
}

///| Foreign linkage or export marker (`extern "..."`, `moon.pkg` link export, `#external`).
#derive(Debug, Eq)
pub(all) struct ForeignExport {
  kind : String
  name : String
  target : String
  symbol : String
  span : Span
}

///| Structured declaration record extracted from `.mbt`, `.mbti`, or `.mbtp`.
#derive(Debug, Eq)
pub(all) struct DeclInfo {
  kind : String
  name : String
  receiver : String?
  trait_name : String?
  target_type : String?
  visibility : String
  is_async : Bool
  is_extern : Bool
  extern_linkage : String?
  extern_source : String?
  attributes : Array[String]
  derives : Array[String]
  has_body : Bool
  span : Span
  name_span : Span?
  signature_span : Span?
  body_span : Span?
  signature_text : String
  body_text : String?
  anchors : DeclAnchors
}

///| Complete syntax extraction result (`moonbit-syntax-extract/1`).
#derive(Debug, Eq)
pub(all) struct SyntaxExtract {
  schema : String
  grammar : String
  file_kind : FileKind
  path : String
  has_error : Bool
  error_count : Int
  errors : Array[SyntaxError]
  package_name : String?
  imports : Array[ImportEntry]
  foreign_exports : Array[ForeignExport]
  declarations : Array[DeclInfo]
}

///| Error raised when decoding invalid `moonbit-syntax-extract/1` JSON.
#derive(Debug, Eq)
pub suberror SyntaxJsonError {
  InvalidJson(String)
  MissingField(String)
  InvalidFieldType(String)
}
