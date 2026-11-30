///|
/// WHATWG-aligned URL/origin canonicalization, RFC 9110 header validation,
/// credential authorization, and capability-policy compatibility (`SWB2-010`, `SWB2-011`, `SWB2-014`).
/// Every check runs purely in MoonBit BEFORE any host network call is dispatched.

///|
#derive(Eq, Debug)
pub(all) struct ParsedUrl {
  scheme : String
  host : String
  port : Int?
  origin : String
  path_and_query : String
  canonical_url : String
  redacted_url : String
}

///|
fn is_ascii_alpha(cu : Int) -> Bool {
  (cu >= 65 && cu <= 90) || (cu >= 97 && cu <= 122)
}

///|
fn is_ascii_digit(cu : Int) -> Bool {
  cu >= 48 && cu <= 57
}

///|
fn is_ascii_alnum(cu : Int) -> Bool {
  is_ascii_alpha(cu) || is_ascii_digit(cu)
}

///|
fn ascii_lower(s : String) -> String {
  let n = s.length()
  let mut has_upper = false
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      has_upper = true
      break
    }
  }
  if !has_upper {
    return s
  }
  let buf = StringBuilder()
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      buf.write_char((cu + 32).unsafe_to_char())
    } else {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn trim_ascii_ows(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n {
    let cu = s.code_unit_at(start).to_int()
    if cu == 32 || cu == 9 {
      start += 1
    } else {
      break
    }
  }
  let mut end = n
  while end > start {
    let cu = s.code_unit_at(end - 1).to_int()
    if cu == 32 || cu == 9 {
      end -= 1
    } else {
      break
    }
  }
  s[start:end].to_owned()
}

///|
fn default_port_for_scheme(scheme : String) -> Int? {
  if scheme == "http" || scheme == "ws" {
    Some(80)
  } else if scheme == "https" || scheme == "wss" {
    Some(443)
  } else {
    None
  }
}

///|
fn is_supported_network_scheme(scheme : String) -> Bool {
  scheme == "http" || scheme == "https" || scheme == "ws" || scheme == "wss"
}

///|
fn contains_raw_control_or_backslash(s : String) -> Bool {
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    // Reject ASCII controls (0x00..=0x1F, 0x7F) and ambiguous backslash (0x5C).
    if cu <= 31 || cu == 127 || cu == 92 {
      return true
    }
  }
  false
}

///|
fn find_char_from(s : String, target : Int, start : Int) -> Int {
  let n = s.length()
  for i = start; i < n; i = i + 1 {
    if s.code_unit_at(i).to_int() == target {
      return i
    }
  }
  -1
}

///|
fn parse_port_str(port_str : String) -> Result[Int, String] {
  let n = port_str.length()
  if n == 0 || n > 5 {
    return Err("invalid port")
  }
  let mut val = 0
  for i = 0; i < n; i = i + 1 {
    let cu = port_str.code_unit_at(i).to_int()
    if !is_ascii_digit(cu) {
      return Err("non-digit character in port")
    }
    val = val * 10 + (cu - 48)
  }
  if val < 1 || val > 65535 {
    return Err("port out of range 1..=65535")
  }
  Ok(val)
}

///|
fn is_valid_host_char(cu : Int) -> Bool {
  is_ascii_alnum(cu) || cu == 45 || cu == 46 // '-' or '.'
}

///|
fn is_valid_ipv6_char(cu : Int) -> Bool {
  is_ascii_digit(cu) ||
  (cu >= 97 && cu <= 102) ||
  (cu >= 65 && cu <= 70) ||
  cu == 58 ||
  cu == 46
}

///|
fn parse_authority(authority : String) -> Result[(String, Int?), String] {
  let n = authority.length()
  if n == 0 {
    return Err("empty URL host")
  }
  // Reject userinfo (`user:pass@` or `@`) and spaces/tabs in authority.
  for i = 0; i < n; i = i + 1 {
    let cu = authority.code_unit_at(i).to_int()
    if cu == 64 {
      return Err("userinfo ('@') is forbidden in network URLs")
    }
    if cu == 32 || cu == 9 {
      return Err("whitespace is forbidden in URL authority")
    }
  }
  if authority.code_unit_at(0).to_int() == 91 {
    // Bracketed IPv6 literal `[...]` optionally followed by `:port`.
    let close_idx = find_char_from(authority, 93, 1)
    if close_idx <= 1 {
      return Err("malformed IPv6 host literal")
    }
    for i = 1; i < close_idx; i = i + 1 {
      if !is_valid_ipv6_char(authority.code_unit_at(i).to_int()) {
        return Err("invalid character in IPv6 host")
      }
    }
    let host = ascii_lower(authority[0:close_idx + 1].to_owned())
    if close_idx + 1 == n {
      return Ok((host, None))
    }
    if authority.code_unit_at(close_idx + 1).to_int() != 58 {
      return Err("unexpected character after IPv6 host")
    }
    let port_raw = authority[close_idx + 2:n].to_owned()
    match parse_port_str(port_raw) {
      Ok(p) => Ok((host, Some(p)))
      Err(e) => Err(e)
    }
  } else {
    let colon_idx = find_char_from(authority, 58, 0)
    let (host_raw, port_opt) : (String, Int?) = if colon_idx < 0 {
      (authority, None)
    } else {
      // Reject multiple colons outside IPv6 brackets.
      if find_char_from(authority, 58, colon_idx + 1) >= 0 {
        return Err("multiple colons in non-IPv6 authority")
      }
      let h = authority[0:colon_idx].to_owned()
      let p_str = authority[colon_idx + 1:n].to_owned()
      let p = match parse_port_str(p_str) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      (h, Some(p))
    }
    if host_raw.length() == 0 {
      return Err("empty URL host")
    }
    let host = ascii_lower(host_raw)
    if host.code_unit_at(0).to_int() == 46 ||
      host.code_unit_at(host.length() - 1).to_int() == 46 {
      return Err("leading or trailing dot in host")
    }
    let mut prev_dot = false
    for i = 0; i < host.length(); i = i + 1 {
      let cu = host.code_unit_at(i).to_int()
      if !is_valid_host_char(cu) {
        return Err("invalid character in host")
      }
      if cu == 46 {
        if prev_dot {
          return Err("empty label in host")
        }
        prev_dot = true
      } else {
        prev_dot = false
      }
    }
    Ok((host, port_opt))
  }
}

///|
fn build_parsed_url(
  scheme : String,
  host : String,
  raw_port : Int?,
  raw_path_and_query : String,
) -> ParsedUrl {
  let def_port = default_port_for_scheme(scheme)
  let effective_port : Int? = match (raw_port, def_port) {
    (Some(p), Some(dp)) => if p == dp { None } else { Some(p) }
    (Some(p), None) => Some(p)
    (None, _) => None
  }
  let origin = match effective_port {
    None => scheme + "://" + host
    Some(p) => scheme + "://" + host + ":" + p.to_string()
  }
  // Strip fragment (`#...`) from network request target.
  let hash_idx = find_char_from(raw_path_and_query, 35, 0)
  let no_frag = if hash_idx >= 0 {
    raw_path_and_query[0:hash_idx].to_owned()
  } else {
    raw_path_and_query
  }
  let path_and_query = if no_frag.length() == 0 {
    "/"
  } else if no_frag.code_unit_at(0).to_int() == 63 {
    "/" + no_frag
  } else if no_frag.code_unit_at(0).to_int() != 47 {
    "/" + no_frag
  } else {
    no_frag
  }
  // Redacted URL strips query string (`?...`) so traces never leak tokens/secrets.
  let q_idx = find_char_from(path_and_query, 63, 0)
  let path_only = if q_idx >= 0 {
    path_and_query[0:q_idx].to_owned()
  } else {
    path_and_query
  }
  {
    scheme,
    host,
    port: effective_port,
    origin,
    path_and_query,
    canonical_url: origin + path_and_query,
    redacted_url: origin + path_only,
  }
}

///|
/// Parses an absolute `http`/`https`/`ws`/`wss` URL without relative fallback.
pub fn parse_absolute_url(raw : String) -> Result[ParsedUrl, String] {
  if raw.length() == 0 {
    return Err("empty URL")
  }
  if contains_raw_control_or_backslash(raw) {
    return Err("URL contains control character or ambiguous backslash")
  }
  // Reject leading or trailing whitespace.
  if raw.code_unit_at(0).to_int() == 32 ||
    raw.code_unit_at(raw.length() - 1).to_int() == 32 {
    return Err("URL contains leading or trailing space")
  }
  // Find `://` scheme delimiter.
  let colon_idx = find_char_from(raw, 58, 0)
  if colon_idx <= 0 {
    return Err("missing URL scheme")
  }
  let scheme_raw = raw[0:colon_idx].to_owned()
  if !is_ascii_alpha(scheme_raw.code_unit_at(0).to_int()) {
    return Err("invalid URL scheme start")
  }
  for i = 1; i < scheme_raw.length(); i = i + 1 {
    let cu = scheme_raw.code_unit_at(i).to_int()
    if !is_ascii_alnum(cu) && cu != 43 && cu != 45 && cu != 46 {
      return Err("invalid character in URL scheme")
    }
  }
  let scheme = ascii_lower(scheme_raw)
  if !is_supported_network_scheme(scheme) {
    return Err("disallowed URL scheme: " + scheme)
  }
  if colon_idx + 2 >= raw.length() ||
    raw.code_unit_at(colon_idx + 1).to_int() != 47 ||
    raw.code_unit_at(colon_idx + 2).to_int() != 47 {
    return Err("malformed scheme delimiter; expected '://'")
  }
  let after_slashes = colon_idx + 3
  // Authority ends at first '/', '?', or '#'.
  let mut auth_end = raw.length()
  for i = after_slashes; i < raw.length(); i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 47 || cu == 63 || cu == 35 {
      auth_end = i
      break
    }
  }
  let authority = raw[after_slashes:auth_end].to_owned()
  let rest = raw[auth_end:raw.length()].to_owned()
  // Reject spaces inside rest of URL.
  for i = 0; i < rest.length(); i = i + 1 {
    if rest.code_unit_at(i).to_int() == 32 {
      return Err("unencoded space in URL path or query")
    }
  }
  let (host, port_opt) = match parse_authority(authority) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok(build_parsed_url(scheme, host, port_opt, rest))
}

///|
/// Canonicalizes an origin string (e.g. `"HTTPS://API.EXAMPLE.COM:443"` -> `"https://api.example.com"`).
pub fn canonicalize_origin(raw : String) -> Result[String, String] {
  match parse_absolute_url(raw) {
    Ok(p) => Ok(p.origin)
    Err(e) => Err(e)
  }
}

///|
fn resolve_relative_path(base_path : String, rel : String) -> String {
  if rel.length() == 0 {
    return base_path
  }
  if rel.code_unit_at(0).to_int() == 47 {
    return rel
  }
  if rel.code_unit_at(0).to_int() == 63 {
    let q_idx = find_char_from(base_path, 63, 0)
    let stripped = if q_idx >= 0 { base_path[0:q_idx].to_owned() } else { base_path }
    return stripped + rel
  }
  // Directory join against base_path.
  let q_idx = find_char_from(base_path, 63, 0)
  let p_only = if q_idx >= 0 { base_path[0:q_idx].to_owned() } else { base_path }
  let mut last_slash = -1
  for i = 0; i < p_only.length(); i = i + 1 {
    if p_only.code_unit_at(i).to_int() == 47 {
      last_slash = i
    }
  }
  let prefix = if last_slash >= 0 {
    p_only[0:last_slash + 1].to_owned()
  } else {
    "/"
  }
  prefix + rel
}

///|
/// Parses `raw` against an application-controlled `base_url` (`SWB2-010`).
/// Rejects raw controls, backslashes, userinfo, network-path `//` bypasses, and disallowed schemes.
pub fn parse_and_resolve_url(
  raw : String,
  base_url : String,
) -> Result[ParsedUrl, String] {
  let base = match parse_absolute_url(base_url) {
    Ok(b) => b
    Err(e) => return Err("invalid base_url: " + e)
  }
  if raw.length() == 0 {
    return Err("empty URL")
  }
  if contains_raw_control_or_backslash(raw) {
    return Err("URL contains control character or ambiguous backslash")
  }
  if raw.code_unit_at(0).to_int() == 32 ||
    raw.code_unit_at(raw.length() - 1).to_int() == 32 {
    return Err("URL contains leading or trailing space")
  }
  // Explicitly reject scheme-relative / network-path authority bypasses (`//evil.com/...`).
  if raw.length() >= 2 &&
    raw.code_unit_at(0).to_int() == 47 &&
    raw.code_unit_at(1).to_int() == 47 {
    return Err("network-path ('//') authority bypass is forbidden")
  }
  // Check if there is a scheme prefix before any '/', '?', or '#'.
  let mut first_delim = raw.length()
  let mut first_colon = -1
  for i = 0; i < raw.length(); i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 58 && first_colon < 0 {
      first_colon = i
    }
    if cu == 47 || cu == 63 || cu == 35 {
      first_delim = i
      break
    }
  }
  if first_colon >= 0 && first_colon < first_delim {
    // Has an explicit scheme -> must parse strictly as an absolute network URL.
    return parse_absolute_url(raw)
  }
  // Reject spaces inside relative path/query.
  for i = 0; i < raw.length(); i = i + 1 {
    if raw.code_unit_at(i).to_int() == 32 {
      return Err("unencoded space in relative URL")
    }
  }
  let resolved_path = resolve_relative_path(base.path_and_query, raw)
  Ok(build_parsed_url(base.scheme, base.host, base.port, resolved_path))
}

///|
fn string_array_contains(arr : Array[String], needle : String) -> Bool {
  for item in arr {
    if item == needle {
      return true
    }
  }
  false
}

///|
fn origin_in_list(list : Array[String], target_origin : String) -> Bool {
  for item in list {
    match canonicalize_origin(item) {
      Ok(c) => if c == target_origin { return true }
      Err(_) => if ascii_lower(item) == target_origin { return true }
    }
  }
  false
}

///|
fn connect_src_allows(
  policy : OriginPolicy,
  base_origin : String,
  target_origin : String,
) -> Bool {
  if policy.connect_src_origins.length() == 0 {
    return true
  }
  for item in policy.connect_src_origins {
    let lower = ascii_lower(item)
    if lower == "'self'" || lower == "self" {
      if target_origin == base_origin {
        return true
      }
    } else {
      match canonicalize_origin(item) {
        Ok(c) => if c == target_origin { return true }
        Err(_) => ()
      }
    }
  }
  false
}

///|
/// Authorizes an HTTP or SSE request URL against `OriginPolicy` BEFORE any I/O (`SWB2-010`).
pub fn authorize_http_url(
  raw_url : String,
  policy : OriginPolicy,
) -> Result[ParsedUrl, HttpError] {
  let base = match parse_absolute_url(policy.base_url) {
    Ok(b) => b
    Err(e) => return Err(PolicyDenied("invalid OriginPolicy base_url: " + e))
  }
  let parsed = match parse_and_resolve_url(raw_url, policy.base_url) {
    Ok(p) => p
    Err(e) => return Err(PolicyDenied(e))
  }
  if parsed.scheme != "http" && parsed.scheme != "https" {
    return Err(PolicyDenied("HTTP requires http or https scheme, got: " + parsed.scheme))
  }
  if parsed.scheme == "http" && !policy.allow_insecure_http {
    return Err(PolicyDenied("insecure http scheme is disallowed by OriginPolicy"))
  }
  if !string_array_contains(policy.allowed_schemes, parsed.scheme) {
    return Err(PolicyDenied("scheme not in allowed_schemes: " + parsed.scheme))
  }
  let same_origin = parsed.origin == base.origin
  if !same_origin && !origin_in_list(policy.allowed_origins, parsed.origin) {
    return Err(PolicyDenied("unauthorized cross-origin destination: " + parsed.origin))
  }
  if !connect_src_allows(policy, base.origin, parsed.origin) {
    return Err(PolicyDenied("origin denied by connect-src policy: " + parsed.origin))
  }
  Ok(parsed)
}

///|
/// Canonical WebSocket equivalent of an HTTP(S) base origin (`https` -> `wss`, `http` -> `ws`).
fn ws_same_origin_from_base(base : ParsedUrl) -> String? {
  if base.scheme == "https" {
    let p = build_parsed_url("wss", base.host, base.port, "/")
    Some(p.origin)
  } else if base.scheme == "http" {
    let p = build_parsed_url("ws", base.host, base.port, "/")
    Some(p.origin)
  } else if base.scheme == "wss" || base.scheme == "ws" {
    Some(base.origin)
  } else {
    None
  }
}

///|
/// Authorizes a WebSocket URL and credential policy against `OriginPolicy` BEFORE connecting (`SWB2-010`).
pub fn authorize_ws_url(
  raw_url : String,
  credentials : CredentialsMode,
  policy : OriginPolicy,
) -> Result[ParsedUrl, String] {
  let base = match parse_absolute_url(policy.base_url) {
    Ok(b) => b
    Err(e) => return Err("invalid OriginPolicy base_url: " + e)
  }
  let ws_base_origin = match ws_same_origin_from_base(base) {
    Some(o) => o
    None => return Err("cannot derive ws origin from base_url")
  }
  // Allow relative WS paths like "/ws" by resolving against the derived ws(s) base origin.
  let parsed = match parse_and_resolve_url(raw_url, ws_base_origin) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if parsed.scheme != "ws" && parsed.scheme != "wss" {
    return Err("WebSocket requires ws or wss scheme, got: " + parsed.scheme)
  }
  if parsed.scheme == "ws" && !policy.allow_insecure_ws {
    return Err("insecure ws scheme is disallowed by OriginPolicy")
  }
  if !string_array_contains(policy.allowed_schemes, parsed.scheme) {
    return Err("scheme not in allowed_schemes: " + parsed.scheme)
  }
  let same_origin = parsed.origin == ws_base_origin
  if !same_origin && !origin_in_list(policy.allowed_origins, parsed.origin) {
    return Err("unauthorized WebSocket origin: " + parsed.origin)
  }
  if !connect_src_allows(policy, ws_base_origin, parsed.origin) {
    return Err("WebSocket origin denied by connect-src policy: " + parsed.origin)
  }
  // Browser WebSockets always carry ambient browser cookies/credentials; reject conflicting Omit
  // or unauthorized cross-origin credentials.
  match credentials {
    Omit =>
      return Err(
        "browser WebSocket cannot enforce CredentialsMode::Omit; ambient credentials are browser-managed",
      )
    SameOrigin =>
      if !same_origin {
        return Err(
          "cross-origin WebSocket sends browser-managed credentials; explicit CredentialsMode::Include(approved_origin~) required",
        )
      }
    Include(approved_origin~) => {
      let canon_approved = match canonicalize_origin(approved_origin) {
        Ok(c) => c
        Err(e) => return Err("invalid approved_origin: " + e)
      }
      if canon_approved != parsed.origin {
        return Err("approved_origin does not match WebSocket destination origin")
      }
      if !same_origin &&
        !origin_in_list(policy.credentialed_origins, parsed.origin) {
        return Err("cross-origin WebSocket origin not authorized in credentialed_origins")
      }
    }
  }
  Ok(parsed)
}

///|
/// Authorizes HTTP/SSE credentials mode against `OriginPolicy` and resolved `ParsedUrl` (`SWB2-010`).
pub fn authorize_credentials(
  credentials : CredentialsMode,
  parsed : ParsedUrl,
  policy : OriginPolicy,
) -> Result[Unit, HttpError] {
  let base = match parse_absolute_url(policy.base_url) {
    Ok(b) => b
    Err(e) => return Err(PolicyDenied("invalid OriginPolicy base_url: " + e))
  }
  let same_origin = parsed.origin == base.origin
  match credentials {
    Omit | SameOrigin => Ok(())
    Include(approved_origin~) => {
      let canon_approved = match canonicalize_origin(approved_origin) {
        Ok(c) => c
        Err(e) =>
          return Err(
            PolicyDenied("invalid CredentialsMode::Include approved_origin: " + e),
          )
      }
      if canon_approved != parsed.origin {
        return Err(
          PolicyDenied(
            "CredentialsMode::Include approved_origin (" +
            canon_approved +
            ") does not match destination (" +
            parsed.origin +
            ")",
          ),
        )
      }
      if !same_origin &&
        !origin_in_list(policy.credentialed_origins, parsed.origin) {
        return Err(
          PolicyDenied(
            "cross-origin credentialed request requires explicit OriginPolicy.credentialed_origins approval: " +
            parsed.origin,
          ),
        )
      }
      Ok(())
    }
  }
}

// ============================================================================
// RFC 9110 Header Token & Field Value Validation (`SWB2-010`)
// ============================================================================

///|
/// RFC 9110 §5.6.2 `tchar` check.
fn is_rfc9110_tchar(cu : Int) -> Bool {
  if is_ascii_alnum(cu) {
    return true
  }
  cu == 33 || // '!'
  cu == 35 || // '#'
  cu == 36 || // '$'
  cu == 37 || // '%'
  cu == 38 || // '&'
  cu == 39 || // '\''
  cu == 42 || // '*'
  cu == 43 || // '+'
  cu == 45 || // '-'
  cu == 46 || // '.'
  cu == 94 || // '^'
  cu == 95 || // '_'
  cu == 96 || // '`'
  cu == 124 || // '|'
  cu == 126 // '~'
}

///|
pub fn is_valid_header_name(name : String) -> Bool {
  let n = name.length()
  if n == 0 {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if !is_rfc9110_tchar(name.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
/// Rejects NUL, CR, LF, ASCII control bytes (except HTAB 0x09), DEL, and non-Latin1 (>0xFF).
pub fn is_valid_header_value(value : String) -> Bool {
  let n = value.length()
  for i = 0; i < n; i = i + 1 {
    let cu = value.code_unit_at(i).to_int()
    if cu == 0 || cu == 10 || cu == 13 || cu == 127 || cu > 255 {
      return false
    }
    if cu < 32 && cu != 9 {
      return false
    }
  }
  true
}

///|
/// WHATWG Fetch forbidden / browser-owned / adapter-owned request header names (lowercase).
pub fn is_forbidden_request_header(lower_name : String) -> Bool {
  if lower_name.has_prefix("sec-") || lower_name.has_prefix("proxy-") {
    return true
  }
  lower_name == "accept-charset" ||
  lower_name == "accept-encoding" ||
  lower_name == "access-control-request-headers" ||
  lower_name == "access-control-request-method" ||
  lower_name == "connection" ||
  lower_name == "content-length" ||
  lower_name == "cookie" ||
  lower_name == "cookie2" ||
  lower_name == "date" ||
  lower_name == "dnt" ||
  lower_name == "expect" ||
  lower_name == "host" ||
  lower_name == "keep-alive" ||
  lower_name == "origin" ||
  lower_name == "referer" ||
  lower_name == "set-cookie" ||
  lower_name == "te" ||
  lower_name == "trailer" ||
  lower_name == "transfer-encoding" ||
  lower_name == "upgrade" ||
  lower_name == "via" ||
  lower_name == "x-http-method" ||
  lower_name == "x-http-method-override" ||
  lower_name == "x-method-override"
}

///|
fn is_singleton_header(lower_name : String) -> Bool {
  lower_name == "authorization" ||
  lower_name == "content-type" ||
  lower_name == "content-encoding" ||
  lower_name == "content-language" ||
  lower_name == "content-location" ||
  lower_name == "idempotency-key" ||
  lower_name == "if-match" ||
  lower_name == "if-modified-since" ||
  lower_name == "if-unmodified-since" ||
  lower_name == "last-event-id" ||
  lower_name == "max-forwards" ||
  lower_name == "range" ||
  lower_name == "user-agent" ||
  lower_name == "x-requested-with"
}

///|
/// Validates, normalizes (lowercase token names), and checks forbidden & duplicate header rules.
/// `extra_forbidden` lets SSE reject adapter-owned headers (such as caller-forged `last-event-id`).
pub fn validate_request_headers(
  headers : Array[HttpHeader],
  policy : OriginPolicy,
  extra_forbidden~ : Array[String] = [],
) -> Result[Array[HttpHeader], HttpError] {
  let out : Array[HttpHeader] = []
  let seen : Map[String, Int] = Map([])
  for h in headers {
    if !is_valid_header_name(h.name) {
      return Err(PolicyDenied("invalid RFC 9110 header token name: " + h.name))
    }
    if !is_valid_header_value(h.value) {
      return Err(
        PolicyDenied("invalid control character in header value for: " + h.name),
      )
    }
    let lower = ascii_lower(h.name)
    if is_forbidden_request_header(lower) ||
      string_array_contains(extra_forbidden, lower) {
      return Err(
        PolicyDenied("forbidden or adapter-owned request header: " + lower),
      )
    }
    let count = match seen.get(lower) {
      Some(c) => c
      None => 0
    }
    if count >= 1 {
      if is_singleton_header(lower) ||
        !string_array_contains(policy.allowed_duplicate_headers, lower) {
        return Err(PolicyDenied("disallowed duplicate header: " + lower))
      }
    }
    seen[lower] = count + 1
    out.push({ name: lower, value: trim_ascii_ows(h.value) })
  }
  Ok(out)
}

///|
/// Resolves effective redirect policy (`Deny` cannot be weakened by a request override).
pub fn resolve_redirect_policy(
  req_override : RedirectPolicy?,
  policy : OriginPolicy,
) -> Result[RedirectPolicy, HttpError] {
  match (policy.redirect_policy, req_override) {
    (Deny, Some(AllowBrowserManaged)) =>
      Err(
        PolicyDenied(
          "request cannot weaken OriginPolicy RedirectPolicy::Deny to AllowBrowserManaged",
        ),
      )
    (_, Some(r)) => Ok(r)
    (p, None) => Ok(p)
  }
}

///|
/// Enforces HTTP capability-policy compatibility BEFORE any I/O (`SWB2-010`, `SWB2-011`).
/// - Strict Fetch rejects `UploadRequired` / `Bidirectional` before dispatch.
/// - `PolicyGatedXhr` rejects `CredentialsMode::Omit` (same-origin XHR still sends cookies even when `withCredentials = false`).
/// - `PolicyGatedXhr` requires `RedirectPolicy::AllowBrowserManaged` AND `policy.allow_xhr_upload_adapter`.
/// - Combining required upload progress with `RedirectPolicy::Deny` fails immediately with `UnsupportedCapability`.
pub fn validate_http_capabilities(
  req : HttpRequest,
  policy : OriginPolicy,
  parsed : ParsedUrl,
) -> Result[(HttpAdapterChoice, RedirectPolicy), HttpError] {
  let eff_redirect = match resolve_redirect_policy(req.redirect_policy, policy) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let needs_upload = match req.progress_mode {
    UploadRequired | Bidirectional => true
    NoProgress | DownloadOnly => false
  }
  if needs_upload {
    match req.adapter {
      StrictFetch =>
        return Err(
          UnsupportedCapability(
            "StrictFetch cannot measure observed upload transmission progress; use PolicyGatedXhr with AllowBrowserManaged",
          ),
        )
      PolicyGatedXhr => {
        if req.credentials == Omit {
          return Err(
            UnsupportedCapability(
              "PolicyGatedXhr cannot enforce CredentialsMode::Omit; XMLHttpRequest still sends same-origin credentials",
            ),
          )
        }
        if eff_redirect == Deny {
          return Err(
            UnsupportedCapability(
              "upload progress requires XHR, which cannot enforce RedirectPolicy::Deny",
            ),
          )
        }
        if !policy.allow_xhr_upload_adapter {
          return Err(
            UnsupportedCapability(
              "PolicyGatedXhr upload adapter is disabled in OriginPolicy",
            ),
          )
        }
        let base = match parse_absolute_url(policy.base_url) {
          Ok(b) => b
          Err(e) => return Err(PolicyDenied("invalid base_url: " + e))
        }
        if !connect_src_allows(policy, base.origin, parsed.origin) {
          return Err(
            PolicyDenied(
              "XHR upload destination denied by connect-src: " + parsed.origin,
            ),
          )
        }
        return Ok((PolicyGatedXhr, eff_redirect))
      }
    }
  }
  match req.adapter {
    PolicyGatedXhr => {
      if req.credentials == Omit {
        return Err(
          UnsupportedCapability(
            "PolicyGatedXhr cannot enforce CredentialsMode::Omit; XMLHttpRequest still sends same-origin credentials",
          ),
        )
      }
      if eff_redirect == Deny {
        return Err(
          UnsupportedCapability(
            "PolicyGatedXhr cannot enforce RedirectPolicy::Deny",
          ),
        )
      }
      if !policy.allow_xhr_upload_adapter {
        return Err(
          UnsupportedCapability(
            "PolicyGatedXhr adapter is disabled in OriginPolicy",
          ),
        )
      }
      Ok((PolicyGatedXhr, eff_redirect))
    }
    StrictFetch => Ok((StrictFetch, eff_redirect))
  }
}

///|
/// Parses RFC 9110 §10.2.3 non-negative integer delta-seconds `Retry-After` header
/// into milliseconds, clamped to `[0, max_retry_after_ms]`.
pub fn parse_retry_after_ms(
  headers : Array[HttpHeader],
  max_retry_after_ms : Int,
) -> Int? {
  for h in headers {
    if ascii_lower(h.name) == "retry-after" {
      let trimmed = trim_ascii_ows(h.value)
      if trimmed.length() == 0 {
        return None
      }
      let mut secs : Int64 = 0L
      for i = 0; i < trimmed.length(); i = i + 1 {
        let cu = trimmed.code_unit_at(i).to_int()
        if !is_ascii_digit(cu) {
          return None
        }
        secs = secs * 10L + (cu - 48).to_int64()
        if secs > 2147483L {
          secs = 2147483L
        }
      }
      let ms64 = secs * 1000L
      let cap = if max_retry_after_ms < 0 { 0 } else { max_retry_after_ms }
      let ms = if ms64 > cap.to_int64() { cap } else { ms64.to_int() }
      return Some(ms)
    }
  }
  None
}

///|
/// Checks whether an HTTP `Content-Type` header has MIME essence `text/event-stream` (`SWB2-014`).
pub fn is_valid_sse_content_type(content_type : String) -> Bool {
  let semi = find_char_from(content_type, 59, 0)
  let essence_raw = if semi >= 0 {
    content_type[0:semi].to_owned()
  } else {
    content_type
  }
  ascii_lower(trim_ascii_ows(essence_raw)) == "text/event-stream"
}
