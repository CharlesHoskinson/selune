///|
/// Typed URL normalization, parameterized `RouteTable`, bubble-phase link click guards,
/// and `BrowserRouter` with History API integration, once-only `popstate`, unmatched
/// fallback handling, and focus/scroll restoration (`SWB-016`, `SWB-025`, `SWB-026`).

///|
/// Normalized same-origin `http(s)` URL (`SWB-016`, `SWB-026`).
#derive(Eq, Debug)
pub(all) struct ParsedUrl {
  origin : String
  pathname : String
  search : String
  hash : String
  href : String
}

///|
/// Reason a URL was rejected by `resolve_url` (`SWB-021`, `SWB-026`).
#derive(Eq, Debug)
pub(all) enum UrlRejectReason {
  EmptyHref
  ControlCharacter
  UnsafeScheme(String)
  ProtocolRelative
  BackslashUrl
  HashOnlyLink
  CrossOrigin(expected~ : String, actual~ : String)
  InvalidBaseOrigin
}

///|
fn trim_ascii_spaces(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n && s.code_unit_at(start).to_int() == 32 {
    start += 1
  }
  let mut end = n
  while end > start && s.code_unit_at(end - 1).to_int() == 32 {
    end -= 1
  }
  if start == 0 && end == n {
    s
  } else {
    s[start:end].to_owned()
  }
}

///|
fn has_control_char(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu <= 0x1F || (cu >= 0x7F && cu <= 0x9F) {
      return true
    }
  }
  false
}

///|
/// Parses and normalizes the authority slice `s[auth_start..auth_end)` under WHATWG URL rules:
/// - validates non-empty host (including IPv6 `[...]` literals) and rejects illegal authority chars
/// - parses explicit ports numerically (`0..=65535`, stripping leading zeros like `:0443` / `:0080`)
/// - strips default ports (`443` on `https`, `80` on `http`) and trailing empty `:`
/// - lowercases ASCII letters in the host.
/// Returns `None` if host or port syntax is invalid.
fn normalize_authority_port(
  is_https : Bool,
  s : String,
  auth_start : Int,
  auth_end : Int,
) -> String? {
  if auth_end <= auth_start {
    return None
  }
  let mut host_end = auth_end
  let mut colon_idx = -1
  if s.code_unit_at(auth_start).to_int() == 91 {
    // IPv6 literal `[...]`
    let mut close_idx = -1
    for i = auth_start + 1; i < auth_end; i = i + 1 {
      let cu = s.code_unit_at(i).to_int()
      if cu == 47 || cu == 92 || cu == 63 || cu == 35 || cu == 32 {
        return None
      }
      if cu == 93 {
        close_idx = i
        break
      }
    }
    if close_idx <= auth_start + 1 {
      return None
    }
    host_end = close_idx + 1
    if host_end < auth_end {
      if s.code_unit_at(host_end).to_int() != 58 {
        return None
      }
      colon_idx = host_end
    }
  } else {
    for i = auth_start; i < auth_end; i = i + 1 {
      let cu = s.code_unit_at(i).to_int()
      if cu == 47 || cu == 92 || cu == 63 || cu == 35 || cu == 32 || cu == 91 || cu == 93 {
        return None
      }
      if cu == 58 {
        if colon_idx >= 0 {
          return None
        }
        colon_idx = i
        host_end = i
      }
    }
  }
  if host_end <= auth_start {
    return None
  }
  let host_norm = ascii_lower_string(s[auth_start:host_end].to_owned())
  if colon_idx < 0 || colon_idx + 1 == auth_end {
    // No port or trailing empty `:` -> default port omitted
    return Some(host_norm)
  }
  let mut port_num = 0
  for i = colon_idx + 1; i < auth_end; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    port_num = port_num * 10 + (cu - 48)
    if port_num > 65535 {
      return None
    }
  }
  if (is_https && port_num == 443) || (!is_https && port_num == 80) {
    Some(host_norm)
  } else {
    Some(host_norm + ":" + port_num.to_string())
  }
}

///|
fn normalize_origin(raw : String) -> String? {
  let raw_len = raw.length()
  // Validate zero control characters anywhere in `raw`
  for i = 0; i < raw_len; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu <= 0x1F || (cu >= 0x7F && cu <= 0x9F) {
      return None
    }
  }
  let mut start = 0
  while start < raw_len && raw.code_unit_at(start).to_int() == 32 {
    start += 1
  }
  let mut end = raw_len
  while end > start && raw.code_unit_at(end - 1).to_int() == 32 {
    end -= 1
  }
  let tlen = end - start
  let is_https = tlen > 8 && has_prefix_ascii_ci(raw, start, end, "https://")
  let prefix_len = if is_https {
    8
  } else if tlen > 7 && has_prefix_ascii_ci(raw, start, end, "http://") {
    7
  } else {
    return None
  }
  // Strip trailing slashes after authority
  let auth_start = start + prefix_len
  while end > auth_start && raw.code_unit_at(end - 1).to_int() == 47 {
    end -= 1
  }
  match normalize_authority_port(is_https, raw, auth_start, end) {
    Some(auth_norm) =>
      Some((if is_https { "https://" } else { "http://" }) + auth_norm)
    None => None
  }
}

///|
fn split_path_search_hash(raw : String) -> (String, String, String) {
  let n = raw.length()
  let mut q_idx = -1
  let mut h_idx = -1
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 35 && h_idx < 0 {
      h_idx = i
      break
    }
    if cu == 63 && q_idx < 0 {
      q_idx = i
    }
  }
  if q_idx < 0 && h_idx < 0 {
    return (raw, "", "")
  }
  let hash = if h_idx >= 0 { raw[h_idx:n].to_owned() } else { "" }
  let before_hash = if h_idx >= 0 { h_idx } else { n }
  let (path, search) = if q_idx >= 0 && q_idx < before_hash {
    (raw[0:q_idx].to_owned(), raw[q_idx:before_hash].to_owned())
  } else {
    (raw[0:before_hash].to_owned(), "")
  }
  (path, search, hash)
}

///|
/// Matches a single WHATWG dot atom at `s[pos..end)`: `.` (1 char) or `%2e` / `%2E` (3 chars).
/// Returns consumed code-unit length (`1` or `3`), or `0` if not a dot atom.
fn match_dot_atom(s : String, pos : Int, end : Int) -> Int {
  if pos >= end {
    return 0
  }
  let c0 = s.code_unit_at(pos).to_int()
  if c0 == 46 {
    return 1
  }
  if c0 == 37 && pos + 2 < end {
    let c1 = s.code_unit_at(pos + 1).to_int()
    let c2 = s.code_unit_at(pos + 2).to_int()
    if c1 == 50 && (c2 == 101 || c2 == 69) {
      return 3
    }
  }
  0
}

///|
/// Classifies a path segment `s[start..end)` under WHATWG URL dot-segment rules:
/// returns `1` for `.` / `%2e`, `2` for `..` / `.%2e` / `%2e.` / `%2e%2e` (case-insensitive),
/// or `0` for a normal path segment.
fn classify_dot_segment(s : String, start : Int, end : Int) -> Int {
  let d1 = match_dot_atom(s, start, end)
  if d1 == 0 {
    return 0
  }
  let next = start + d1
  if next == end {
    return 1
  }
  let d2 = match_dot_atom(s, next, end)
  if d2 > 0 && next + d2 == end {
    return 2
  }
  0
}

///|
/// Returns `true` iff `p` is already in canonical normalized form (starts with `/`,
/// no trailing `/` unless `"/"`, no `//`, and no WHATWG `.` / `..` / `%2e` dot segments).
fn is_normalized_url_path(p : String) -> Bool {
  let n = p.length()
  if n == 0 || p.code_unit_at(0).to_int() != 47 {
    return false
  }
  if n == 1 {
    return true
  }
  if p.code_unit_at(n - 1).to_int() == 47 {
    return false
  }
  let mut i = 1
  while i < n {
    let seg_start = i
    let c = p.code_unit_at(i).to_int()
    if c == 47 {
      // Consecutive slashes `//`
      return false
    }
    while i < n && p.code_unit_at(i).to_int() != 47 {
      i += 1
    }
    if (c == 46 || c == 37) && classify_dot_segment(p, seg_start, i) > 0 {
      return false
    }
    i += 1
  }
  true
}

///|
/// Normalizes WHATWG `.` / `%2e` and `..` / `%2e%2e` segments in an absolute path without escaping `/`.
pub fn normalize_url_path(raw_path : String) -> String {
  if is_normalized_url_path(raw_path) {
    return raw_path
  }
  let segs : Array[String] = []
  let n = raw_path.length()
  let mut i = 0
  while i < n {
    while i < n && raw_path.code_unit_at(i).to_int() == 47 {
      i += 1
    }
    let start = i
    while i < n && raw_path.code_unit_at(i).to_int() != 47 {
      i += 1
    }
    if i > start {
      let dot_kind = classify_dot_segment(raw_path, start, i)
      if dot_kind == 1 {
        ()
      } else if dot_kind == 2 {
        if segs.length() > 0 {
          ignore(segs.pop())
        }
      } else {
        segs.push(raw_path[start:i].to_owned())
      }
    }
  }
  if segs.length() == 0 {
    return "/"
  }
  let buf = StringBuilder(capacity=n)
  for s in segs {
    buf.write_char('/')
    buf.write_string(s)
  }
  buf.to_string()
}

///|
/// Normalizes WHATWG `.` / `%2e` and `..` / `%2e%2e` segments for URL navigation and
/// History API publication while preserving a trailing directory slash (`/`), e.g.
/// `"/docs/"` -> `"/docs/"`, `"/docs/."` -> `"/docs/"`, `"/docs/sub/.."` -> `"/docs/"`.
/// Route matching separately normalizes via `normalize_url_path` so `"/docs/"` matches `"/docs"`.
fn normalize_navigation_path(raw_path : String) -> String {
  let n = raw_path.length()
  if n == 0 {
    return "/"
  }
  let ends_with_slash = raw_path.code_unit_at(n - 1).to_int() == 47
  let segs : Array[String] = []
  let mut last_was_dot = false
  let mut i = 0
  while i < n {
    while i < n && raw_path.code_unit_at(i).to_int() == 47 {
      i += 1
    }
    let start = i
    while i < n && raw_path.code_unit_at(i).to_int() != 47 {
      i += 1
    }
    if i > start {
      let dot_kind = classify_dot_segment(raw_path, start, i)
      if dot_kind == 1 {
        last_was_dot = true
      } else if dot_kind == 2 {
        last_was_dot = true
        if segs.length() > 0 {
          ignore(segs.pop())
        }
      } else {
        last_was_dot = false
        segs.push(raw_path[start:i].to_owned())
      }
    }
  }
  if segs.length() == 0 {
    return "/"
  }
  let trailing_slash = ends_with_slash || last_was_dot
  let buf = StringBuilder(capacity=n + 1)
  for s in segs {
    buf.write_char('/')
    buf.write_string(s)
  }
  if trailing_slash {
    buf.write_char('/')
  }
  buf.to_string()
}

///|
fn base_dir_of(base_path : String) -> String {
  if base_path.is_empty() {
    return "/"
  }
  let p = if base_path.code_unit_at(0).to_int() == 47 {
    base_path
  } else {
    "/" + base_path
  }
  let n = p.length()
  if p.code_unit_at(n - 1).to_int() == 47 {
    return p
  }
  let mut last_slash = 0
  for i = 0; i < n; i = i + 1 {
    if p.code_unit_at(i).to_int() == 47 {
      last_slash = i
    }
  }
  p[0:last_slash + 1].to_owned()
}

///|
/// Resolves and normalizes `href` against `(base_origin, base_path)` (`SWB-016`, `SWB-021`, `SWB-026`).
/// Normalizes `.` and `..` segments and strictly rejects `javascript:`, `data:`, `vbscript:`,
/// protocol-relative `//`, backslash `\` / `/\`, hash-only `#...`, control chars, and cross-origin URLs.
pub fn resolve_url(
  base_origin : String,
  base_path : String,
  href : String,
) -> Result[ParsedUrl, UrlRejectReason] {
  let norm_base = match normalize_origin(base_origin) {
    Some(o) => o
    None => return Err(InvalidBaseOrigin)
  }
  if has_control_char(href) {
    return Err(ControlCharacter)
  }
  let trimmed = trim_ascii_spaces(href)
  if trimmed.is_empty() {
    return Err(EmptyHref)
  }
  let c0 = trimmed.code_unit_at(0).to_int()
  // Reject leading backslash `\`
  if c0 == 92 {
    return Err(BackslashUrl)
  }
  // Reject protocol-relative `//` and backslash-normalized `/\`
  if c0 == 47 && trimmed.length() >= 2 {
    let c1 = trimmed.code_unit_at(1).to_int()
    if c1 == 47 {
      return Err(ProtocolRelative)
    }
    if c1 == 92 {
      return Err(BackslashUrl)
    }
  }
  // Hash-only links stay native and bypass SPA interception (`SWB-026`)
  if c0 == 35 {
    return Err(HashOnlyLink)
  }
  // Check for scheme (`:` before `/`, `?`, `#`) or backslash before path separator
  let mut colon_pos = -1
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 47 || cu == 63 || cu == 35 {
      break
    }
    if cu == 92 {
      return Err(BackslashUrl)
    }
    if cu == 58 {
      colon_pos = i
      break
    }
  }
  if colon_pos >= 0 {
    let is_http = colon_pos == 4 &&
      has_prefix_ascii_ci(trimmed, 0, colon_pos, "http")
    let is_https = !is_http &&
      colon_pos == 5 &&
      has_prefix_ascii_ci(trimmed, 0, colon_pos, "https")
    if !is_http && !is_https {
      let scheme = ascii_lower_string(trimmed[0:colon_pos].to_owned())
      return Err(UnsafeScheme(scheme))
    }
    // Must be `http://` or `https://` followed by a non-empty authority
    if colon_pos + 3 > trimmed.length() ||
      trimmed.code_unit_at(colon_pos + 1).to_int() != 47 ||
      trimmed.code_unit_at(colon_pos + 2).to_int() != 47 {
      let scheme = if is_https { "https" } else { "http" }
      return Err(UnsafeScheme(scheme))
    }
    let auth_start = colon_pos + 3
    let mut auth_end = trimmed.length()
    for i = auth_start; i < trimmed.length(); i = i + 1 {
      let cu = trimmed.code_unit_at(i).to_int()
      if cu == 92 {
        return Err(BackslashUrl)
      }
      if cu == 47 || cu == 63 || cu == 35 {
        auth_end = i
        break
      }
    }
    if auth_end <= auth_start {
      let scheme = if is_https { "https" } else { "http" }
      return Err(UnsafeScheme(scheme))
    }
    // Parse authority & numeric port (`:0443` on https, `:0080` on http, etc.) for WHATWG origin comparison
    let scheme = if is_https { "https" } else { "http" }
    let norm_auth = match
      normalize_authority_port(is_https, trimmed, auth_start, auth_end) {
      Some(a) => a
      None => {
        let raw_auth = ascii_lower_string(trimmed[auth_start:auth_end].to_owned())
        return Err(CrossOrigin(expected=norm_base, actual=scheme + "://" + raw_auth))
      }
    }
    let actual_origin = scheme + "://" + norm_auth
    if actual_origin != norm_base {
      return Err(CrossOrigin(expected=norm_base, actual=actual_origin))
    }
    let rest = if auth_end < trimmed.length() {
      trimmed[auth_end:trimmed.length()].to_owned()
    } else {
      "/"
    }
    let (raw_path, search, hash) = split_path_search_hash(rest)
    for i = 0; i < raw_path.length(); i = i + 1 {
      if raw_path.code_unit_at(i).to_int() == 92 {
        return Err(BackslashUrl)
      }
    }
    let pathname = normalize_navigation_path(
      if raw_path.is_empty() { "/" } else { raw_path },
    )
    let href_out = if search.is_empty() && hash.is_empty() {
      norm_base + pathname
    } else {
      norm_base + pathname + search + hash
    }
    return Ok({
      origin: norm_base,
      pathname,
      search,
      hash,
      href: href_out,
    })
  }
  // Relative URL
  let (raw_path, search, hash) = split_path_search_hash(trimmed)
  for i = 0; i < raw_path.length(); i = i + 1 {
    if raw_path.code_unit_at(i).to_int() == 92 {
      return Err(BackslashUrl)
    }
  }
  let joined = if raw_path.is_empty() {
    if base_path.is_empty() { "/" } else { base_path }
  } else if raw_path.code_unit_at(0).to_int() == 47 {
    raw_path
  } else {
    base_dir_of(base_path) + raw_path
  }
  let pathname = normalize_navigation_path(joined)
  let href_out = if search.is_empty() && hash.is_empty() {
    norm_base + pathname
  } else {
    norm_base + pathname + search + hash
  }
  Ok({ origin: norm_base, pathname, search, hash, href: href_out })
}

///|
priv enum RouteSeg {
  Static(String)
  Param(String)
  Wildcard(String)
}

///|
fn parse_pattern_segments(pattern : String) -> (Array[RouteSeg], Bool, Int) {
  let out : Array[RouteSeg] = []
  let mut has_wildcard = false
  let mut param_count = 0
  let n = pattern.length()
  let mut i = 0
  while i < n {
    while i < n && pattern.code_unit_at(i).to_int() == 47 {
      i += 1
    }
    let start = i
    while i < n && pattern.code_unit_at(i).to_int() != 47 {
      i += 1
    }
    if i > start {
      let c0 = pattern.code_unit_at(start).to_int()
      if c0 == 42 {
        out.push(Wildcard(pattern[start + 1:i].to_owned()))
        has_wildcard = true
        param_count += 1
        break
      } else if c0 == 58 {
        out.push(Param(pattern[start + 1:i].to_owned()))
        param_count += 1
      } else {
        out.push(Static(pattern[start:i].to_owned()))
      }
    }
  }
  (out, has_wildcard, param_count)
}

///|
fn eq_path_slice(s : String, start : Int, end : Int, lit : String) -> Bool {
  let len = end - start
  if len != lit.length() {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    if s.code_unit_at(start + i) != lit.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn scan_path_seg_bounds(path : String) -> Array[Int] {
  let bounds : Array[Int] = []
  let n = path.length()
  let mut i = 0
  while i < n {
    while i < n && path.code_unit_at(i).to_int() == 47 {
      i += 1
    }
    let start = i
    while i < n && path.code_unit_at(i).to_int() != 47 {
      i += 1
    }
    if i > start {
      bounds.push(start)
      bounds.push(i)
    }
  }
  bounds
}

///|
fn strip_base_prefix_norm(pathname : String, norm_base : String) -> String? {
  let norm_path = normalize_url_path(pathname)
  if norm_base == "/" {
    return Some(norm_path)
  }
  if norm_path == norm_base {
    return Some("/")
  }
  let blen = norm_base.length()
  if norm_path.length() > blen &&
    norm_path.code_unit_at(blen).to_int() == 47 &&
    norm_path.has_prefix(norm_base) {
    return Some(norm_path[blen:norm_path.length()].to_owned())
  }
  None
}

///|
fn match_compiled_route(
  segs : Array[RouteSeg],
  has_wildcard : Bool,
  param_count : Int,
  rel_path : String,
  bounds : Array[Int],
  seg_count : Int,
) -> Map[String, String]? {
  let plen = segs.length()
  if has_wildcard {
    if seg_count < plen - 1 {
      return None
    }
  } else if seg_count != plen {
    return None
  }
  // Pass 1: zero-alloc verification of all Static segments and non-empty Param segments
  for i = 0; i < plen; i = i + 1 {
    match segs[i] {
      Static(lit) => {
        let s = bounds[i * 2]
        let e = bounds[i * 2 + 1]
        if !eq_path_slice(rel_path, s, e, lit) {
          return None
        }
      }
      Param(_) => {
        let s = bounds[i * 2]
        let e = bounds[i * 2 + 1]
        if e <= s {
          return None
        }
      }
      Wildcard(_) => break
    }
  }
  // Pass 2: allocate params map and extract matched substrings ONLY on full match
  let params : Map[String, String] = Map([])
  if param_count > 0 {
    for i = 0; i < plen; i = i + 1 {
      match segs[i] {
        Static(_) => ()
        Param(name) => {
          let s = bounds[i * 2]
          let e = bounds[i * 2 + 1]
          params[name] = rel_path[s:e].to_owned()
        }
        Wildcard(name) => {
          if i >= seg_count {
            params[name] = ""
          } else {
            let s = bounds[i * 2]
            let e = bounds[(seg_count - 1) * 2 + 1]
            params[name] = rel_path[s:e].to_owned()
          }
          break
        }
      }
    }
  }
  Some(params)
}

///|
struct RouteEntry[Route] {
  segs : Array[RouteSeg]
  has_wildcard : Bool
  param_count : Int
  build : (Map[String, String], String, String) -> Route?
}

///|
/// Typed parameterized route table supporting `:param` segments, `*rest` wildcards,
/// configurable `base_path`, and a declared unmatched fallback route (`SWB-016`, `SWB-026`).
pub struct RouteTable[Route] {
  base_path : String
  entries : Array[RouteEntry[Route]]
  fallback : (String) -> Route
}

///|
pub fn[Route] RouteTable::new(
  fallback : (String) -> Route,
  base_path~ : String = "/",
) -> RouteTable[Route] {
  { base_path: normalize_url_path(base_path), entries: [], fallback }
}

///|
pub fn[Route] RouteTable::base_path(self : RouteTable[Route]) -> String {
  self.base_path
}

///|
pub fn[Route] RouteTable::add(
  self : RouteTable[Route],
  pattern : String,
  build : (Map[String, String], String, String) -> Route?,
) -> Unit {
  let (segs, has_wildcard, param_count) = parse_pattern_segments(pattern)
  self.entries.push({ segs, has_wildcard, param_count, build })
}

///|
/// Matches `pathname` against registered routes under `base_path`.
/// Returns `(route, matched)` where `matched == false` yields the declared fallback route.
pub fn[Route] RouteTable::match_path(
  self : RouteTable[Route],
  pathname : String,
  query~ : String = "",
  hash~ : String = "",
) -> (Route, Bool) {
  let rel_path = match strip_base_prefix_norm(pathname, self.base_path) {
    Some(r) => r
    None => return ((self.fallback)(pathname), false)
  }
  if rel_path == "/" {
    let empty_bounds : Array[Int] = []
    for entry in self.entries {
      match
        match_compiled_route(
          entry.segs,
          entry.has_wildcard,
          entry.param_count,
          rel_path,
          empty_bounds,
          0,
        ) {
        Some(params) =>
          match (entry.build)(params, query, hash) {
            Some(route) => return (route, true)
            None => ()
          }
        None => ()
      }
    }
    return ((self.fallback)(pathname), false)
  }
  let bounds = scan_path_seg_bounds(rel_path)
  let seg_count = bounds.length() >> 1
  for entry in self.entries {
    match
      match_compiled_route(
        entry.segs,
        entry.has_wildcard,
        entry.param_count,
        rel_path,
        bounds,
        seg_count,
      ) {
      Some(params) =>
        match (entry.build)(params, query, hash) {
          Some(route) => return (route, true)
          None => ()
        }
      None => ()
    }
  }
  ((self.fallback)(pathname), false)
}

///|
/// Normalized bubble-phase anchor click input evaluated by `evaluate_link_click` (`SWB-016`, `SWB-026`).
#derive(Eq, Debug)
pub(all) struct LinkClickEvent {
  href : String
  button : Int
  ctrl : Bool
  meta : Bool
  shift : Bool
  alt : Bool
  target : String
  download : Bool
  default_prevented : Bool
}

///|
pub fn LinkClickEvent::primary(
  href : String,
  button~ : Int = 0,
  ctrl~ : Bool = false,
  meta~ : Bool = false,
  shift~ : Bool = false,
  alt~ : Bool = false,
  target~ : String = "",
  download~ : Bool = false,
  default_prevented~ : Bool = false,
) -> LinkClickEvent {
  {
    href,
    button,
    ctrl,
    meta,
    shift,
    alt,
    target,
    download,
    default_prevented,
  }
}

///|
/// Reason a link click bypassed SPA interception (`SWB-016`, `SWB-026`).
#derive(Eq, Debug)
pub(all) enum LinkBypassReason {
  DefaultPrevented
  NonPrimaryButton(Int)
  ModifierPressed
  ExternalTarget(String)
  DownloadAttribute
  RejectedUrl(UrlRejectReason)
  UnmatchedRoute(String)
}

///|
/// Decision returned by bubble-phase link click guard (`SWB-016`, `SWB-026`).
#derive(Eq, Debug)
pub(all) enum LinkGuardDecision[Route] {
  Intercept(url~ : ParsedUrl, route~ : Route, matched~ : Bool)
  Bypass(LinkBypassReason)
}

///|
/// Evaluates a bubble-phase link click strictly against all `SWB-016`/`SWB-025`/`SWB-026` guards:
/// primary button (`button == 0`), unmodified (`!ctrl && !meta && !shift && !alt`),
/// no external `target` (only `""` or `"_self"`), no `download`, not `default_prevented`,
/// and normalized same-origin `http(s)` URL matching a declared route.
pub fn[Route] evaluate_link_click(
  click : LinkClickEvent,
  table : RouteTable[Route],
  base_origin : String,
  base_path~ : String = "/",
) -> LinkGuardDecision[Route] {
  if click.default_prevented {
    return Bypass(DefaultPrevented)
  }
  if click.button != 0 {
    return Bypass(NonPrimaryButton(click.button))
  }
  if click.ctrl || click.meta || click.shift || click.alt {
    return Bypass(ModifierPressed)
  }
  if !click.target.is_empty() && !eq_ascii_ci(click.target, "_self") {
    return Bypass(ExternalTarget(click.target))
  }
  if click.download {
    return Bypass(DownloadAttribute)
  }
  let parsed = match resolve_url(base_origin, base_path, click.href) {
    Ok(u) => u
    Err(reason) => return Bypass(RejectedUrl(reason))
  }
  let (route, matched) = table.match_path(
    parsed.pathname,
    query=parsed.search,
    hash=parsed.hash,
  )
  if matched {
    Intercept(url=parsed, route~, matched=true)
  } else {
    Bypass(UnmatchedRoute(parsed.pathname))
  }
}

///|
/// Completed route transition payload carrying scroll and focus restoration state (`SWB-026`).
#derive(Eq, Debug)
pub(all) struct RouteTransition {
  url : ParsedUrl
  is_popstate : Bool
  scroll_y : Int
  focus_ref : String?
  matched : Bool
}

///|
/// Bubble-phase typed URL router with History API integration, once-only `popstate`,
/// unmatched fallback routing, and post-navigation focus/scroll restoration (`SWB-016`, `SWB-026`).
pub struct BrowserRouter[Route] {
  base_origin : String
  base_path : String
  table : RouteTable[Route]
  mut current_url : ParsedUrl
  mut current_route : Route
  mut current_matched : Bool
  mut push_count : Int
  mut replace_count : Int
  mut popstate_count : Int
  history_log : Array[(String, String)]
  mut scroll_y : Int
  saved_scrolls : Map[String, Int]
  mut focus_target_ref : String?
  listeners : Array[(Route, RouteTransition) -> Unit]
  use_browser_history : Bool
  mut popstate_listener_id : Int
  mut click_listener_id : Int
}

///|
fn normalize_base_path(raw : String) -> String {
  let norm = normalize_url_path(raw)
  if norm == "/" {
    "/"
  } else if raw.length() > 0 && raw.code_unit_at(raw.length() - 1).to_int() == 47 {
    norm + "/"
  } else {
    norm
  }
}

///|
pub fn[Route] BrowserRouter::new(
  table : RouteTable[Route],
  base_origin~ : String = "https://selune.local",
  initial_href~ : String = "/",
  base_path~ : String = "/",
  focus_target_ref~ : String? = None,
  use_browser_history~ : Bool = false,
) -> Result[BrowserRouter[Route], UrlRejectReason] {
  let norm_origin = match normalize_origin(base_origin) {
    Some(o) => o
    None => return Err(InvalidBaseOrigin)
  }
  let norm_base_path = normalize_base_path(base_path)
  let initial_url = match resolve_url(norm_origin, norm_base_path, initial_href) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let (initial_route, initial_matched) = table.match_path(
    initial_url.pathname,
    query=initial_url.search,
    hash=initial_url.hash,
  )
  Ok({
    base_origin: norm_origin,
    base_path: norm_base_path,
    table,
    current_url: initial_url,
    current_route: initial_route,
    current_matched: initial_matched,
    push_count: 0,
    replace_count: 0,
    popstate_count: 0,
    history_log: [],
    scroll_y: 0,
    saved_scrolls: Map([]),
    focus_target_ref,
    listeners: [],
    use_browser_history,
    popstate_listener_id: 0,
    click_listener_id: 0,
  })
}

///|
pub fn[Route] BrowserRouter::current_route(self : BrowserRouter[Route]) -> Route {
  self.current_route
}

///|
pub fn[Route] BrowserRouter::current_url(
  self : BrowserRouter[Route],
) -> ParsedUrl {
  self.current_url
}

///|
pub fn[Route] BrowserRouter::is_matched(self : BrowserRouter[Route]) -> Bool {
  self.current_matched
}

///|
pub fn[Route] BrowserRouter::push_count(self : BrowserRouter[Route]) -> Int {
  self.push_count
}

///|
pub fn[Route] BrowserRouter::replace_count(self : BrowserRouter[Route]) -> Int {
  self.replace_count
}

///|
pub fn[Route] BrowserRouter::popstate_count(self : BrowserRouter[Route]) -> Int {
  self.popstate_count
}

///|
pub fn[Route] BrowserRouter::history_log(
  self : BrowserRouter[Route],
) -> Array[(String, String)] {
  self.history_log
}

///|
pub fn[Route] BrowserRouter::scroll_y(self : BrowserRouter[Route]) -> Int {
  self.scroll_y
}

///|
pub fn[Route] BrowserRouter::set_scroll_y(
  self : BrowserRouter[Route],
  y : Int,
) -> Unit {
  self.scroll_y = y
}

///|
pub fn[Route] BrowserRouter::set_focus_target_ref(
  self : BrowserRouter[Route],
  ref_id : String?,
) -> Unit {
  self.focus_target_ref = ref_id
}

///|
pub fn[Route] BrowserRouter::on_change(
  self : BrowserRouter[Route],
  cb : (Route, RouteTransition) -> Unit,
) -> Unit {
  self.listeners.push(cb)
}

///|
fn[Route] BrowserRouter::commit_transition(
  self : BrowserRouter[Route],
  parsed : ParsedUrl,
  route : Route,
  matched : Bool,
  is_popstate : Bool,
  replace : Bool,
) -> RouteTransition {
  // Save scroll position for outgoing path
  self.saved_scrolls[self.current_url.pathname] = self.scroll_y
  let next_scroll = if is_popstate {
    match self.saved_scrolls.get(parsed.pathname) {
      Some(y) => y
      None => 0
    }
  } else {
    0
  }
  self.current_url = parsed
  self.current_route = route
  self.current_matched = matched
  self.scroll_y = next_scroll
  if is_popstate {
    self.popstate_count += 1
  } else if replace {
    self.replace_count += 1
    let rel = parsed.pathname + parsed.search + parsed.hash
    self.history_log.push(("replace", rel))
    if self.use_browser_history {
      ignore(history_replace_state(rel))
    }
  } else {
    self.push_count += 1
    let rel = parsed.pathname + parsed.search + parsed.hash
    self.history_log.push(("push", rel))
    if self.use_browser_history {
      ignore(history_push_state(rel))
    }
  }
  let transition : RouteTransition = {
    url: parsed,
    is_popstate,
    scroll_y: next_scroll,
    focus_ref: self.focus_target_ref,
    matched,
  }
  for cb in self.listeners {
    cb(route, transition)
  }
  transition
}

///|
/// Extracts the live raw document pathname (preserving trailing slashes for relative resolution)
/// from `location_href()` when running in browser history mode, otherwise returns `current_url.pathname`.
fn[Route] BrowserRouter::effective_base_path(
  self : BrowserRouter[Route],
) -> String {
  if self.use_browser_history && is_browser() {
    let loc = location_href()
    if !loc.is_empty() {
      // Parse raw path portion of same-origin location.href without dropping trailing `/`
      let mut scheme_end = -1
      for i = 0; i < loc.length(); i = i + 1 {
        let cu = loc.code_unit_at(i).to_int()
        if cu == 58 {
          scheme_end = i
          break
        }
        if cu == 47 || cu == 63 || cu == 35 {
          break
        }
      }
      if scheme_end > 0 && scheme_end + 3 <= loc.length() {
        let auth_start = scheme_end + 3
        let mut path_start = loc.length()
        for i = auth_start; i < loc.length(); i = i + 1 {
          let cu = loc.code_unit_at(i).to_int()
          if cu == 47 || cu == 63 || cu == 35 {
            path_start = i
            break
          }
        }
        if path_start < loc.length() {
          let (raw_p, _, _) = split_path_search_hash(
            loc[path_start:loc.length()].to_owned(),
          )
          if !raw_p.is_empty() {
            return raw_p
          }
        }
        return "/"
      }
    }
  }
  self.current_url.pathname
}

///|
/// Raw-link safety pre-check applied to the literal HTML `href` attribute before falling
/// through to browser-resolved `anchor.href`: rejects control chars, empty href, leading `\`,
/// protocol-relative `//`, `/\`, hash-only `#...`, and non-http(s) schemes (`SWB-021`, `SWB-026`).
fn validate_raw_link_href(raw_href : String) -> Result[Unit, UrlRejectReason] {
  if has_control_char(raw_href) {
    return Err(ControlCharacter)
  }
  let trimmed = trim_ascii_spaces(raw_href)
  if trimmed.is_empty() {
    return Err(EmptyHref)
  }
  let c0 = trimmed.code_unit_at(0).to_int()
  if c0 == 92 {
    return Err(BackslashUrl)
  }
  if c0 == 47 && trimmed.length() >= 2 {
    let c1 = trimmed.code_unit_at(1).to_int()
    if c1 == 47 {
      return Err(ProtocolRelative)
    }
    if c1 == 92 {
      return Err(BackslashUrl)
    }
  }
  if c0 == 35 {
    return Err(HashOnlyLink)
  }
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 47 || cu == 63 || cu == 35 {
      break
    }
    if cu == 92 {
      return Err(BackslashUrl)
    }
    if cu == 58 {
      let is_http = i == 4 && has_prefix_ascii_ci(trimmed, 0, i, "http")
      let is_https = !is_http &&
        i == 5 &&
        has_prefix_ascii_ci(trimmed, 0, i, "https")
      if !is_http && !is_https {
        let scheme = ascii_lower_string(trimmed[0:i].to_owned())
        return Err(UnsafeScheme(scheme))
      }
      break
    }
  }
  Ok(())
}

///|
/// Programmatically navigates via `pushState` (or `replaceState` when `replace=true`),
/// resolving relative and query-only `href` against the current document URL rather than
/// a fixed root base, and mapping unmatched same-origin paths to the fallback route (`SWB-016`, `SWB-026`).
pub fn[Route] BrowserRouter::navigate(
  self : BrowserRouter[Route],
  href : String,
  replace~ : Bool = false,
) -> Result[RouteTransition, UrlRejectReason] {
  let parsed = match resolve_url(self.base_origin, self.effective_base_path(), href) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let (route, matched) = self.table.match_path(
    parsed.pathname,
    query=parsed.search,
    hash=parsed.hash,
  )
  Ok(self.commit_transition(parsed, route, matched, false, replace))
}

///|
/// Evaluates a bubble-phase link click against the current document URL and navigates via
/// `pushState` ONLY when all guards pass (`SWB-016`, `SWB-025`, `SWB-026`).
pub fn[Route] BrowserRouter::handle_link_click(
  self : BrowserRouter[Route],
  click : LinkClickEvent,
) -> LinkGuardDecision[Route] {
  let decision = evaluate_link_click(
    click,
    self.table,
    self.base_origin,
    base_path=self.effective_base_path(),
  )
  match decision {
    Intercept(url~, route~, matched~) => {
      ignore(self.commit_transition(url, route, matched, false, false))
      Intercept(url~, route~, matched~)
    }
    Bypass(reason) => Bypass(reason)
  }
}

///|
/// Handles a browser back/forward `popstate` event: updates the route model ONCE
/// and restores saved scroll/focus state WITHOUT calling `pushState` or `replaceState` (`SWB-026`).
pub fn[Route] BrowserRouter::handle_popstate(
  self : BrowserRouter[Route],
  href : String,
) -> Result[RouteTransition, UrlRejectReason] {
  let parsed = match resolve_url(self.base_origin, self.effective_base_path(), href) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let (route, matched) = self.table.match_path(
    parsed.pathname,
    query=parsed.search,
    hash=parsed.hash,
  )
  Ok(self.commit_transition(parsed, route, matched, true, false))
}

///|
fn decode_click_meta(raw_json : String) -> (Int, Bool, Bool, Bool, Bool, Bool) {
  let parsed : Json? = try Some(@json.parse(raw_json)) catch {
    _ => None
  }
  match parsed {
    Some(Object(obj)) =>
      (
        json_obj_int(obj, "button", 0),
        json_obj_bool(obj, "ctrl"),
        json_obj_bool(obj, "meta"),
        json_obj_bool(obj, "shift"),
        json_obj_bool(obj, "alt"),
        json_obj_bool(obj, "defaultPrevented"),
      )
    _ => (0, false, false, false, false, false)
  }
}

///|
/// Walks from `target_dom` up via `el_parent` purely in MoonBit to locate the closest
/// `<a>` element. Returns `(Some(anchor), should_release_anchor)`.
fn find_closest_anchor(target_dom : DomEl?) -> (DomEl?, Bool) {
  let mut cur_opt = target_dom
  let mut owned = false
  let mut steps = 0
  while steps < 256 {
    steps += 1
    match cur_opt {
      None => return (None, false)
      Some(cur) => {
        if eq_ascii_ci(el_tag_name(cur), "a") {
          return (Some(cur), owned)
        }
        let parent = el_parent(cur)
        if owned {
          dom_release(cur)
        }
        cur_opt = parent
        owned = true
      }
    }
  }
  match cur_opt {
    Some(el) => if owned { dom_release(el) }
    None => ()
  }
  (None, false)
}

///|
/// Attaches a live `window.popstate` listener when running in a browser environment.
pub fn[Route] BrowserRouter::attach_browser_popstate(
  self : BrowserRouter[Route],
) -> Unit {
  if self.popstate_listener_id == 0 && self.use_browser_history {
    self.popstate_listener_id = window_on_popstate(fn(url) {
      ignore(self.handle_popstate(url))
    })
  }
}

///|
/// Attaches a live bubble-phase `document` click listener (`capture=false, passive=false`)
/// resolving the closest `<a>` ancestor purely in MoonBit via `el_parent`/`el_tag_name`,
/// reading real `href`/`target`/`download`/button/modifier keys/`defaultPrevented`, and
/// invoking `preventDefault()` strictly when `evaluate_link_click` returns `Intercept`
/// (`SWB-016`, `SWB-025`, `SWB-026`).
pub fn[Route] BrowserRouter::attach_clicks(self : BrowserRouter[Route]) -> Unit {
  if self.click_listener_id == 0 && is_browser() {
    self.click_listener_id = doc_add_event_listener(
      "click",
      false,
      false,
      fn(target_dom, raw_json) {
        let (anchor_opt, owned_anchor) = find_closest_anchor(target_dom)
        let anchor = match anchor_opt {
          Some(a) => a
          None => return false
        }
        let href_opt = el_get_attr(anchor, "href")
        let resolved_prop_href = el_get_prop_str(anchor, "href")
        let target_attr = match el_get_attr(anchor, "target") {
          Some(t) => t
          None => ""
        }
        let has_download = match el_get_attr(anchor, "download") {
          Some(_) => true
          None => false
        }
        if owned_anchor {
          dom_release(anchor)
        }
        let raw_href = match href_opt {
          Some(h) => h
          None => return false
        }
        // Apply raw-link safety guards FIRST before matching browser-resolved `anchor.href`
        match validate_raw_link_href(raw_href) {
          Ok(_) => ()
          Err(_) => return false
        }
        let effective_href = if !resolved_prop_href.is_empty() {
          resolved_prop_href
        } else {
          raw_href
        }
        let (button, ctrl, meta, shift, alt, default_prevented) = decode_click_meta(
          raw_json,
        )
        let click : LinkClickEvent = {
          href: effective_href,
          button,
          ctrl,
          meta,
          shift,
          alt,
          target: target_attr,
          download: has_download,
          default_prevented,
        }
        match self.handle_link_click(click) {
          Intercept(..) => true
          Bypass(_) => false
        }
      },
    )
  }
}

///|
/// Convenience method attaching both live `popstate` and bubble-phase `click` listeners.
pub fn[Route] BrowserRouter::attach_browser(
  self : BrowserRouter[Route],
) -> Unit {
  self.attach_browser_popstate()
  self.attach_clicks()
}

///|
/// Unregisters any attached browser `popstate` and `click` listeners.
pub fn[Route] BrowserRouter::dispose(self : BrowserRouter[Route]) -> Unit {
  if self.popstate_listener_id > 0 {
    window_remove_listener(self.popstate_listener_id)
    self.popstate_listener_id = 0
  }
  if self.click_listener_id > 0 {
    el_remove_event_listener(self.click_listener_id)
    self.click_listener_id = 0
  }
}

///|
/// Applies post-navigation focus and scroll restoration to the configured focus target
/// ref in `host`, restoring saved `transition.scroll_y` in browser environments (`SWB-026`).
pub fn[H : Host] apply_route_focus_and_scroll(
  transition : RouteTransition,
  host : H,
  refs : Map[String, NodeId],
) -> Bool {
  if is_browser() {
    window_scroll_to(0, transition.scroll_y)
  }
  match transition.focus_ref {
    Some(ref_id) =>
      match refs.get(ref_id) {
        Some(nid) => {
          ignore(host.focus(nid))
          if !transition.is_popstate {
            ignore(host.scroll_into_view(nid))
          }
          true
        }
        None => false
      }
    None => false
  }
}
