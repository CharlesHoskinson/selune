///|
/// Stable cross-target codec error wrapping frozen `@ct.ProtocolErrorCode`
/// (`SCR-008`, `SCR-017`).
#derive(Eq, Debug)
pub suberror CodecError {
  CodecError(code~ : @ct.ProtocolErrorCode, offset~ : Int32, detail~ : String)
}

///|
pub fn CodecError::code(self : CodecError) -> @ct.ProtocolErrorCode {
  match self {
    CodecError(code~, ..) => code
  }
}

///|
pub fn CodecError::numeric_code(self : CodecError) -> Int32 {
  self.code().code()
}

///|
pub fn CodecError::offset(self : CodecError) -> Int32 {
  match self {
    CodecError(offset~, ..) => offset
  }
}

///|
pub fn CodecError::detail(self : CodecError) -> String {
  match self {
    CodecError(detail~, ..) => detail
  }
}

///|
pub fn CodecError::invalid_encoding(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::InvalidEncoding, offset~, detail~)
}

///|
pub fn CodecError::trailing_bytes(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::TrailingBytes, offset~, detail~)
}

///|
pub fn CodecError::non_minimal_length(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::NonMinimalLength, offset~, detail~)
}

///|
pub fn CodecError::invalid_field_order(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::InvalidFieldOrder, offset~, detail~)
}

///|
pub fn CodecError::depth_limit_exceeded(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::DepthLimitExceeded, offset~, detail~)
}

///|
pub fn CodecError::size_limit_exceeded(
  offset : Int32,
  detail : String,
) -> CodecError {
  CodecError(code=@ct.ProtocolErrorCode::SizeLimitExceeded, offset~, detail~)
}
