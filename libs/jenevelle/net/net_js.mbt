///|
/// Thin audited JavaScript host boundary (`[ "js" ]`) for `HttpPort`, `WebSocketPort`,
/// and `SsePort` (`SWB2-007`–`SWB2-014`).
/// Tier-0 invariants:
/// - All JS `Promise`s remain strictly encapsulated inside this file.
/// - Zero `eval`, zero `new Function`, zero inline script sinks (strict CSP).
/// - Every declaration is package-private so `libs/jenevelle/net/pkg.generated.mbti`
///   stays byte-identical across `native`, `js`, and `wasm-gc`.

///|
fn host_is_js_target() -> Bool {
  true
}

///|
fn encode_headers_json(headers : Array[HttpHeader]) -> String {
  let pairs : Array[Json] = []
  for h in headers {
    pairs.push(Json::array([Json::string(h.name), Json::string(h.value)]))
  }
  Json::array(pairs).stringify()
}

///|
fn encode_strings_json(items : Array[String]) -> String {
  let arr : Array[Json] = []
  for s in items {
    arr.push(Json::string(s))
  }
  Json::array(arr).stringify()
}

///|
fn decode_headers_json(raw : String) -> Array[HttpHeader] {
  let parsed : Json? = try Some(@json.parse(raw)) catch {
    _ => None
  }
  let out : Array[HttpHeader] = []
  match parsed {
    Some(Array(items)) =>
      for item in items {
        match item {
          Array([String(name), String(value)]) => out.push({ name, value })
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn credentials_to_code(c : CredentialsMode) -> Int {
  match c {
    SameOrigin => 0
    Omit => 1
    Include(..) => 2
  }
}

///|
fn decode_http_host_error(code : Int, msg : String) -> HttpError {
  if code == 1 {
    OpaqueResponse
  } else if code == 2 {
    RedirectDenied(msg)
  } else if code == 3 {
    ProtocolError(msg)
  } else if code == 4 {
    Cancelled
  } else if code == 5 {
    UnsupportedTarget(msg)
  } else if code == 6 {
    UnsupportedCapability(msg)
  } else {
    TransportError(msg)
  }
}

///|
extern "js" fn js_net_rt_boot() -> Unit =
  #|() => {
  #|  if (globalThis.__selune_net_rt) return;
  #|  globalThis.__selune_net_rt = {
  #|    nextWs: 1,
  #|    wsMap: new Map(),
  #|    nextSse: 1,
  #|    sseMap: new Map(),
  #|  };
  #|}

///|
extern "js" fn js_http_fetch_start(
  http_method : String,
  url : String,
  headers_json : String,
  body : Bytes,
  has_body : Bool,
  cred_code : Int,
  redirect_deny : Bool,
  max_response_bytes : Int,
  want_progress : Bool,
  on_progress : (Int, Int) -> Unit,
  on_ok : (Int, String, Bytes, String) -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(method, url, headersJson, body, hasBody, credCode, redirectDeny, maxBytes, wantProgress, onProgress, onOk, onErr) => {
  #|  if (typeof fetch !== "function" || typeof AbortController !== "function") {
  #|    onErr(5, "fetch/AbortController unavailable on this JS host");
  #|    return () => {};
  #|  }
  #|  const controller = new AbortController();
  #|  let settled = false;
  #|  let activeReader = null;
  #|  const finishErr = (code, msg) => {
  #|    if (settled) return;
  #|    settled = true;
  #|    onErr(code, String(msg || ""));
  #|  };
  #|  const cancel = () => {
  #|    if (settled) return;
  #|    settled = true;
  #|    if (activeReader) {
  #|      try { activeReader.cancel().catch(() => {}); } catch (_) {}
  #|      activeReader = null;
  #|    }
  #|    try { controller.abort(); } catch (_) {}
  #|  };
  #|  let headerPairs = [];
  #|  try { headerPairs = JSON.parse(headersJson); } catch (_) { headerPairs = []; }
  #|  const headers = new Headers();
  #|  try {
  #|    for (let i = 0; i < headerPairs.length; i++) {
  #|      headers.append(headerPairs[i][0], headerPairs[i][1]);
  #|    }
  #|  } catch (e) {
  #|    finishErr(3, e && e.message ? e.message : "invalid HTTP request header");
  #|    return () => {};
  #|  }
  #|  const creds = credCode === 1 ? "omit" : (credCode === 2 ? "include" : "same-origin");
  #|  const init = {
  #|    method,
  #|    headers,
  #|    credentials: creds,
  #|    redirect: redirectDeny ? "manual" : "follow",
  #|    signal: controller.signal,
  #|  };
  #|  if (hasBody && method !== "GET" && method !== "HEAD") {
  #|    init.body = body instanceof Uint8Array ? new Uint8Array(body) : body;
  #|  }
  #|  fetch(url, init).then((res) => {
  #|    if (settled) {
  #|      if (res && res.body && typeof res.body.cancel === "function") {
  #|        res.body.cancel().catch(() => {});
  #|      }
  #|      return;
  #|    }
  #|    if (res.type === "opaqueredirect") {
  #|      finishErr(2, "redirect denied by browser policy");
  #|      return;
  #|    }
  #|    if (res.type === "opaque") {
  #|      finishErr(1, "opaque response");
  #|      return;
  #|    }
  #|    const finalUrl = typeof res.url === "string" ? res.url : "";
  #|    const respHeaders = [];
  #|    if (res.headers && typeof res.headers.forEach === "function") {
  #|      res.headers.forEach((v, k) => { respHeaders.push([String(k).toLowerCase(), String(v)]); });
  #|    }
  #|    const respHeadersJson = JSON.stringify(respHeaders);
  #|    const ce = res.headers ? (res.headers.get("content-encoding") || "").trim().toLowerCase() : "";
  #|    const clRaw = res.headers ? res.headers.get("content-length") : null;
  #|    let total = -1;
  #|    if ((ce === "" || ce === "identity") && clRaw && /^[0-9]+$/.test(clRaw.trim())) {
  #|      const n = Number(clRaw.trim());
  #|      if (Number.isSafeInteger(n) && n > 0 && n <= 2147483647) total = n;
  #|    }
  #|    if (!res.body || typeof res.body.getReader !== "function") {
  #|      res.arrayBuffer().then((ab) => {
  #|        if (settled) return;
  #|        const bytes = new Uint8Array(ab);
  #|        if (maxBytes > 0 && bytes.length > maxBytes) {
  #|          finishErr(3, "response body exceeds max_response_bytes");
  #|          return;
  #|        }
  #|        if (wantProgress && bytes.length > 0) onProgress(bytes.length, total);
  #|        settled = true;
  #|        onOk(res.status | 0, respHeadersJson, bytes, finalUrl);
  #|      }).catch((e) => finishErr(0, e && e.message ? e.message : "body read failed"));
  #|      return;
  #|    }
  #|    const reader = res.body.getReader();
  #|    activeReader = reader;
  #|    const chunks = [];
  #|    let loaded = 0;
  #|    const pump = () => {
  #|      reader.read().then((step) => {
  #|        if (settled) {
  #|          try { reader.cancel().catch(() => {}); } catch (_) {}
  #|          return;
  #|        }
  #|        if (step.done) {
  #|          activeReader = null;
  #|          const out = new Uint8Array(loaded);
  #|          let offset = 0;
  #|          for (let i = 0; i < chunks.length; i++) {
  #|            out.set(chunks[i], offset);
  #|            offset += chunks[i].length;
  #|          }
  #|          settled = true;
  #|          onOk(res.status | 0, respHeadersJson, out, finalUrl);
  #|          return;
  #|        }
  #|        const u8 = step.value instanceof Uint8Array ? step.value : new Uint8Array(step.value);
  #|        loaded += u8.length;
  #|        if (maxBytes > 0 && loaded > maxBytes) {
  #|          activeReader = null;
  #|          try { reader.cancel().catch(() => {}); } catch (_) {}
  #|          try { controller.abort(); } catch (_) {}
  #|          finishErr(3, "response body exceeds max_response_bytes");
  #|          return;
  #|        }
  #|        chunks.push(u8);
  #|        if (wantProgress) onProgress(loaded, total);
  #|        pump();
  #|      }).catch((e) => {
  #|        activeReader = null;
  #|        if (settled) return;
  #|        finishErr(0, e && e.message ? e.message : "stream read error");
  #|      });
  #|    };
  #|    pump();
  #|  }).catch((e) => {
  #|    if (settled) return;
  #|    const msg = e && e.message ? String(e.message) : "fetch transport error";
  #|    if (redirectDeny && /redirect/i.test(msg)) {
  #|      finishErr(2, msg);
  #|    } else {
  #|      finishErr(0, msg);
  #|    }
  #|  });
  #|  return cancel;
  #|}

///|
fn host_http_fetch_start(
  req : RawHttpRequest,
  on_progress : (TransferProgress) -> Unit,
  on_done : (Result[RawHttpResponse, HttpError]) -> Unit,
) -> @web.AbortHandle {
  let want_prog = match req.progress_mode {
    DownloadOnly | Bidirectional => true
    NoProgress | UploadRequired => false
  }
  let cancel = js_http_fetch_start(
    req.http_method.to_wire_string(),
    req.url,
    encode_headers_json(req.headers),
    req.body_bytes,
    req.has_body,
    credentials_to_code(req.credentials),
    req.redirect_policy == Deny,
    req.max_response_bytes,
    want_prog,
    fn(loaded, total) {
      on_progress({
        loaded_bytes: loaded,
        total_bytes: if total > 0 { Some(total) } else { None },
        attempt_id: req.attempt_id.value,
      })
    },
    fn(status, hdrs_json, body, final_url) {
      on_done(
        Ok({ status, headers: decode_headers_json(hdrs_json), body, final_url }),
      )
    },
    fn(code, msg) { on_done(Err(decode_http_host_error(code, msg))) },
  )
  @web.AbortHandle::new(cancel)
}

///|
extern "js" fn js_http_xhr_start(
  http_method : String,
  url : String,
  headers_json : String,
  body : Bytes,
  has_body : Bool,
  cred_code : Int,
  max_response_bytes : Int,
  want_upload : Bool,
  want_download : Bool,
  on_progress : (Int, Int) -> Unit,
  on_ok : (Int, String, Bytes, String) -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(method, url, headersJson, body, hasBody, credCode, maxBytes, wantUpload, wantDownload, onProgress, onOk, onErr) => {
  #|  if (credCode === 1) {
  #|    onErr(6, "XMLHttpRequest cannot enforce CredentialsMode::Omit");
  #|    return () => {};
  #|  }
  #|  if (typeof XMLHttpRequest !== "function") {
  #|    onErr(5, "XMLHttpRequest unavailable on this JS host");
  #|    return () => {};
  #|  }
  #|  const xhr = new XMLHttpRequest();
  #|  let settled = false;
  #|  const finishErr = (code, msg) => {
  #|    if (settled) return;
  #|    settled = true;
  #|    onErr(code, String(msg || ""));
  #|  };
  #|  try {
  #|    xhr.open(method, url, true);
  #|    xhr.responseType = "arraybuffer";
  #|    xhr.withCredentials = credCode === 2;
  #|    let headerPairs = [];
  #|    try { headerPairs = JSON.parse(headersJson); } catch (_) { headerPairs = []; }
  #|    for (let i = 0; i < headerPairs.length; i++) {
  #|      xhr.setRequestHeader(headerPairs[i][0], headerPairs[i][1]);
  #|    }
  #|    if (wantUpload && xhr.upload) {
  #|      xhr.upload.onprogress = (ev) => {
  #|        if (settled) return;
  #|        const total = ev.lengthComputable && ev.total > 0 ? (ev.total | 0) : -1;
  #|        onProgress(ev.loaded | 0, total);
  #|      };
  #|    }
  #|    if (wantDownload) {
  #|      xhr.onprogress = (ev) => {
  #|        if (settled) return;
  #|        const total = ev.lengthComputable && ev.total > 0 ? (ev.total | 0) : -1;
  #|        onProgress(ev.loaded | 0, total);
  #|      };
  #|    }
  #|    xhr.onload = () => {
  #|      if (settled) return;
  #|      const rawHdrs = xhr.getAllResponseHeaders() || "";
  #|      const pairs = [];
  #|      const lines = rawHdrs.split(/\r?\n/);
  #|      for (let i = 0; i < lines.length; i++) {
  #|        const idx = lines[i].indexOf(":");
  #|        if (idx > 0) {
  #|          pairs.push([lines[i].slice(0, idx).trim().toLowerCase(), lines[i].slice(idx + 1).trim()]);
  #|        }
  #|      }
  #|      const bytes = xhr.response instanceof ArrayBuffer ? new Uint8Array(xhr.response) : new Uint8Array(0);
  #|      if (maxBytes > 0 && bytes.length > maxBytes) {
  #|        finishErr(3, "response body exceeds max_response_bytes");
  #|        return;
  #|      }
  #|      const finalUrl = typeof xhr.responseURL === "string" ? xhr.responseURL : "";
  #|      settled = true;
  #|      onOk(xhr.status | 0, JSON.stringify(pairs), bytes, finalUrl);
  #|    };
  #|    xhr.onerror = () => finishErr(0, "XHR transport error");
  #|    xhr.onabort = () => finishErr(4, "XHR aborted");
  #|    xhr.ontimeout = () => finishErr(0, "XHR timeout");
  #|    if (hasBody && method !== "GET" && method !== "HEAD") {
  #|      xhr.send(body instanceof Uint8Array ? new Uint8Array(body) : body);
  #|    } else {
  #|      xhr.send();
  #|    }
  #|  } catch (e) {
  #|    finishErr(0, e && e.message ? e.message : "XHR send failed");
  #|  }
  #|  return () => {
  #|    if (settled) return;
  #|    settled = true;
  #|    try { xhr.abort(); } catch (_) {}
  #|  };
  #|}

///|
fn host_http_xhr_start(
  req : RawHttpRequest,
  on_progress : (TransferProgress) -> Unit,
  on_done : (Result[RawHttpResponse, HttpError]) -> Unit,
) -> @web.AbortHandle {
  let want_up = match req.progress_mode {
    UploadRequired | Bidirectional => true
    NoProgress | DownloadOnly => false
  }
  let want_down = match req.progress_mode {
    DownloadOnly | Bidirectional => true
    NoProgress | UploadRequired => false
  }
  let cancel = js_http_xhr_start(
    req.http_method.to_wire_string(),
    req.url,
    encode_headers_json(req.headers),
    req.body_bytes,
    req.has_body,
    credentials_to_code(req.credentials),
    req.max_response_bytes,
    want_up,
    want_down,
    fn(loaded, total) {
      on_progress({
        loaded_bytes: loaded,
        total_bytes: if total > 0 { Some(total) } else { None },
        attempt_id: req.attempt_id.value,
      })
    },
    fn(status, hdrs_json, body, final_url) {
      on_done(
        Ok({ status, headers: decode_headers_json(hdrs_json), body, final_url }),
      )
    },
    fn(code, msg) { on_done(Err(decode_http_host_error(code, msg))) },
  )
  @web.AbortHandle::new(cancel)
}

///|
extern "js" fn js_ws_connect(
  url : String,
  subprotocols_json : String,
  on_open : (String) -> Unit,
  on_text : (String) -> Unit,
  on_binary : (Bytes) -> Unit,
  on_close : (Int, Int, String, Bool) -> Unit,
) -> Int =
  #|(url, subJson, onOpen, onText, onBinary, onClose) => {
  #|  if (typeof WebSocket !== "function") {
  #|    onClose(1, 0, "WebSocket unavailable on this JS host", false);
  #|    return 0;
  #|  }
  #|  const rt = globalThis.__selune_net_rt;
  #|  let subs = [];
  #|  try { subs = JSON.parse(subJson); } catch (_) { subs = []; }
  #|  let ws;
  #|  try {
  #|    ws = subs.length > 0 ? new WebSocket(url, subs) : new WebSocket(url);
  #|    ws.binaryType = "arraybuffer";
  #|  } catch (e) {
  #|    onClose(2, 1006, e && e.message ? e.message : "WebSocket constructor error", true);
  #|    return 0;
  #|  }
  #|  const handle = rt.nextWs++;
  #|  const entry = { ws, closed: false };
  #|  rt.wsMap.set(handle, entry);
  #|  ws.onopen = () => {
  #|    if (!entry.closed) onOpen(String(ws.protocol || ""));
  #|  };
  #|  ws.onmessage = (ev) => {
  #|    if (entry.closed) return;
  #|    if (typeof ev.data === "string") {
  #|      onText(ev.data);
  #|    } else if (ev.data instanceof ArrayBuffer) {
  #|      onBinary(new Uint8Array(ev.data));
  #|    } else if (ev.data instanceof Uint8Array) {
  #|      onBinary(ev.data);
  #|    }
  #|  };
  #|  ws.onerror = () => {};
  #|  ws.onclose = (ev) => {
  #|    if (entry.closed) return;
  #|    entry.closed = true;
  #|    rt.wsMap.delete(handle);
  #|    ws.onopen = null;
  #|    ws.onmessage = null;
  #|    ws.onerror = null;
  #|    ws.onclose = null;
  #|    const code = typeof ev.code === "number" ? (ev.code | 0) : 1006;
  #|    const reason = String(ev.reason || "");
  #|    const retryable = !ev.wasClean || code !== 1000;
  #|    const kind = code === 1000 ? 0 : 2;
  #|    onClose(kind, code, reason, retryable);
  #|  };
  #|  return handle;
  #|}

///|
extern "js" fn js_ws_send_text(handle : Int, text : String) -> Bool =
  #|(h, text) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.wsMap.get(h);
  #|  const ws = entry && !entry.closed ? entry.ws : null;
  #|  if (!ws || ws.readyState !== 1) return false;
  #|  try { ws.send(text); return true; } catch (_) { return false; }
  #|}

///|
extern "js" fn js_ws_send_binary(handle : Int, data : Bytes) -> Bool =
  #|(h, data) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.wsMap.get(h);
  #|  const ws = entry && !entry.closed ? entry.ws : null;
  #|  if (!ws || ws.readyState !== 1) return false;
  #|  try { ws.send(data instanceof Uint8Array ? new Uint8Array(data) : data); return true; } catch (_) { return false; }
  #|}

///|
extern "js" fn js_ws_buffered_amount(handle : Int) -> Int =
  #|(h) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.wsMap.get(h);
  #|  const ws = entry && !entry.closed ? entry.ws : null;
  #|  if (!ws) return 0;
  #|  const n = ws.bufferedAmount || 0;
  #|  return n > 2147483647 ? 2147483647 : (n | 0);
  #|}

///|
extern "js" fn js_ws_truncate_reason(reason : String) -> String =
  #|(reason) => {
  #|  const raw = String(reason || "");
  #|  if (raw.length === 0) return "";
  #|  if (typeof TextEncoder === "function") {
  #|    const enc = new TextEncoder();
  #|    if (enc.encode(raw).length <= 123) return raw;
  #|    let byteLen = 0;
  #|    let endIdx = 0;
  #|    for (const ch of raw) {
  #|      const chBytes = enc.encode(ch).length;
  #|      if (byteLen + chBytes > 123) break;
  #|      byteLen += chBytes;
  #|      endIdx += ch.length;
  #|    }
  #|    return raw.slice(0, endIdx);
  #|  }
  #|  let byteLen = 0;
  #|  let endIdx = 0;
  #|  for (const ch of raw) {
  #|    const cp = ch.codePointAt(0);
  #|    const chBytes = cp <= 0x7F ? 1 : (cp <= 0x7FF ? 2 : (cp <= 0xFFFF ? 3 : 4));
  #|    if (byteLen + chBytes > 123) break;
  #|    byteLen += chBytes;
  #|    endIdx += ch.length;
  #|  }
  #|  return raw.slice(0, endIdx);
  #|}

///|
fn host_truncate_ws_close_reason(reason : String) -> String {
  js_ws_truncate_reason(reason)
}

///|
extern "js" fn js_ws_close(handle : Int, code : Int, reason : String) -> Unit =
  #|(h, code, reason) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.wsMap.get(h);
  #|  if (!entry) return;
  #|  // Mark closed and detach all listeners BEFORE calling ws.close() so the
  #|  // expiring socket's own close event can never cancel a scheduled reconnect (`SWB2-013`).
  #|  entry.closed = true;
  #|  rt.wsMap.delete(h);
  #|  const ws = entry.ws;
  #|  ws.onopen = null;
  #|  ws.onmessage = null;
  #|  ws.onerror = null;
  #|  ws.onclose = null;
  #|  const safeCode = code === 1000 || (code >= 3000 && code <= 4999) ? code : 1000;
  #|  // RFC 6455 close reason limit is 123 UTF-8 bytes (not UTF-16 code units).
  #|  let safeReason = "";
  #|  const raw = String(reason || "");
  #|  if (raw.length > 0) {
  #|    if (typeof TextEncoder === "function") {
  #|      const enc = new TextEncoder();
  #|      if (enc.encode(raw).length <= 123) {
  #|        safeReason = raw;
  #|      } else {
  #|        let byteLen = 0;
  #|        let endIdx = 0;
  #|        for (const ch of raw) {
  #|          const chBytes = enc.encode(ch).length;
  #|          if (byteLen + chBytes > 123) break;
  #|          byteLen += chBytes;
  #|          endIdx += ch.length;
  #|        }
  #|        safeReason = raw.slice(0, endIdx);
  #|      }
  #|    } else {
  #|      let byteLen = 0;
  #|      let endIdx = 0;
  #|      for (const ch of raw) {
  #|        const cp = ch.codePointAt(0);
  #|        const chBytes = cp <= 0x7F ? 1 : (cp <= 0x7FF ? 2 : (cp <= 0xFFFF ? 3 : 4));
  #|        if (byteLen + chBytes > 123) break;
  #|        byteLen += chBytes;
  #|        endIdx += ch.length;
  #|      }
  #|      safeReason = raw.slice(0, endIdx);
  #|    }
  #|  }
  #|  try {
  #|    ws.close(safeCode, safeReason);
  #|  } catch (_) {}
  #|}

///|
fn host_ws_connect(
  url : String,
  subprotocols : Array[String],
  on_open : (String) -> Unit,
  on_message : (WsMessage) -> Unit,
  on_close : (WsCloseReason, Bool) -> Unit,
) -> Int {
  js_net_rt_boot()
  js_ws_connect(
    url,
    encode_strings_json(subprotocols),
    on_open,
    fn(s) { on_message(Text(s)) },
    fn(b) { on_message(Binary(b)) },
    fn(kind, code, reason, retryable) {
      let r : WsCloseReason = if kind == 1 {
        UnsupportedTarget(reason)
      } else if kind == 0 {
        NormalClose(code~, reason~)
      } else {
        TransportError(reason)
      }
      on_close(r, retryable)
    },
  )
}

///|
fn host_ws_send(handle : Int, msg : WsMessage) -> Bool {
  if handle <= 0 {
    return false
  }
  match msg {
    Text(s) => js_ws_send_text(handle, s)
    Binary(b) => js_ws_send_binary(handle, b)
  }
}

///|
fn host_ws_buffered_amount(handle : Int) -> Int {
  if handle <= 0 {
    return 0
  }
  js_ws_buffered_amount(handle)
}

///|
fn host_ws_close(handle : Int, code : Int, reason : String) -> Unit {
  if handle > 0 {
    js_ws_close(handle, code, host_truncate_ws_close_reason(reason))
  }
}

///|
extern "js" fn js_sse_fetch_start(
  url : String,
  headers_json : String,
  cred_code : Int,
  redirect_deny : Bool,
  on_open : (Int, String) -> Unit,
  on_chunk : (Bytes) -> Unit,
  on_eof : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> Int =
  #|(url, headersJson, credCode, redirectDeny, onOpen, onChunk, onEof, onErr) => {
  #|  if (typeof fetch !== "function" || typeof AbortController !== "function") {
  #|    onErr(1, "fetch/AbortController unavailable for SSE on this JS host");
  #|    return 0;
  #|  }
  #|  const rt = globalThis.__selune_net_rt;
  #|  const handle = rt.nextSse++;
  #|  const controller = new AbortController();
  #|  const entry = {
  #|    aborted: false,
  #|    paused: false,
  #|    reading: false,
  #|    reader: null,
  #|    controller,
  #|    pump: null,
  #|  };
  #|  rt.sseMap.set(handle, entry);
  #|  let headerPairs = [];
  #|  try { headerPairs = JSON.parse(headersJson); } catch (_) { headerPairs = []; }
  #|  const headers = new Headers();
  #|  try {
  #|    for (let i = 0; i < headerPairs.length; i++) {
  #|      headers.append(headerPairs[i][0], headerPairs[i][1]);
  #|    }
  #|  } catch (e) {
  #|    entry.aborted = true;
  #|    rt.sseMap.delete(handle);
  #|    onErr(2, e && e.message ? String(e.message) : "invalid SSE request header");
  #|    return 0;
  #|  }
  #|  const creds = credCode === 1 ? "omit" : (credCode === 2 ? "include" : "same-origin");
  #|  fetch(url, {
  #|    method: "GET",
  #|    headers,
  #|    credentials: creds,
  #|    redirect: redirectDeny ? "manual" : "follow",
  #|    signal: controller.signal,
  #|  }).then((res) => {
  #|    if (entry.aborted) {
  #|      if (res && res.body && typeof res.body.cancel === "function") res.body.cancel().catch(() => {});
  #|      return;
  #|    }
  #|    if (res.type === "opaque" || res.type === "opaqueredirect") {
  #|      rt.sseMap.delete(handle);
  #|      onErr(2, "SSE redirect or opaque response denied");
  #|      return;
  #|    }
  #|    const ct = res.headers ? String(res.headers.get("content-type") || "") : "";
  #|    onOpen(res.status | 0, ct);
  #|    if (entry.aborted || res.status !== 200) return;
  #|    if (!res.body || typeof res.body.getReader !== "function") {
  #|      rt.sseMap.delete(handle);
  #|      onEof();
  #|      return;
  #|    }
  #|    entry.reader = res.body.getReader();
  #|    const pump = () => {
  #|      if (entry.aborted || entry.paused || entry.reading || !entry.reader) return;
  #|      entry.reading = true;
  #|      entry.reader.read().then((step) => {
  #|        entry.reading = false;
  #|        if (entry.aborted) return;
  #|        if (step.done) {
  #|          entry.reader = null;
  #|          rt.sseMap.delete(handle);
  #|          onEof();
  #|          return;
  #|        }
  #|        const u8 = step.value instanceof Uint8Array ? step.value : new Uint8Array(step.value);
  #|        onChunk(u8);
  #|        pump();
  #|      }).catch((e) => {
  #|        entry.reading = false;
  #|        entry.reader = null;
  #|        rt.sseMap.delete(handle);
  #|        if (!entry.aborted) onErr(0, e && e.message ? e.message : "SSE stream error");
  #|      });
  #|    };
  #|    entry.pump = pump;
  #|    pump();
  #|  }).catch((e) => {
  #|    rt.sseMap.delete(handle);
  #|    if (!entry.aborted) onErr(0, e && e.message ? e.message : "SSE fetch error");
  #|  });
  #|  return handle;
  #|}

///|
extern "js" fn js_sse_fetch_set_paused(handle : Int, paused : Bool) -> Unit =
  #|(h, paused) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.sseMap.get(h);
  #|  if (!entry || entry.aborted) return;
  #|  entry.paused = paused;
  #|  if (!paused && typeof entry.pump === "function") entry.pump();
  #|}

///|
extern "js" fn js_sse_fetch_abort(handle : Int) -> Unit =
  #|(h) => {
  #|  const rt = globalThis.__selune_net_rt;
  #|  const entry = rt && rt.sseMap.get(h);
  #|  if (!entry) return;
  #|  entry.aborted = true;
  #|  rt.sseMap.delete(h);
  #|  if (entry.reader) {
  #|    try { entry.reader.cancel().catch(() => {}); } catch (_) {}
  #|    entry.reader = null;
  #|  }
  #|  try { entry.controller.abort(); } catch (_) {}
  #|}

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
  js_net_rt_boot()
  let handle = js_sse_fetch_start(
    url,
    encode_headers_json(headers),
    credentials_to_code(credentials),
    redirect_policy == Deny,
    on_open,
    on_chunk,
    on_eof,
    fn(code, msg) {
      if code == 1 {
        on_error(UnsupportedTarget(msg))
      } else if code == 2 {
        on_error(PolicyDenied(msg))
      } else {
        on_error(TransportError(msg))
      }
    },
  )
  (handle, @web.AbortHandle::new(fn() { js_sse_fetch_abort(handle) }))
}

///|
fn host_sse_fetch_set_paused(stream_handle : Int, paused : Bool) -> Unit {
  if stream_handle > 0 {
    js_sse_fetch_set_paused(stream_handle, paused)
  }
}

///|
/// Native `EventSource` adapter (`EventSourceNative`).
/// Note (`SWB2-014`):
/// - Attaches `onmessage` for unnamed `"message"` events AND `es.addEventListener(name, ...)`
///   for every declared named event type in `SseRequest.event_names`.
/// - Arbitrary server-discovered (undeclared) named `event:` types require `FetchStreamSse`
///   because browser `EventSource` exposes no wildcard event listener API.
/// - On ANY `onerror` or abort, this adapter detaches `onopen`/`onmessage`/`onerror` AND
///   removes every registered named listener via `removeEventListener`, then calls `es.close()`
///   immediately before invoking `onErr` so browser native auto-reconnect NEVER races `SsePort`.
extern "js" fn js_sse_eventsource_start(
  url : String,
  with_credentials : Bool,
  event_names_json : String,
  on_open : () -> Unit,
  on_event : (String, String, String, Bool) -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(url, withCreds, eventNamesJson, onOpen, onEvent, onErr) => {
  #|  if (typeof EventSource !== "function") {
  #|    onErr(1, "EventSource unavailable on this JS host");
  #|    return () => {};
  #|  }
  #|  let parsedNames = [];
  #|  try {
  #|    const raw = JSON.parse(eventNamesJson);
  #|    if (Array.isArray(raw)) parsedNames = raw;
  #|  } catch (_) {}
  #|  for (let i = 0; i < parsedNames.length; i++) {
  #|    const name = typeof parsedNames[i] === "string" ? parsedNames[i] : "";
  #|    if (name === "open" || name === "error") {
  #|      onErr(2, "Native EventSource cannot safely register reserved lifecycle event name: " + name);
  #|      return () => {};
  #|    }
  #|  }
  #|  let closed = false;
  #|  let es;
  #|  try {
  #|    es = new EventSource(url, { withCredentials: withCreds });
  #|  } catch (e) {
  #|    onErr(0, e && e.message ? e.message : "EventSource init failed");
  #|    return () => {};
  #|  }
  #|  const namedHandlers = [];
  #|  const closeNative = () => {
  #|    closed = true;
  #|    es.onopen = null;
  #|    es.onmessage = null;
  #|    es.onerror = null;
  #|    for (let i = 0; i < namedHandlers.length; i++) {
  #|      const pair = namedHandlers[i];
  #|      try {
  #|        if (typeof es.removeEventListener === "function") {
  #|          es.removeEventListener(pair[0], pair[1]);
  #|        }
  #|      } catch (_) {}
  #|    }
  #|    namedHandlers.length = 0;
  #|    try { es.close(); } catch (_) {}
  #|  };
  #|  const dispatchMsg = (ev, fallbackType) => {
  #|    if (closed) return;
  #|    const hasId = typeof ev.lastEventId === "string" && ev.lastEventId.length > 0;
  #|    const evType = ev && typeof ev.type === "string" && ev.type.length > 0 ? ev.type : fallbackType;
  #|    onEvent(String(evType || "message"), String(ev && ev.data != null ? ev.data : ""), hasId ? ev.lastEventId : "", hasId);
  #|  };
  #|  es.onopen = () => { if (!closed) onOpen(); };
  #|  es.onmessage = (ev) => dispatchMsg(ev, "message");
  #|  const seenNames = new Set(["", "message"]);
  #|  if (typeof es.addEventListener === "function") {
  #|    for (let i = 0; i < parsedNames.length; i++) {
  #|      const name = typeof parsedNames[i] === "string" ? parsedNames[i] : "";
  #|      if (seenNames.has(name)) continue;
  #|      seenNames.add(name);
  #|      const handler = (ev) => dispatchMsg(ev, name);
  #|      es.addEventListener(name, handler);
  #|      namedHandlers.push([name, handler]);
  #|    }
  #|  }
  #|  es.onerror = () => {
  #|    if (closed) return;
  #|    // Always close native EventSource and remove all listeners on error so browser
  #|    // built-in auto-reconnect does not race SsePort's retry policy.
  #|    closeNative();
  #|    onErr(0, "EventSource error");
  #|  };
  #|  return () => {
  #|    if (closed) return;
  #|    closeNative();
  #|  };
  #|}

///|
fn host_sse_eventsource_start(
  url : String,
  with_credentials : Bool,
  event_names : Array[String],
  on_open : () -> Unit,
  on_event : (String, String, String?) -> Unit,
  on_error : (SseError) -> Unit,
) -> @web.AbortHandle {
  let name_items : Array[Json] = []
  for name in event_names {
    name_items.push(Json::string(name))
  }
  let event_names_json = Json::array(name_items).stringify()
  let cancel = js_sse_eventsource_start(
    url,
    with_credentials,
    event_names_json,
    on_open,
    fn(ev_type, data, id_str, has_id) {
      on_event(ev_type, data, if has_id { Some(id_str) } else { None })
    },
    fn(code, msg) {
      if code == 1 {
        on_error(UnsupportedTarget(msg))
      } else if code == 2 {
        on_error(UnsupportedCapability(msg))
      } else {
        on_error(TransportError(msg))
      }
    },
  )
  @web.AbortHandle::new(cancel)
}
