///|
/// Dreamscape v0.3.0 Wire-Version Admission, Bounded Framing, Closed Schemas,
/// Native Unix Socket Transport, and Optional Version-Negotiated MCP Adapter (`DMT-031`).

///|
pub const MIN_WIRE_FRAME_BYTES : Int = 256

///|
pub const WIRE_TAG_HELLO : Int = 1

///|
pub const WIRE_TAG_HELLO_OK : Int = 2

///|
pub const WIRE_TAG_REQUEST : Int = 3

///|
pub const WIRE_TAG_RESULT : Int = 4

///|
pub const WIRE_TAG_ERROR : Int = 5

///|
pub const WIRE_PROFILE_NATIVE_V1 : String = "dreamscape-native-v1"

///|
pub const WIRE_PROFILE_NATIVE_V2 : String = "dreamscape-native-v2"

///|
pub const MCP_PROFILE_CODEX : String = "2025-11-25"

///|
pub const MCP_PROFILE_MUSE : String = "2025-06-18"

///|
pub const MCP_PROFILE_REJECTED_DRAFT : String = "2026-07-28"

///|
/// Structured service denial matching `@contracts.DenialCode` (`DMT-018`).
#derive(Eq, Debug)
pub(all) struct ServiceDenial {
  denial_code : @contracts.DenialCode
  error_code : String
  redacted_message : String
}

///|
pub fn ServiceDenial::exit_code(self : ServiceDenial) -> Int {
  self.denial_code.exit_code()
}

///|
pub fn make_denial(
  code : @contracts.DenialCode,
  error_code : String,
  message : String,
) -> ServiceDenial {
  {
    denial_code: code,
    error_code,
    redacted_message: redact_sensitive_text(message),
  }
}

///|
/// Kernel-aligned bounded nonzero frame length check (`validate_frame_length`, `DMT-031`).
pub fn validate_frame_length(
  frame_len : Int,
  negotiated_max_frame : Int,
) -> Result[Int, ServiceDenial] {
  if negotiated_max_frame < MIN_WIRE_FRAME_BYTES ||
    negotiated_max_frame > @contracts.MAX_WIRE_FRAME_BYTES {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_NEGOTIATED_FRAME_CAP",
        "negotiated frame cap out of bounds",
      ),
    )
  }
  if frame_len <= 0 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "ZERO_OR_NEGATIVE_FRAME",
        "wire frame length must be strictly positive",
      ),
    )
  }
  if frame_len > @contracts.MAX_WIRE_FRAME_BYTES ||
    frame_len > negotiated_max_frame {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "FRAME_OVERSIZED",
        "wire frame exceeds negotiated maximum size",
      ),
    )
  }
  Ok(frame_len)
}

///|
/// Encode a 32-bit big-endian length-prefixed frame with strict bounds enforcement.
pub fn encode_wire_frame(
  payload : Bytes,
  max_frame_bytes : Int,
) -> Result[Bytes, ServiceDenial] {
  let len = match validate_frame_length(payload.length(), max_frame_bytes) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let hdr : FixedArray[Byte] = FixedArray::make(4, b'\x00')
  hdr[0] = ((len >> 24) & 0xFF).to_byte()
  hdr[1] = ((len >> 16) & 0xFF).to_byte()
  hdr[2] = ((len >> 8) & 0xFF).to_byte()
  hdr[3] = (len & 0xFF).to_byte()
  Ok(concat_bytes([Bytes::makei(4, fn(i) { hdr[i] }), payload]))
}

///|
/// Decode one 32-bit big-endian length-prefixed frame, rejecting zero, oversized,
/// truncated, or trailing-byte frames before allocating/decoding CBOR.
pub fn decode_wire_frame(
  raw : Bytes,
  max_frame_bytes : Int,
) -> Result[Bytes, ServiceDenial] {
  if raw.length() < 4 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "TRUNCATED_FRAME_HEADER",
        "wire frame shorter than 4-byte length prefix",
      ),
    )
  }
  let raw_len_u = (raw[0].to_uint() << 24) |
    (raw[1].to_uint() << 16) |
    (raw[2].to_uint() << 8) |
    raw[3].to_uint()
  if raw_len_u > @contracts.MAX_WIRE_FRAME_BYTES.reinterpret_as_uint() {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "FRAME_OVERSIZED",
        "wire frame length prefix exceeds hard ceiling",
      ),
    )
  }
  let frame_len = match
    validate_frame_length(raw_len_u.reinterpret_as_int(), max_frame_bytes) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if raw.length() < 4 + frame_len {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "TRUNCATED_FRAME_BODY",
        "wire frame body truncated",
      ),
    )
  }
  if raw.length() > 4 + frame_len {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "TRAILING_FRAME_BYTES",
        "trailing bytes after wire frame",
      ),
    )
  }
  Ok(slice_bytes(raw, 4, frame_len))
}

///|
/// Write one bounded wire frame to a native Unix socket fd.
pub fn socket_send_frame(
  fd : Int,
  payload : Bytes,
  max_frame_bytes : Int,
) -> Result[Unit, ServiceDenial] {
  let framed = match encode_wire_frame(payload, max_frame_bytes) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  match unix_write_all(fd, framed) {
    Ok(_) => Ok(())
    Err(_) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SOCKET_WRITE_FAILED",
          "failed to write framed message to Unix socket",
        ),
      )
  }
}

///|
/// Read one bounded wire frame from a native Unix socket fd, validating the
/// 4-byte length prefix BEFORE allocating the payload buffer.
pub fn socket_recv_frame(
  fd : Int,
  max_frame_bytes : Int,
  timeout_ms : Int,
) -> Result[Bytes, ServiceDenial] {
  let hdr = match unix_read_exact(fd, 4, timeout_ms) {
    Ok(b) => b
    Err(_) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SOCKET_READ_FAILED",
          "failed to read wire frame header from Unix socket",
        ),
      )
  }
  let raw_len_u = (hdr[0].to_uint() << 24) |
    (hdr[1].to_uint() << 16) |
    (hdr[2].to_uint() << 8) |
    hdr[3].to_uint()
  if raw_len_u > @contracts.MAX_WIRE_FRAME_BYTES.reinterpret_as_uint() {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "FRAME_OVERSIZED",
        "socket frame length exceeds hard ceiling",
      ),
    )
  }
  let frame_len = match
    validate_frame_length(raw_len_u.reinterpret_as_int(), max_frame_bytes) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  match unix_read_exact(fd, frame_len, timeout_ms) {
    Ok(body) => Ok(body)
    Err(_) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SOCKET_BODY_READ_FAILED",
          "failed to read wire frame body from Unix socket",
        ),
      )
  }
}

// ============================================================================
// Closed Wire Message Schemas (Hello, HelloOk, Request, Result, Error)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WireHello {
  client_versions : Array[Int]
  max_frame_bytes : Int
  profile_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct WireHelloOk {
  selected_version : Int
  negotiated_max_frame : Int
  challenge : Bytes
  boot_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct WireRequestFrame {
  request_id : Bytes
  envelope_cbor : Bytes
  args_cbor : Bytes
  trace_id : String? // v2 ONLY; forbidden on v1 connections
}

///|
#derive(Eq, Debug)
pub(all) struct WireResultFrame {
  request_id : Bytes
  outcome_code : Int
  payload : Bytes
  receipt_digest_hex : String? // v2 ONLY
}

///|
#derive(Eq, Debug)
pub(all) struct WireErrorFrame {
  request_id : Bytes?
  exit_code : Int
  error_code : String
  redacted_message : String
}

///|
#derive(Eq, Debug)
pub(all) enum WireMessage {
  Hello(WireHello)
  HelloOk(WireHelloOk)
  Request(WireRequestFrame)
  ResultMsg(WireResultFrame)
  ErrorMsg(WireErrorFrame)
}

///|
pub fn encode_wire_hello(h : WireHello) -> Result[Bytes, ServiceDenial] {
  let vers : Array[CborValue] = []
  for v in h.client_versions {
    vers.push(CborValue::CInt(v.to_int64()))
  }
  let arr = CborValue::CArray([
    CborValue::CInt(WIRE_TAG_HELLO.to_int64()),
    CborValue::CArray(vers),
    CborValue::CInt(h.max_frame_bytes.to_int64()),
    CborValue::CText(h.profile_id),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn encode_wire_hello_ok(ok : WireHelloOk) -> Result[Bytes, ServiceDenial] {
  let arr = CborValue::CArray([
    CborValue::CInt(WIRE_TAG_HELLO_OK.to_int64()),
    CborValue::CInt(ok.selected_version.to_int64()),
    CborValue::CInt(ok.negotiated_max_frame.to_int64()),
    CborValue::CBytes(ok.challenge),
    CborValue::CText(ok.boot_id),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn encode_wire_request(
  version : Int,
  req : WireRequestFrame,
) -> Result[Bytes, ServiceDenial] {
  let arr = if version == @contracts.DREAMSCAPE_WIRE_V1 {
    if req.trace_id is Some(_) {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "UNNEGOTIATED_V2_FIELD",
          "v2 trace_id field is forbidden on wire v1",
        ),
      )
    }
    CborValue::CArray([
      CborValue::CInt(WIRE_TAG_REQUEST.to_int64()),
      CborValue::CBytes(req.request_id),
      CborValue::CBytes(req.envelope_cbor),
      CborValue::CBytes(req.args_cbor),
    ])
  } else if version == @contracts.DREAMSCAPE_WIRE_V2 {
    let trace_val = match req.trace_id {
      Some(t) => CborValue::CText(t)
      None => CborValue::CNull
    }
    CborValue::CArray([
      CborValue::CInt(WIRE_TAG_REQUEST.to_int64()),
      CborValue::CBytes(req.request_id),
      CborValue::CBytes(req.envelope_cbor),
      CborValue::CBytes(req.args_cbor),
      trace_val,
    ])
  } else {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNSUPPORTED_WIRE_VERSION",
        "unsupported wire version",
      ),
    )
  }
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn encode_wire_result(
  version : Int,
  res : WireResultFrame,
) -> Result[Bytes, ServiceDenial] {
  let arr = if version == @contracts.DREAMSCAPE_WIRE_V1 {
    CborValue::CArray([
      CborValue::CInt(WIRE_TAG_RESULT.to_int64()),
      CborValue::CBytes(res.request_id),
      CborValue::CInt(res.outcome_code.to_int64()),
      CborValue::CBytes(res.payload),
    ])
  } else if version == @contracts.DREAMSCAPE_WIRE_V2 {
    let digest_val = match res.receipt_digest_hex {
      Some(d) => CborValue::CText(d)
      None => CborValue::CNull
    }
    CborValue::CArray([
      CborValue::CInt(WIRE_TAG_RESULT.to_int64()),
      CborValue::CBytes(res.request_id),
      CborValue::CInt(res.outcome_code.to_int64()),
      CborValue::CBytes(res.payload),
      digest_val,
    ])
  } else {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNSUPPORTED_WIRE_VERSION",
        "unsupported wire version",
      ),
    )
  }
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn encode_wire_error(err : WireErrorFrame) -> Result[Bytes, ServiceDenial] {
  let rid_val = match err.request_id {
    Some(bs) => CborValue::CBytes(bs)
    None => CborValue::CNull
  }
  let arr = CborValue::CArray([
    CborValue::CInt(WIRE_TAG_ERROR.to_int64()),
    rid_val,
    CborValue::CInt(err.exit_code.to_int64()),
    CborValue::CText(err.error_code),
    CborValue::CText(redact_sensitive_text(err.redacted_message)),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
/// Decode a closed-schema wire message under the connection's negotiated version
/// (`negotiated_version == None` means handshake not yet complete).
pub fn decode_wire_message(
  payload : Bytes,
  negotiated_version : Int?,
  max_frame_bytes : Int,
) -> Result[WireMessage, ServiceDenial] {
  let cbor = match cbor_decode_canonical_exact(payload, max_frame_bytes) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "MALFORMED_WIRE_CBOR", e),
      )
  }
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_ROOT_NOT_ARRAY",
          "wire message root must be canonical array",
        ),
      )
  }
  if items.length() < 1 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "WIRE_EMPTY_ARRAY",
        "wire message missing tag",
      ),
    )
  }
  let tag = match items[0] {
    CInt(t) => t.to_int()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_TAG_NOT_INT",
          "wire message tag must be integer",
        ),
      )
  }
  if tag == WIRE_TAG_HELLO {
    if items.length() != 4 {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_UNKNOWN_FIELD",
          "WireHello must have exactly 4 fields",
        ),
      )
    }
    let vers_cbor = match items[1] {
      CArray(v) => v
      _ =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_INVALID_VERSIONS",
            "WireHello versions must be array",
          ),
        )
    }
    if vers_cbor.length() == 0 || vers_cbor.length() > 16 {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_INVALID_VERSIONS",
          "WireHello version list empty or oversized",
        ),
      )
    }
    let client_versions : Array[Int] = []
    for vc in vers_cbor {
      match vc {
        CInt(n) =>
          if n < 1L || n > 1000L {
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "WIRE_INVALID_VERSION_NUM",
                "WireHello version out of range",
              ),
            )
          } else {
            client_versions.push(n.to_int())
          }
        _ =>
          return Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_INVALID_VERSION_TYPE",
              "WireHello version must be integer",
            ),
          )
      }
    }
    let req_max = match items[2] {
      CInt(m) =>
        if m <= 0L || m > @contracts.MAX_WIRE_FRAME_BYTES.to_int64() {
          return Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_INVALID_MAX_FRAME",
              "WireHello max_frame_bytes out of bounds",
            ),
          )
        } else {
          m.to_int()
        }
      _ =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_INVALID_MAX_FRAME",
            "WireHello max_frame_bytes must be integer",
          ),
        )
    }
    let profile_id = match items[3] {
      CText(p) =>
        if p.length() == 0 || p.length() > 64 {
          return Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_INVALID_PROFILE",
              "WireHello profile_id invalid",
            ),
          )
        } else {
          p
        }
      _ =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_INVALID_PROFILE",
            "WireHello profile_id must be text",
          ),
        )
    }
    Ok(WireMessage::Hello({ client_versions, max_frame_bytes: req_max, profile_id }))
  } else if tag == WIRE_TAG_HELLO_OK {
    if items.length() != 5 {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_UNKNOWN_FIELD",
          "WireHelloOk must have exactly 5 fields",
        ),
      )
    }
    match (items[1], items[2], items[3], items[4]) {
      (CInt(ver), CInt(mf), CBytes(ch), CText(bid)) => {
        if ch.length() != 32 {
          return Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_INVALID_CHALLENGE",
              "challenge must be 32 bytes",
            ),
          )
        }
        Ok(
          WireMessage::HelloOk({
            selected_version: ver.to_int(),
            negotiated_max_frame: mf.to_int(),
            challenge: ch,
            boot_id: bid,
          }),
        )
      }
      _ =>
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_SCHEMA_MISMATCH",
            "WireHelloOk field type mismatch",
          ),
        )
    }
  } else if tag == WIRE_TAG_REQUEST {
    let ver = match negotiated_version {
      Some(v) => v
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "HANDSHAKE_REQUIRED",
            "command received before wire-version negotiation",
          ),
        )
    }
    if ver == @contracts.DREAMSCAPE_WIRE_V1 {
      if items.length() != 4 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_UNKNOWN_FIELD",
            "WireRequest(v1) must have exactly 4 fields",
          ),
        )
      }
      match (items[1], items[2], items[3]) {
        (CBytes(rid), CBytes(env), CBytes(args)) => {
          if rid.length() != 16 {
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_REQUEST_ID",
                "request_id must be 16 bytes",
              ),
            )
          }
          Ok(
            WireMessage::Request({
              request_id: rid,
              envelope_cbor: env,
              args_cbor: args,
              trace_id: None,
            }),
          )
        }
        _ =>
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_SCHEMA_MISMATCH",
              "WireRequest(v1) field type mismatch",
            ),
          )
      }
    } else if ver == @contracts.DREAMSCAPE_WIRE_V2 {
      if items.length() != 5 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_UNKNOWN_FIELD",
            "WireRequest(v2) must have exactly 5 fields",
          ),
        )
      }
      match (items[1], items[2], items[3], items[4]) {
        (CBytes(rid), CBytes(env), CBytes(args), trace_item) => {
          if rid.length() != 16 {
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_REQUEST_ID",
                "request_id must be 16 bytes",
              ),
            )
          }
          let trace_id = match trace_item {
            CNull => None
            CText(t) =>
              if t.length() > 128 {
                return Err(
                  make_denial(
                    @contracts.DenialCode::InvalidInput,
                    "INVALID_TRACE_ID",
                    "trace_id exceeds 128 chars",
                  ),
                )
              } else {
                Some(t)
              }
            _ =>
              return Err(
                make_denial(
                  @contracts.DenialCode::InvalidInput,
                  "WIRE_SCHEMA_MISMATCH",
                  "trace_id must be text or null",
                ),
              )
          }
          Ok(
            WireMessage::Request({
              request_id: rid,
              envelope_cbor: env,
              args_cbor: args,
              trace_id,
            }),
          )
        }
        _ =>
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_SCHEMA_MISMATCH",
              "WireRequest(v2) field type mismatch",
            ),
          )
      }
    } else {
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "UNSUPPORTED_WIRE_VERSION",
          "negotiated wire version unsupported",
        ),
      )
    }
  } else if tag == WIRE_TAG_RESULT {
    let ver = match negotiated_version {
      Some(v) => v
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "HANDSHAKE_REQUIRED",
            "result received before handshake",
          ),
        )
    }
    if ver == @contracts.DREAMSCAPE_WIRE_V1 {
      if items.length() != 4 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_UNKNOWN_FIELD",
            "WireResult(v1) must have exactly 4 fields",
          ),
        )
      }
      match (items[1], items[2], items[3]) {
        (CBytes(rid), CInt(oc), CBytes(pl)) =>
          Ok(
            WireMessage::ResultMsg({
              request_id: rid,
              outcome_code: oc.to_int(),
              payload: pl,
              receipt_digest_hex: None,
            }),
          )
        _ =>
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_SCHEMA_MISMATCH",
              "WireResult(v1) field type mismatch",
            ),
          )
      }
    } else if ver == @contracts.DREAMSCAPE_WIRE_V2 {
      if items.length() != 5 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_UNKNOWN_FIELD",
            "WireResult(v2) must have exactly 5 fields",
          ),
        )
      }
      match (items[1], items[2], items[3], items[4]) {
        (CBytes(rid), CInt(oc), CBytes(pl), dig) => {
          let receipt_digest_hex = match dig {
            CNull => None
            CText(s) => Some(s)
            _ =>
              return Err(
                make_denial(
                  @contracts.DenialCode::InvalidInput,
                  "WIRE_SCHEMA_MISMATCH",
                  "WireResult(v2) digest must be text or null",
                ),
              )
          }
          Ok(
            WireMessage::ResultMsg({
              request_id: rid,
              outcome_code: oc.to_int(),
              payload: pl,
              receipt_digest_hex,
            }),
          )
        }
        _ =>
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "WIRE_SCHEMA_MISMATCH",
              "WireResult(v2) field type mismatch",
            ),
          )
      }
    } else {
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "UNSUPPORTED_WIRE_VERSION",
          "negotiated wire version unsupported",
        ),
      )
    }
  } else if tag == WIRE_TAG_ERROR {
    if items.length() != 5 {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WIRE_UNKNOWN_FIELD",
          "WireError must have exactly 5 fields",
        ),
      )
    }
    let rid = match items[1] {
      CNull => None
      CBytes(b) => Some(b)
      _ =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_SCHEMA_MISMATCH",
            "WireError request_id must be bytes or null",
          ),
        )
    }
    match (items[2], items[3], items[4]) {
      (CInt(ec), CText(code), CText(msg)) =>
        Ok(
          WireMessage::ErrorMsg({
            request_id: rid,
            exit_code: ec.to_int(),
            error_code: code,
            redacted_message: msg,
          }),
        )
      _ =>
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "WIRE_SCHEMA_MISMATCH",
            "WireError field type mismatch",
          ),
        )
    }
  } else {
    Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "WIRE_UNKNOWN_TAG",
        "unknown wire message tag rejected",
      ),
    )
  }
}

///|
/// Per-connection handshake & wire-version negotiation state (`DMT-031`).
#derive(Eq, Debug)
pub(all) enum ConnectionPhase {
  AwaitingHello
  Negotiated
  Closed
}

///|
#derive(Eq, Debug)
pub(all) struct WireConnection {
  connection_id : String
  peer : PeerCredentials
  mut phase : ConnectionPhase
  mut selected_version : Int?
  mut negotiated_max_frame : Int
  mut negotiated_profile : String
  server_supported_versions : Array[Int]
  server_max_frame : Int
}

///|
pub fn WireConnection::new(
  connection_id : String,
  peer : PeerCredentials,
  server_max_frame : Int,
) -> WireConnection {
  let clamped = if server_max_frame < MIN_WIRE_FRAME_BYTES {
    MIN_WIRE_FRAME_BYTES
  } else if server_max_frame > @contracts.MAX_WIRE_FRAME_BYTES {
    @contracts.MAX_WIRE_FRAME_BYTES
  } else {
    server_max_frame
  }
  {
    connection_id,
    peer,
    phase: ConnectionPhase::AwaitingHello,
    selected_version: None,
    negotiated_max_frame: clamped,
    negotiated_profile: "",
    server_supported_versions: [
      @contracts.DREAMSCAPE_WIRE_V1,
      @contracts.DREAMSCAPE_WIRE_V2,
    ],
    server_max_frame: clamped,
  }
}

///|
fn is_supported_native_profile(version : Int, profile : String) -> Bool {
  if version == @contracts.DREAMSCAPE_WIRE_V1 {
    profile == WIRE_PROFILE_NATIVE_V1 || profile == "dreamscape-native"
  } else if version == @contracts.DREAMSCAPE_WIRE_V2 {
    profile == WIRE_PROFILE_NATIVE_V2 || profile == "dreamscape-native"
  } else {
    false
  }
}

///|
/// Negotiate wire version on an incoming framed `WireHello`.
/// Rejects unsupported versions, duplicate handshakes, oversized frames, and
/// mismatched profiles before any command can be decoded.
pub fn WireConnection::negotiate_hello_frame(
  self : WireConnection,
  raw_frame : Bytes,
  issued_challenge : Bytes,
  boot_id : String,
) -> Result[Bytes, ServiceDenial] {
  if self.phase != ConnectionPhase::AwaitingHello {
    self.phase = ConnectionPhase::Closed
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "DUPLICATE_HANDSHAKE",
        "connection already negotiated or closed",
      ),
    )
  }
  if issued_challenge.length() != 32 {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "INVALID_SERVER_CHALLENGE",
        "server challenge entropy must be 32 bytes",
      ),
    )
  }
  let payload = match decode_wire_frame(raw_frame, self.server_max_frame) {
    Ok(p) => p
    Err(e) => {
      self.phase = ConnectionPhase::Closed
      return Err(e)
    }
  }
  let msg = match decode_wire_message(payload, None, self.server_max_frame) {
    Ok(m) => m
    Err(e) => {
      self.phase = ConnectionPhase::Closed
      return Err(e)
    }
  }
  let hello = match msg {
    Hello(h) => h
    _ => {
      self.phase = ConnectionPhase::Closed
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "EXPECTED_HELLO",
          "first message on wire connection must be WireHello",
        ),
      )
    }
  }
  let mut best_ver = -1
  for cv in hello.client_versions {
    for sv in self.server_supported_versions {
      if cv == sv && cv > best_ver {
        best_ver = cv
      }
    }
  }
  if best_ver < 0 {
    self.phase = ConnectionPhase::Closed
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNSUPPORTED_WIRE_VERSION",
        "no mutually supported Dreamscape wire version",
      ),
    )
  }
  if !is_supported_native_profile(best_ver, hello.profile_id) {
    self.phase = ConnectionPhase::Closed
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNSUPPORTED_WIRE_PROFILE",
        "wire profile incompatible with selected version",
      ),
    )
  }
  let eff_max = if hello.max_frame_bytes < self.server_max_frame {
    hello.max_frame_bytes
  } else {
    self.server_max_frame
  }
  if eff_max < MIN_WIRE_FRAME_BYTES ||
    eff_max > @contracts.MAX_WIRE_FRAME_BYTES {
    self.phase = ConnectionPhase::Closed
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_NEGOTIATED_FRAME_CAP",
        "requested max frame size outside allowed bounds",
      ),
    )
  }
  self.phase = ConnectionPhase::Negotiated
  self.selected_version = Some(best_ver)
  self.negotiated_max_frame = eff_max
  self.negotiated_profile = if best_ver == @contracts.DREAMSCAPE_WIRE_V1 {
    WIRE_PROFILE_NATIVE_V1
  } else {
    WIRE_PROFILE_NATIVE_V2
  }
  let reply_payload = match
    encode_wire_hello_ok({
      selected_version: best_ver,
      negotiated_max_frame: eff_max,
      challenge: issued_challenge,
      boot_id,
    }) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  encode_wire_frame(reply_payload, eff_max)
}

///|
/// Decode an incoming command frame ONLY after handshake has completed.
pub fn WireConnection::decode_command_frame(
  self : WireConnection,
  raw_frame : Bytes,
) -> Result[WireRequestFrame, ServiceDenial] {
  if self.phase != ConnectionPhase::Negotiated {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "HANDSHAKE_REQUIRED",
        "cannot decode command before wire-version negotiation",
      ),
    )
  }
  let payload = match decode_wire_frame(raw_frame, self.negotiated_max_frame) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let msg = match
    decode_wire_message(payload, self.selected_version, self.negotiated_max_frame) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  match msg {
    Request(req) => Ok(req)
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "EXPECTED_WIRE_REQUEST",
          "expected WireRequest message after handshake",
        ),
      )
  }
}

///|
/// Encode a version-matched result frame bound to `request_id`.
pub fn WireConnection::encode_result_frame(
  self : WireConnection,
  res : WireResultFrame,
) -> Result[Bytes, ServiceDenial] {
  let ver = match self.selected_version {
    Some(v) => v
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "HANDSHAKE_REQUIRED",
          "cannot encode result before negotiation",
        ),
      )
  }
  let payload = match encode_wire_result(ver, res) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  encode_wire_frame(payload, self.negotiated_max_frame)
}

///|
/// Encode a redacted closed-schema error frame bound to `request_id`.
pub fn WireConnection::encode_error_frame(
  self : WireConnection,
  request_id : Bytes?,
  denial : ServiceDenial,
) -> Result[Bytes, ServiceDenial] {
  let payload = match
    encode_wire_error({
      request_id,
      exit_code: denial.exit_code(),
      error_code: denial.error_code,
      redacted_message: denial.redacted_message,
    }) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  encode_wire_frame(payload, self.negotiated_max_frame)
}

// ============================================================================
// Optional MCP Adapter Version Negotiation (`Codex`, `Muse`, reject `2026-07-28`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum McpClientProfile {
  CodexV20251125
  MuseV20250618
}

///|
pub fn McpClientProfile::protocol_version(self : McpClientProfile) -> String {
  match self {
    CodexV20251125 => MCP_PROFILE_CODEX
    MuseV20250618 => MCP_PROFILE_MUSE
  }
}

///|
pub fn McpClientProfile::challenge_profile_id(self : McpClientProfile) -> String {
  match self {
    CodexV20251125 => "mcp:codex:" + MCP_PROFILE_CODEX
    MuseV20250618 => "mcp:muse:" + MCP_PROFILE_MUSE
  }
}

///|
#derive(Eq, Debug)
pub(all) struct McpAdapterSession {
  connection_id : String
  peer : PeerCredentials
  mut negotiated : McpClientProfile?
  mut closed : Bool
}

///|
pub fn McpAdapterSession::new(
  connection_id : String,
  peer : PeerCredentials,
) -> McpAdapterSession {
  { connection_id, peer, negotiated: None, closed: false }
}

///|
/// Negotiate exact client-supported MCP protocol at initialization.
/// Accepts strictly `2025-11-25` (Codex) and `2025-06-18` (Muse).
/// Explicitly rejects draft `2026-07-28`, unknown fields, and unsupported versions.
pub fn McpAdapterSession::initialize_json(
  self : McpAdapterSession,
  raw_json : String,
  challenge_hex : String,
) -> Result[String, ServiceDenial] {
  if self.closed || self.negotiated is Some(_) {
    self.closed = true
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_DUPLICATE_INITIALIZE",
        "MCP session already initialized or closed",
      ),
    )
  }
  let parsed = @json.parse(raw_json[:]) catch {
    _ => {
      self.closed = true
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_MALFORMED_JSON",
          "invalid MCP initialize JSON",
        ),
      )
    }
  }
  let obj = match parsed {
    Object(m) => m
    _ => {
      self.closed = true
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_INVALID_OBJECT",
          "MCP initialize payload must be JSON object",
        ),
      )
    }
  }
  // Closed schema check: reject any unknown top-level field
  let mut unknown_key = false
  obj.each(fn(k, _) {
    if k != "jsonrpc" && k != "id" && k != "method" && k != "params" {
      unknown_key = true
    }
  })
  if unknown_key {
    self.closed = true
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_UNKNOWN_FIELD",
        "MCP initialize contains unknown top-level field",
      ),
    )
  }
  let method_name = match obj.get("method") {
    Some(String(s)) => s
    _ => {
      self.closed = true
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_HANDSHAKE_REQUIRED",
          "first MCP message must be initialize",
        ),
      )
    }
  }
  if method_name != "initialize" {
    self.closed = true
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_HANDSHAKE_REQUIRED",
        "MCP command rejected before initialize",
      ),
    )
  }
  let params = match obj.get("params") {
    Some(Object(p)) => p
    _ => {
      self.closed = true
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_INVALID_PARAMS",
          "MCP initialize missing params object",
        ),
      )
    }
  }
  let mut unknown_param = false
  params.each(fn(k, _) {
    if k != "protocolVersion" && k != "clientInfo" {
      unknown_param = true
    }
  })
  if unknown_param {
    self.closed = true
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_UNKNOWN_FIELD",
        "MCP initialize params contains unknown field",
      ),
    )
  }
  let proto_ver = match params.get("protocolVersion") {
    Some(String(v)) => v
    _ => {
      self.closed = true
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_MISSING_VERSION",
          "MCP initialize missing protocolVersion",
        ),
      )
    }
  }
  let profile = if proto_ver == MCP_PROFILE_CODEX {
    McpClientProfile::CodexV20251125
  } else if proto_ver == MCP_PROFILE_MUSE {
    McpClientProfile::MuseV20250618
  } else {
    self.closed = true
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_UNSUPPORTED_VERSION",
        "unsupported MCP protocolVersion rejected",
      ),
    )
  }
  self.negotiated = Some(profile)
  let req_id_str = match obj.get("id") {
    Some(Number(n, ..)) => n.to_int().to_string()
    Some(String(s)) => svc_json_quote(s)
    _ => "1"
  }
  // Strictly emit ONLY the negotiated profile's response schema (no draft 2026-07-28 fields!)
  let resp = match profile {
    CodexV20251125 =>
      "{\"jsonrpc\":\"2.0\",\"id\":" +
      req_id_str +
      ",\"result\":{\"protocolVersion\":\"" +
      MCP_PROFILE_CODEX +
      "\",\"capabilities\":{\"tools\":{\"listChanged\":false}},\"serverInfo\":{\"name\":\"dreamscape-service\",\"version\":\"0.3.0\"},\"challengeHex\":" +
      svc_json_quote(challenge_hex) +
      "}}"
    MuseV20250618 =>
      "{\"jsonrpc\":\"2.0\",\"id\":" +
      req_id_str +
      ",\"result\":{\"protocolVersion\":\"" +
      MCP_PROFILE_MUSE +
      "\",\"capabilities\":{\"tools\":{}},\"serverInfo\":{\"name\":\"dreamscape-service\"},\"challengeHex\":" +
      svc_json_quote(challenge_hex) +
      "}}"
  }
  Ok(resp)
}

///|
/// Format a tool response strictly conforming to the negotiated MCP profile schema.
/// Ensures Codex and Muse receive ONLY their negotiated response fields and rejects
/// draft `2026-07-28` (`structuredDraftOutput` / `executionContract`) fields.
pub fn McpAdapterSession::encode_tool_result(
  self : McpAdapterSession,
  request_id : String,
  outcome_code : Int,
  summary_text : String,
  receipt_digest_hex : String,
) -> Result[String, ServiceDenial] {
  if self.closed {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_SESSION_CLOSED",
        "MCP session is closed",
      ),
    )
  }
  let profile = match self.negotiated {
    Some(p) => p
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_HANDSHAKE_REQUIRED",
          "MCP tool result requires prior initialize negotiation",
        ),
      )
  }
  let safe_text = redact_sensitive_text(summary_text)
  match profile {
    CodexV20251125 =>
      Ok(
        "{\"jsonrpc\":\"2.0\",\"id\":" +
        svc_json_quote(request_id) +
        ",\"result\":{\"content\":[{\"type\":\"text\",\"text\":" +
        svc_json_quote(safe_text) +
        "}],\"isError\":" +
        (if outcome_code == 0 { "false" } else { "true" }) +
        ",\"_meta\":{\"outcomeCode\":" +
        outcome_code.to_string() +
        ",\"receiptDigest\":" +
        svc_json_quote(receipt_digest_hex) +
        "}}}",
      )
    MuseV20250618 =>
      Ok(
        "{\"jsonrpc\":\"2.0\",\"id\":" +
        svc_json_quote(request_id) +
        ",\"result\":{\"content\":[{\"type\":\"text\",\"text\":" +
        svc_json_quote(safe_text) +
        "}],\"isError\":" +
        (if outcome_code == 0 { "false" } else { "true" }) +
        "}}",
      )
  }
}

///|
/// Validate that an outgoing or incoming MCP JSON payload never carries the
/// rejected draft `2026-07-28` shape or unnegotiated schema keys.
pub fn mcp_validate_negotiated_response(
  profile : McpClientProfile,
  response_json : String,
) -> Result[Unit, ServiceDenial] {
  let parsed = @json.parse(response_json[:]) catch {
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_MALFORMED_JSON",
          "invalid MCP response JSON",
        ),
      )
  }
  let obj = match parsed {
    Object(m) => m
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_INVALID_OBJECT",
          "MCP response must be object",
        ),
      )
  }
  let res_obj = match obj.get("result") {
    Some(Object(r)) => r
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "MCP_MISSING_RESULT",
          "MCP response missing result object",
        ),
      )
  }
  // Explicitly forbid draft 2026-07-28 fields and protocol version
  match res_obj.get("protocolVersion") {
    Some(String(v)) =>
      if v == MCP_PROFILE_REJECTED_DRAFT || v != profile.protocol_version() {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "MCP_UNNEGOTIATED_SCHEMA",
            "response protocolVersion violates negotiated MCP profile",
          ),
        )
      }
    _ => ()
  }
  let mut forbidden = false
  res_obj.each(fn(k, _) {
    if k == "structuredDraftOutput" ||
      k == "executionContract" ||
      k == "draftExtensions" {
      forbidden = true
    }
    match profile {
      MuseV20250618 =>
        if k == "_meta" || k == "structuredContent" {
          forbidden = true
        }
      CodexV20251125 => ()
    }
  })
  if forbidden {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "MCP_UNNEGOTIATED_SCHEMA",
        "response contains unnegotiated or draft 2026-07-28 schema field",
      ),
    )
  }
  Ok(())
}

///|
pub fn svc_json_quote(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 2)
  sb.write_char('"')
  for c in s.to_array() {
    let code = c.to_int()
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else if code < 0x20 {
      sb.write_string("\\u00")
      sb.write_char(svc_hex_digits[(code >> 4) & 0xF])
      sb.write_char(svc_hex_digits[code & 0xF])
    } else {
      sb.write_char(c)
    }
  }
  sb.write_char('"')
  sb.to_string()
}
