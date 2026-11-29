///|
/// Pure MoonBit HTTP/1.1 localhost server & stdio JSON-RPC 2.0 transports
/// for the native MoonBit MCP 2026-07-28 server (`libs/mcp/cmd/server`).

///|
struct HttpRequestHead {
  http_method : String
  url_path : String
  headers : Map[String, String]
  body_prefix : Array[Byte]
}

///|
fn find_crlf_crlf(buf : Array[Byte]) -> Int {
  let n = buf.length()
  if n < 4 {
    return -1
  }
  for i = 0; i + 3 < n; i = i + 1 {
    if buf[i] == b'\r' &&
      buf[i + 1] == b'\n' &&
      buf[i + 2] == b'\r' &&
      buf[i + 3] == b'\n' {
      return i
    }
  }
  -1
}

///|
fn parse_http_head(raw_head : String, body_prefix : Array[Byte]) -> Result[HttpRequestHead, String] {
  let lines = split_char(raw_head, 10)
  if lines.length() == 0 {
    return Err("Empty HTTP request")
  }
  let req_line = trim_ascii(lines[0])
  let sp1 = str_index_of_char(req_line, 32)
  if sp1 <= 0 {
    return Err("Malformed HTTP request line")
  }
  let http_method = str_slice(req_line, 0, sp1)
  let rest = trim_ascii(str_slice(req_line, sp1 + 1, req_line.length()))
  let sp2 = str_index_of_char(rest, 32)
  let raw_target = if sp2 > 0 { str_slice(rest, 0, sp2) } else { rest }
  if raw_target.length() == 0 {
    return Err("Missing HTTP request target")
  }
  let q_idx = str_index_of_char(raw_target, 63)
  let url_path = if q_idx >= 0 {
    str_slice(raw_target, 0, q_idx)
  } else {
    raw_target
  }
  let headers : Map[String, String] = Map([])
  for i = 1; i < lines.length(); i = i + 1 {
    let line = trim_ascii(lines[i])
    if line.length() == 0 {
      continue
    }
    let colon = str_index_of_char(line, 58)
    if colon <= 0 {
      continue
    }
    let key = to_lower_ascii(trim_ascii(str_slice(line, 0, colon)))
    let val = trim_ascii(str_slice(line, colon + 1, line.length()))
    if key == "content-length" {
      match headers.get(key) {
        Some(prev) =>
          if prev != val {
            return Err("Conflicting Content-Length headers")
          }
        None => headers[key] = val
      }
    } else if key == "accept" {
      match headers.get(key) {
        Some(prev) => headers[key] = prev + ", " + val
        None => headers[key] = val
      }
    } else {
      headers[key] = val
    }
  }
  Ok({ http_method, url_path, headers, body_prefix })
}

///|
fn read_http_head(fd : Int) -> Result[HttpRequestHead, Int] {
  let max_header_bytes = 65536
  let acc : Array[Byte] = []
  let tmp : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  while true {
    let hdr_end = find_crlf_crlf(acc)
    if hdr_end >= 0 {
      let head_bytes : Array[Byte] = []
      for i = 0; i < hdr_end; i = i + 1 {
        head_bytes.push(acc[i])
      }
      let body_prefix : Array[Byte] = []
      for i = hdr_end + 4; i < acc.length(); i = i + 1 {
        body_prefix.push(acc[i])
      }
      let raw_head = utf8_decode_lossy(Bytes::from_array(head_bytes))
      match parse_http_head(raw_head, body_prefix) {
        Ok(h) => return Ok(h)
        Err(_) => return Err(400)
      }
    }
    if acc.length() >= max_header_bytes {
      return Err(431)
    }
    let n = srv_tcp_read(fd, tmp, 4096)
    if n <= 0 {
      return Err(400)
    }
    for i = 0; i < n; i = i + 1 {
      acc.push(tmp[i])
    }
  }
  Err(400)
}

///|
fn parse_hex_int(s : String) -> Int? {
  let t = trim_ascii(s)
  if t.length() == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  let mut digits = 0
  for i = 0; i < t.length(); i = i + 1 {
    let c = t[i].to_int()
    if c == 59 {
      break
    }
    let d = if c >= 48 && c <= 57 {
      c - 48
    } else if c >= 97 && c <= 102 {
      c - 97 + 10
    } else if c >= 65 && c <= 70 {
      c - 65 + 10
    } else {
      return None
    }
    acc = (acc << 4) | d.to_int64()
    digits = digits + 1
    if acc > 2147483647L {
      return None
    }
  }
  if digits == 0 { None } else { Some(acc.to_int()) }
}

///|
fn decode_chunked_bytes(raw : Array[Byte], max_bytes : Int) -> Result[Bytes, (Int, String)] {
  let out : Array[Byte] = []
  let mut pos = 0
  let n = raw.length()
  while pos < n {
    let mut line_end = pos
    while line_end + 1 < n && !(raw[line_end] == b'\r' && raw[line_end + 1] == b'\n') {
      line_end = line_end + 1
    }
    if line_end + 1 >= n {
      return Err((400, "Incomplete chunked encoding"))
    }
    let line_bytes : Array[Byte] = []
    for i = pos; i < line_end; i = i + 1 {
      line_bytes.push(raw[i])
    }
    let line_str = utf8_decode_lossy(Bytes::from_array(line_bytes))
    let chunk_len = match parse_hex_int(line_str) {
      Some(cl) => cl
      None => return Err((400, "Invalid chunk length"))
    }
    pos = line_end + 2
    if chunk_len == 0 {
      return Ok(Bytes::from_array(out))
    }
    if out.length() + chunk_len > max_bytes {
      return Err((413, "Request body exceeds limit of \{max_bytes} bytes"))
    }
    if pos + chunk_len > n {
      return Err((400, "Truncated chunk body"))
    }
    for i = 0; i < chunk_len; i = i + 1 {
      out.push(raw[pos + i])
    }
    pos = pos + chunk_len
    if pos + 1 < n && raw[pos] == b'\r' && raw[pos + 1] == b'\n' {
      pos = pos + 2
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn read_bounded_http_body(
  fd : Int,
  head : HttpRequestHead,
  max_bytes : Int,
) -> Result[String, (Int, String)] {
  let is_chunked = match head.headers.get("transfer-encoding") {
    Some(te) => to_lower_ascii(te).contains("chunked")
    None => false
  }
  if is_chunked {
    let raw : Array[Byte] = []
    for b in head.body_prefix {
      raw.push(b)
    }
    let tmp : FixedArray[Byte] = FixedArray::make(8192, b'\x00')
    let raw_cap = max_bytes + 65536
    // Read until terminal 0\r\n\r\n chunk or EOF
    while true {
      let mut has_end = false
      let n = raw.length()
      if n >= 5 {
        for i = 0; i + 4 < n; i = i + 1 {
          if raw[i] == b'0' &&
            raw[i + 1] == b'\r' &&
            raw[i + 2] == b'\n' &&
            raw[i + 3] == b'\r' &&
            raw[i + 4] == b'\n' {
            has_end = true
            break
          }
        }
      }
      if has_end {
        break
      }
      if raw.length() > raw_cap {
        return Err((413, "Request body exceeds limit of \{max_bytes} bytes"))
      }
      let r = srv_tcp_read(fd, tmp, 8192)
      if r <= 0 {
        break
      }
      for i = 0; i < r; i = i + 1 {
        raw.push(tmp[i])
      }
    }
    match decode_chunked_bytes(raw, max_bytes) {
      Ok(b) => return Ok(utf8_decode_lossy(b))
      Err(e) => return Err(e)
    }
  }

  match head.headers.get("content-length") {
    Some(cl_str) => {
      let cl = match parse_int_strict(cl_str) {
        Some(v) =>
          if v < 0 {
            return Err((400, "Invalid negative Content-Length"))
          } else {
            v
          }
        None => return Err((400, "Invalid Content-Length header"))
      }
      if cl > max_bytes {
        return Err((413, "Request body exceeds limit of \{max_bytes} bytes"))
      }
      let body : Array[Byte] = []
      let take0 = if head.body_prefix.length() < cl {
        head.body_prefix.length()
      } else {
        cl
      }
      for i = 0; i < take0; i = i + 1 {
        body.push(head.body_prefix[i])
      }
      let tmp : FixedArray[Byte] = FixedArray::make(8192, b'\x00')
      while body.length() < cl {
        let want = cl - body.length()
        let ask = if want < 8192 { want } else { 8192 }
        let r = srv_tcp_read(fd, tmp, ask)
        if r <= 0 {
          return Err((400, "Truncated HTTP request body"))
        }
        for i = 0; i < r; i = i + 1 {
          body.push(tmp[i])
        }
      }
      Ok(utf8_decode_lossy(Bytes::from_array(body)))
    }
    None => {
      if head.body_prefix.length() > max_bytes {
        return Err((413, "Request body exceeds limit of \{max_bytes} bytes"))
      }
      Ok(utf8_decode_lossy(Bytes::from_array(head.body_prefix)))
    }
  }
}

///|
fn http_reason_phrase(status : Int) -> String {
  match status {
    200 => "OK"
    202 => "Accepted"
    400 => "Bad Request"
    401 => "Unauthorized"
    403 => "Forbidden"
    404 => "Not Found"
    406 => "Not Acceptable"
    413 => "Payload Too Large"
    431 => "Request Header Fields Too Large"
    500 => "Internal Server Error"
    _ => "Status"
  }
}

///|
fn send_http_response(
  fd : Int,
  status : Int,
  headers : Array[(String, String)],
  body_text : String,
) -> Unit {
  let body_bytes = @utf8.encode(body_text)
  let buf = StringBuilder()
  buf.write_string("HTTP/1.1 \{status} \{http_reason_phrase(status)}\r\n")
  for pair in headers {
    let (k, v) = pair
    buf.write_string("\{k}: \{v}\r\n")
  }
  buf.write_string("Content-Length: \{body_bytes.length()}\r\n")
  buf.write_string("Connection: close\r\n\r\n")
  let head_bytes = @utf8.encode(buf.to_string())
  let _ = srv_write_fd_bytes(fd, head_bytes)
  if body_bytes.length() > 0 {
    let _ = srv_write_fd_bytes(fd, body_bytes)
  }
}

///|
fn send_json_error(
  fd : Int,
  status : Int,
  code : Int,
  message : String,
  extra_headers? : Array[(String, String)] = [],
) -> Unit {
  let hdrs : Array[(String, String)] = [("Content-Type", "application/json")]
  for eh in extra_headers {
    hdrs.push(eh)
  }
  send_http_response(fd, status, hdrs, jsonrpc_err(j_null(), code, message).stringify())
}

///|
fn handle_http_connection(
  fd : Int,
  opts : ServerOpts,
  auth_required : Bool,
  pid : Int,
) -> Unit {
  let head = match read_http_head(fd) {
    Ok(h) => h
    Err(st) => {
      send_json_error(fd, st, -32600, "Malformed HTTP request")
      return
    }
  }
  if head.http_method == "GET" && head.url_path == "/healthz" {
    let body = j_obj([
      ("status", j_str("ok")),
      ("stateless", j_bool(true)),
      ("protocolVersion", j_str(@mcp.MCP_PROTOCOL_VERSION)),
      ("instanceId", j_str(opts.instance_id)),
      ("authRequired", j_bool(auth_required)),
      ("rbacEnabled", j_bool(opts.auth_policy_raw is Some(_))),
      ("principalCount", j_int(opts.auth_principals.length())),
    ]).stringify()
    send_http_response(
      fd,
      200,
      [
        ("Content-Type", "application/json"),
        ("MCP-Protocol-Version", @mcp.MCP_PROTOCOL_VERSION),
        ("X-Stateless-Instance", opts.instance_id),
      ],
      body,
    )
    return
  }

  if head.http_method != "POST" || head.url_path != "/mcp" {
    send_http_response(
      fd,
      404,
      [("Content-Type", "application/json")],
      j_obj([("error", j_str("Use POST /mcp or GET /healthz"))]).stringify(),
    )
    return
  }

  // 1. Strict Origin, cross-origin Fetch Metadata/Referer, & loopback Host check (HTTP 403)
  match validate_http_origin(head.headers, opts) {
    Ok(_) => ()
    Err(msg) => {
      send_json_error(fd, 403, @mcp.MCP_ERR_HEADER_VALIDATION, msg)
      return
    }
  }

  // 2. Client Authentication (Bearer token -> principal lookup; HTTP 401)
  let principal = match authenticate_bearer_header(head.headers.get("authorization"), opts) {
    Some(p) => p
    None => {
      send_json_error(
        fd,
        401,
        @mcp.MCP_ERR_HEADER_VALIDATION,
        "Unauthorized: valid Bearer token required",
        extra_headers=[("WWW-Authenticate", "Bearer realm=\"moonbit-agentic-mcp\"")],
      )
      return
    }
  }

  // 3. Accept header compatibility (HTTP 406)
  if !is_accept_header_compatible(head.headers.get("accept")) {
    send_json_error(
      fd,
      406,
      @mcp.MCP_ERR_HEADER_VALIDATION,
      "Not Acceptable: application/json required",
    )
    return
  }

  // 4. Required MCP-Protocol-Version header (HTTP 400 + JSON-RPC -32020)
  let proto_hdr = match head.headers.get("mcp-protocol-version") {
    Some(v) => trim_ascii(v)
    None => ""
  }
  if proto_hdr.length() == 0 || !@mcp.is_supported_protocol_version(proto_hdr) {
    let msg = if proto_hdr.length() > 0 {
      "Unsupported MCP-Protocol-Version: \{proto_hdr}"
    } else {
      "Missing required MCP-Protocol-Version header"
    }
    send_json_error(fd, 400, @mcp.MCP_ERR_HEADER_VALIDATION, msg)
    return
  }

  // 5. Bounded body read (HTTP 413 on oversized request)
  let raw_body = match read_bounded_http_body(fd, head, opts.max_body_bytes) {
    Ok(b) => b
    Err((st, msg)) => {
      send_json_error(fd, st, @mcp.MCP_ERR_HEADER_VALIDATION, msg)
      return
    }
  }

  // 6. Parse JSON-RPC 2.0 body (HTTP 400 / -32700 on parse error)
  let msg = @json.parse(raw_body) catch {
    _ => {
      send_json_error(fd, 400, -32700, "Parse error")
      return
    }
  }

  let http_meta : HttpMeta = {
    protocol_version: proto_hdr,
    mcp_method: head.headers.get("mcp-method"),
    mcp_name: head.headers.get("mcp-name"),
    traceparent: head.headers.get("traceparent"),
    principal,
  }

  match handle_json_rpc(opts, msg, Some(http_meta), pid) {
    NoResponse =>
      send_http_response(
        fd,
        202,
        [
          ("MCP-Protocol-Version", @mcp.MCP_PROTOCOL_VERSION),
          ("X-Stateless-Instance", opts.instance_id),
        ],
        "",
      )
    Response(status, body) => {
      let req_method = j_get_str(msg, "method")
      let cache_ctrl = if req_method == Some("tools/list") {
        let ttl_s = @mcp.MCP_TOOLS_LIST_TTL_MS / 1000
        "public, max-age=\{ttl_s}"
      } else {
        "no-store"
      }
      let resp_headers : Array[(String, String)] = [
        ("Content-Type", "application/json"),
        ("MCP-Protocol-Version", @mcp.MCP_PROTOCOL_VERSION),
        ("X-Stateless-Instance", opts.instance_id),
        ("Cache-Control", cache_ctrl),
      ]
      match req_method {
        Some(m) => {
          resp_headers.push(("Mcp-Method", m))
          if m == "tools/call" {
            match j_get(msg, "params") {
              Some(p) =>
                match j_get_str(p, "name") {
                  Some(tn) => resp_headers.push(("Mcp-Name", tn))
                  None => ()
                }
              None => ()
            }
          }
        }
        None => ()
      }
      let resp_tp : String? = match j_get(body, "result") {
        Some(res_obj) =>
          match j_get(res_obj, "_meta") {
            Some(meta_obj) =>
              match j_get_str(meta_obj, "traceparent") {
                Some(tp) => Some(tp)
                None => http_meta.traceparent
              }
            None => http_meta.traceparent
          }
        None => http_meta.traceparent
      }
      match resp_tp {
        Some(tp) => if tp.length() > 0 { resp_headers.push(("traceparent", tp)) }
        None => ()
      }
      send_http_response(fd, status, resp_headers, body.stringify())
    }
  }
}

///|
fn start_http(opts : ServerOpts, pid : Int) -> Unit {
  let auth_required = opts.auth_principals.length() > 0
  // Refuse unauthenticated binding on non-loopback interfaces (P0-13)
  if !is_loopback_host(opts.host) && !auth_required {
    srv_write_stderr(
      "ERROR: Refusing to bind MCP HTTP server on non-loopback interface without --auth-token/--auth-policy.\n",
    )
    @env.exit(2)
  }
  let (listen_fd, bound_port) = match srv_tcp_listen(opts.host, opts.port) {
    Ok(v) => v
    Err(msg) => {
      srv_write_stderr("ERROR: \{msg}\n")
      @env.exit(1)
      (-1, 0)
    }
  }
  let allowed_roots_json : Array[Json] = []
  for r in opts.allow_repos {
    allowed_roots_json.push(j_str(r))
  }
  let listen_event = j_obj([
    ("event", j_str("listening")),
    ("transport", j_str("http")),
    ("host", j_str(opts.host)),
    ("port", j_int(bound_port)),
    ("protocolVersion", j_str(@mcp.MCP_PROTOCOL_VERSION)),
    ("stateless", j_bool(true)),
    ("instanceId", j_str(opts.instance_id)),
    ("authRequired", j_bool(auth_required)),
    ("rbacEnabled", j_bool(opts.auth_policy_raw is Some(_))),
    ("allowedRoots", j_arr(allowed_roots_json)),
    ("startedAtMs", Json::number(srv_now_ms().to_double())),
  ]).stringify()
  srv_write_stderr(listen_event + "\n")

  let mut consecutive_errs = 0
  while consecutive_errs < 64 {
    let cfd = srv_tcp_accept(listen_fd)
    if cfd < 0 {
      consecutive_errs = consecutive_errs + 1
      continue
    }
    consecutive_errs = 0
    handle_http_connection(cfd, opts, auth_required, pid)
    srv_tcp_close(cfd)
  }
  srv_tcp_close(listen_fd)
}

///|
fn start_stdio(opts : ServerOpts, pid : Int) -> Unit {
  let mut running = true
  while running {
    match srv_read_stdin_line() {
      None => running = false
      Some(line) => {
        let trimmed = trim_ascii(line)
        if trimmed.length() == 0 {
          continue
        }
        let msg = @json.parse(trimmed) catch {
          _ => {
            srv_write_stdout(jsonrpc_err(j_null(), -32700, "Parse error").stringify() + "\n")
            continue
          }
        }
        match handle_json_rpc(opts, msg, None, pid) {
          NoResponse => ()
          Response(_, body) => srv_write_stdout(body.stringify() + "\n")
        }
      }
    }
  }
}

///|
fn main {
  let pid = srv_init_pid()
  let raw_args = @env.args()
  let cli_args : Array[String] = []
  for i = 1; i < raw_args.length(); i = i + 1 {
    cli_args.push(raw_args[i])
  }
  let opts = match parse_cli_opts(cli_args, pid) {
    Ok(o) => o
    Err(msg) => {
      srv_write_stderr("ERROR: \{msg}\n")
      @env.exit(2)
      return
    }
  }
  if opts.show_help {
    srv_write_stdout(usage_text())
    return
  }
  if opts.transport == "http" {
    start_http(opts, pid)
  } else {
    start_stdio(opts, pid)
  }
}
