///|
/// Non-JS target stubs (`[ "native", "wasm", "wasm-gc" ]`) enforcing Tier-0 zero live egress:
/// every live network attempt deterministically returns `UnsupportedTarget` without opening
/// any socket, DNS lookup, or network connection (`SWB2-010`).

///|
fn host_is_js_target() -> Bool {
  false
}

///|
let unsupported_target_msg : String = "live browser networking is disabled on native and headless wasm-gc targets"

///|
fn host_http_fetch_start(
  req : RawHttpRequest,
  on_progress : (TransferProgress) -> Unit,
  on_done : (Result[RawHttpResponse, HttpError]) -> Unit,
) -> @web.AbortHandle {
  ignore(req)
  ignore(on_progress)
  on_done(Err(UnsupportedTarget(unsupported_target_msg)))
  @web.AbortHandle::noop()
}

///|
fn host_http_xhr_start(
  req : RawHttpRequest,
  on_progress : (TransferProgress) -> Unit,
  on_done : (Result[RawHttpResponse, HttpError]) -> Unit,
) -> @web.AbortHandle {
  ignore(req)
  ignore(on_progress)
  on_done(Err(UnsupportedTarget(unsupported_target_msg)))
  @web.AbortHandle::noop()
}

///|
fn host_ws_connect(
  url : String,
  subprotocols : Array[String],
  on_open : (String) -> Unit,
  on_message : (WsMessage) -> Unit,
  on_close : (WsCloseReason, Bool) -> Unit,
) -> Int {
  ignore(url)
  ignore(subprotocols)
  ignore(on_open)
  ignore(on_message)
  on_close(UnsupportedTarget(unsupported_target_msg), false)
  0
}

///|
fn host_ws_send(handle : Int, msg : WsMessage) -> Bool {
  ignore(handle)
  ignore(msg)
  false
}

///|
fn host_ws_buffered_amount(handle : Int) -> Int {
  ignore(handle)
  0
}

///|
fn host_ws_close(handle : Int, code : Int, reason : String) -> Unit {
  ignore(handle)
  ignore(code)
  ignore(host_truncate_ws_close_reason(reason))
}

///|
/// Pure MoonBit UTF-8 byte truncation matching `js_ws_truncate_reason` (<= 123 UTF-8 bytes
/// on scalar boundaries) so cross-target tests verify identical behavior.
fn host_truncate_ws_close_reason(reason : String) -> String {
  if reason.length() == 0 {
    return ""
  }
  let out = StringBuilder()
  let mut byte_len = 0
  for ch in reason {
    let cp = ch.to_int()
    let ch_bytes = if cp <= 0x7F {
      1
    } else if cp <= 0x7FF {
      2
    } else if cp <= 0xFFFF {
      3
    } else {
      4
    }
    if byte_len + ch_bytes > 123 {
      break
    }
    byte_len += ch_bytes
    out.write_char(ch)
  }
  out.to_string()
}

///|
fn host_sse_fetch_start(
  url : String,
  headers : Array[HttpHeader],
  credentials : CredentialsMode,
  redirect_policy : RedirectPolicy,
  on_open : (Int, String) -> Unit,
  on_chunk : (Bytes) -> Unit,
  on_eof : () -> Unit,
  on_error : (SseError) -> Unit,
) -> (Int, @web.AbortHandle) {
  ignore(url)
  ignore(headers)
  ignore(credentials)
  ignore(redirect_policy)
  ignore(on_open)
  ignore(on_chunk)
  ignore(on_eof)
  on_error(UnsupportedTarget(unsupported_target_msg))
  (0, @web.AbortHandle::noop())
}

///|
fn host_sse_fetch_set_paused(stream_handle : Int, paused : Bool) -> Unit {
  ignore(stream_handle)
  ignore(paused)
}

///|
fn host_sse_eventsource_start(
  url : String,
  with_credentials : Bool,
  event_names : Array[String],
  on_open : () -> Unit,
  on_event : (String, String, String?) -> Unit,
  on_error : (SseError) -> Unit,
) -> @web.AbortHandle {
  ignore(url)
  ignore(with_credentials)
  ignore(event_names)
  ignore(on_open)
  ignore(on_event)
  on_error(UnsupportedTarget(unsupported_target_msg))
  @web.AbortHandle::noop()
}
