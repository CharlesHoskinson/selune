///|
/// Shared safe HTML, attribute, URL, void-element, and CSP policy (`SWB-021`).
/// Enforced identically by SSR (`HtmlServer`) and live DOM / `TestHost` paths.

///|
#derive(Eq, Debug)
pub(all) enum SafetyError {
  InvalidTagName(String)
  DisallowedRawTextTag(String)
  InvalidAttrName(String)
  EventHandlerAttrForbidden(String)
  UnsafeUrl(attr~ : String, url~ : String)
  VoidElementCannotHaveChildren(String)
  InvalidNonce(String)
}

///|
fn is_ascii_alpha_cu(cu : Int) -> Bool {
  (cu >= 97 && cu <= 122) || (cu >= 65 && cu <= 90)
}

///|
fn is_ascii_digit_cu(cu : Int) -> Bool {
  cu >= 48 && cu <= 57
}

///|
fn ascii_lower_cu(cu : Int) -> Int {
  if cu >= 65 && cu <= 90 {
    cu + 32
  } else {
    cu
  }
}

///|
fn eq_ascii_ci(s : String, lower_lit : String) -> Bool {
  let n = s.length()
  if n != lower_lit.length() {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    let a = s.code_unit_at(i).to_int()
    let b = lower_lit.code_unit_at(i).to_int()
    if a != b && (a < 65 || a > 90 || a + 32 != b) {
      return false
    }
  }
  true
}

///|
fn eq_ascii_ci_pair(a : String, b : String) -> Bool {
  let n = a.length()
  if n != b.length() {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca != cb && ascii_lower_cu(ca) != ascii_lower_cu(cb) {
      return false
    }
  }
  true
}

///|
fn has_prefix_ascii_ci(
  s : String,
  start : Int,
  end : Int,
  lower_lit : String,
) -> Bool {
  let m = lower_lit.length()
  if end - start < m {
    return false
  }
  for i = 0; i < m; i = i + 1 {
    let a = s.code_unit_at(start + i).to_int()
    let b = lower_lit.code_unit_at(i).to_int()
    if a != b && (a < 65 || a > 90 || a + 32 != b) {
      return false
    }
  }
  true
}

///|
/// Zero-alloc scan-first ASCII lowercasing: returns `s` directly when already lowercase.
fn ascii_lower_string(s : String) -> String {
  let n = s.length()
  let mut first_upper = -1
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      first_upper = i
      break
    }
  }
  if first_upper < 0 {
    return s
  }
  let buf = StringBuilder(capacity=n)
  let mut span_start = 0
  for i = first_upper; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      if i > span_start {
        buf.write_substring(s, span_start, i - span_start)
      }
      buf.write_char((cu + 32).unsafe_to_char())
      span_start = i + 1
    }
  }
  if span_start < n {
    buf.write_substring(s, span_start, n - span_start)
  }
  buf.to_string()
}

///|
/// Returns `true` for raw-text injection tags (`<script>`, `<style>`) case-insensitively.
pub fn is_raw_text_tag(tag : String) -> Bool {
  let n = tag.length()
  if n == 6 {
    eq_ascii_ci(tag, "script")
  } else if n == 5 {
    eq_ascii_ci(tag, "style")
  } else {
    false
  }
}

///|
/// Validates strict HTML/custom-element tag syntax: non-empty, starts with ASCII letter,
/// remaining characters strictly `[a-zA-Z0-9-]`.
pub fn is_valid_tag_syntax(tag : String) -> Bool {
  let n = tag.length()
  if n == 0 {
    return false
  }
  if !is_ascii_alpha_cu(tag.code_unit_at(0).to_int()) {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = tag.code_unit_at(i).to_int()
    if !is_ascii_alpha_cu(c) && !is_ascii_digit_cu(c) && c != 45 {
      return false
    }
  }
  true
}

///|
/// Validates a tag name in default safe mode: valid syntax AND rejects raw-text
/// `<script>` and `<style>` elements (`SWB-021`).
pub fn is_valid_tag_name(tag : String) -> Bool {
  is_valid_tag_syntax(tag) && !is_raw_text_tag(tag)
}

///|
/// Typed tag validation distinguishing syntax errors from disallowed raw-text tags.
pub fn validate_tag_name(tag : String) -> Result[Unit, SafetyError] {
  if !is_valid_tag_syntax(tag) {
    return Err(InvalidTagName(tag))
  }
  if is_raw_text_tag(tag) {
    return Err(DisallowedRawTextTag(tag))
  }
  Ok(())
}

///|
/// Returns `true` if `name` starts with `on` case-insensitively (inline event handler attribute).
pub fn is_event_handler_attr(name : String) -> Bool {
  if name.length() < 2 {
    return false
  }
  let c0 = name.code_unit_at(0).to_int()
  if c0 != 111 && c0 != 79 {
    return false
  }
  let c1 = name.code_unit_at(1).to_int()
  c1 == 110 || c1 == 78
}

///|
/// Validates strict attribute name grammar: `[a-zA-Z_:][a-zA-Z0-9_.:-]*`.
pub fn is_valid_attr_syntax(name : String) -> Bool {
  let n = name.length()
  if n == 0 {
    return false
  }
  let c0 = name.code_unit_at(0).to_int()
  if !is_ascii_alpha_cu(c0) && c0 != 95 && c0 != 58 {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = name.code_unit_at(i).to_int()
    if !is_ascii_alpha_cu(c) &&
      !is_ascii_digit_cu(c) &&
      c != 95 &&
      c != 46 &&
      c != 58 &&
      c != 45 {
      return false
    }
  }
  true
}

///|
/// Returns `true` for raw HTML / document-valued attributes or properties (`srcdoc`,
/// `innerHTML`, `outerHTML`) rejected in default safe mode (`SWB-021`).
pub fn is_disallowed_document_sink(name : String) -> Bool {
  let n = name.length()
  if n == 6 {
    eq_ascii_ci(name, "srcdoc")
  } else if n == 9 {
    eq_ascii_ci(name, "innerhtml") || eq_ascii_ci(name, "outerhtml")
  } else {
    false
  }
}

///|
/// Validates an attribute name in default safe mode: strict grammar, rejects
/// any `on*` event handler attribute case-insensitively, and rejects document-valued
/// HTML sinks (`srcdoc`, `innerHTML`, `outerHTML`) (`SWB-021`).
pub fn is_valid_attr_name(name : String) -> Bool {
  is_valid_attr_syntax(name) &&
  !is_event_handler_attr(name) &&
  !is_disallowed_document_sink(name)
}

///|
/// Returns `true` for single-URL sink attributes whose values must satisfy `is_safe_url`.
pub fn is_url_sink_attr(name : String) -> Bool {
  let n = name.length()
  if n == 3 {
    eq_ascii_ci(name, "src")
  } else if n == 4 {
    eq_ascii_ci(name, "href")
  } else if n == 6 {
    eq_ascii_ci(name, "action") || eq_ascii_ci(name, "poster")
  } else if n == 10 {
    eq_ascii_ci(name, "formaction") || eq_ascii_ci(name, "xlink:href")
  } else {
    false
  }
}

///|
/// Returns `true` for element-aware single-URL sinks (`is_url_sink_attr` plus `<object data>`).
pub fn is_element_url_sink(tag : String, name : String) -> Bool {
  is_url_sink_attr(name) ||
  (name.length() == 4 &&
  tag.length() == 6 &&
  eq_ascii_ci(name, "data") &&
  eq_ascii_ci(tag, "object"))
}

///|
/// Zero-alloc slice validator backing `is_safe_url`, `is_safe_srcset`,
/// `is_safe_url_list`, and `is_safe_svg_anim_values`.
fn is_safe_url_slice(url : String, raw_start : Int, raw_end : Int) -> Bool {
  // Reject any C0 control char (0x00..0x1F, including \t \n \r), DEL (0x7F), or C1 control (0x80..0x9F)
  for i = raw_start; i < raw_end; i = i + 1 {
    let code = url.code_unit_at(i).to_int()
    if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
      return false
    }
  }
  // Trim leading and trailing ASCII spaces
  let mut start = raw_start
  while start < raw_end && url.code_unit_at(start).to_int() == 32 {
    start += 1
  }
  let mut end = raw_end
  while end > start && url.code_unit_at(end - 1).to_int() == 32 {
    end -= 1
  }
  let len = end - start
  if len == 0 {
    return true
  }
  let c0 = url.code_unit_at(start).to_int()
  // Reject backslash-prefixed URLs (\evil.example)
  if c0 == 92 {
    return false
  }
  // Reject protocol-relative // and backslash-normalized /\
  if c0 == 47 {
    if len >= 2 {
      let c1 = url.code_unit_at(start + 1).to_int()
      if c1 == 47 || c1 == 92 {
        return false
      }
    }
    return true
  }
  // Safe explicit relative forms: #, ?, ./, ../
  if c0 == 35 || c0 == 63 {
    return true
  }
  if c0 == 46 {
    if len >= 2 && url.code_unit_at(start + 1).to_int() == 47 {
      return true
    }
    if len >= 3 &&
      url.code_unit_at(start + 1).to_int() == 46 &&
      url.code_unit_at(start + 2).to_int() == 47 {
      return true
    }
  }
  // Check explicit http:// or https:// (case-insensitive, zero-alloc)
  if c0 == 104 || c0 == 72 {
    if has_prefix_ascii_ci(url, start, end, "http://") {
      if len <= 7 {
        return false
      }
      let c7 = url.code_unit_at(start + 7).to_int()
      return c7 != 47 && c7 != 92
    }
    if has_prefix_ascii_ci(url, start, end, "https://") {
      if len <= 8 {
        return false
      }
      let c8 = url.code_unit_at(start + 8).to_int()
      return c8 != 47 && c8 != 92
    }
  }
  // Plain relative path: reject any ':' or '\' before the first '/', '?', or '#'
  for i = start; i < end; i = i + 1 {
    let c = url.code_unit_at(i).to_int()
    if c == 47 || c == 63 || c == 35 {
      return true
    }
    if c == 58 || c == 92 {
      return false
    }
  }
  true
}

///|
/// Validates an HTML `srcset` candidate list: rejects control chars and ensures every
/// comma-separated candidate's URL token satisfies `is_safe_url` (`SWB-021`).
pub fn is_safe_srcset(val : String) -> Bool {
  let n = val.length()
  for i = 0; i < n; i = i + 1 {
    let code = val.code_unit_at(i).to_int()
    if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
      return false
    }
  }
  let mut i = 0
  while i < n {
    while i < n {
      let c = val.code_unit_at(i).to_int()
      if c == 32 || c == 44 {
        i += 1
      } else {
        break
      }
    }
    if i >= n {
      break
    }
    let url_start = i
    while i < n {
      let c = val.code_unit_at(i).to_int()
      if c == 32 || c == 44 {
        break
      }
      i += 1
    }
    if !is_safe_url_slice(val, url_start, i) {
      return false
    }
    // Skip any width/pixel-density descriptor until next comma
    while i < n && val.code_unit_at(i).to_int() != 44 {
      i += 1
    }
  }
  true
}

///|
/// Validates a whitespace-separated list of URLs (such as `<a ping="...">`) (`SWB-021`).
pub fn is_safe_url_list(val : String) -> Bool {
  let n = val.length()
  for i = 0; i < n; i = i + 1 {
    let code = val.code_unit_at(i).to_int()
    if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
      return false
    }
  }
  let mut i = 0
  while i < n {
    while i < n && val.code_unit_at(i).to_int() == 32 {
      i += 1
    }
    if i >= n {
      break
    }
    let tok_start = i
    while i < n && val.code_unit_at(i).to_int() != 32 {
      i += 1
    }
    if !is_safe_url_slice(val, tok_start, i) {
      return false
    }
  }
  true
}

///|
fn is_safe_svg_anim_values(val : String) -> Bool {
  let n = val.length()
  for i = 0; i < n; i = i + 1 {
    let code = val.code_unit_at(i).to_int()
    if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
      return false
    }
  }
  let mut i = 0
  while i <= n {
    let start = i
    while i < n && val.code_unit_at(i).to_int() != 59 {
      i += 1
    }
    if !is_safe_url_slice(val, start, i) {
      return false
    }
    i += 1
  }
  true
}

///|
/// Strict URL allowlist rejecting `javascript:`, `data:`, `vbscript:`, control-char
/// obfuscated schemes, protocol-relative `//`, and backslash `/\` / `\` URLs (`SWB-021`).
pub fn is_safe_url(url : String) -> Bool {
  is_safe_url_slice(url, 0, url.length())
}

///|
/// Returns `true` for the 14 HTML5 void elements serialized without closing end tags (`SWB-021`).
pub fn is_void_element(tag : String) -> Bool {
  match tag.length() {
    2 => eq_ascii_ci(tag, "br") || eq_ascii_ci(tag, "hr")
    3 =>
      eq_ascii_ci(tag, "img") ||
      eq_ascii_ci(tag, "col") ||
      eq_ascii_ci(tag, "wbr")
    4 =>
      eq_ascii_ci(tag, "meta") ||
      eq_ascii_ci(tag, "link") ||
      eq_ascii_ci(tag, "area") ||
      eq_ascii_ci(tag, "base")
    5 =>
      eq_ascii_ci(tag, "input") ||
      eq_ascii_ci(tag, "embed") ||
      eq_ascii_ci(tag, "param") ||
      eq_ascii_ci(tag, "track")
    6 => eq_ascii_ci(tag, "source")
    _ => false
  }
}

///|
/// Streams HTML-escaped text (`&`, `<`, `>`) directly into `buf` without intermediate String allocation.
pub fn write_escaped_html_text(buf : StringBuilder, raw : String) -> Unit {
  let n = raw.length()
  let mut span_start = 0
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 38 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&amp;")
      span_start = i + 1
    } else if cu == 60 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&lt;")
      span_start = i + 1
    } else if cu == 62 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&gt;")
      span_start = i + 1
    }
  }
  if span_start == 0 {
    buf.write_string(raw)
  } else if span_start < n {
    buf.write_substring(raw, span_start, n - span_start)
  }
}

///|
/// Escapes raw text for HTML element body serialization (`&`, `<`, `>`).
/// Returns `raw` directly without allocating when no escapable character is present.
pub fn escape_html_text(raw : String) -> String {
  let n = raw.length()
  let mut first = -1
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 38 || cu == 60 || cu == 62 {
      first = i
      break
    }
  }
  if first < 0 {
    return raw
  }
  let buf = StringBuilder(capacity=n + 16)
  let mut span_start = 0
  for i = first; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 38 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&amp;")
      span_start = i + 1
    } else if cu == 60 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&lt;")
      span_start = i + 1
    } else if cu == 62 {
      if i > span_start {
        buf.write_substring(raw, span_start, i - span_start)
      }
      buf.write_string("&gt;")
      span_start = i + 1
    }
  }
  if span_start < n {
    buf.write_substring(raw, span_start, n - span_start)
  }
  buf.to_string()
}

///|
/// Streams HTML-escaped quoted attribute value (`&`, `<`, `>`, `"`, `'`) directly into `buf`.
pub fn write_escaped_html_attr(buf : StringBuilder, raw : String) -> Unit {
  let n = raw.length()
  let mut span_start = 0
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu <= 62 {
      if cu == 38 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&amp;")
        span_start = i + 1
      } else if cu == 60 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&lt;")
        span_start = i + 1
      } else if cu == 62 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&gt;")
        span_start = i + 1
      } else if cu == 34 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&quot;")
        span_start = i + 1
      } else if cu == 39 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&#39;")
        span_start = i + 1
      }
    }
  }
  if span_start == 0 {
    buf.write_string(raw)
  } else if span_start < n {
    buf.write_substring(raw, span_start, n - span_start)
  }
}

///|
/// Escapes raw attribute values for quoted HTML attributes (`&`, `<`, `>`, `"`, `'`).
/// Returns `raw` directly without allocating when no escapable character is present.
pub fn escape_html_attr(raw : String) -> String {
  let n = raw.length()
  let mut first = -1
  for i = 0; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu <= 62 && (cu == 38 || cu == 60 || cu == 62 || cu == 34 || cu == 39) {
      first = i
      break
    }
  }
  if first < 0 {
    return raw
  }
  let buf = StringBuilder(capacity=n + 16)
  let mut span_start = 0
  for i = first; i < n; i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu <= 62 {
      if cu == 38 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&amp;")
        span_start = i + 1
      } else if cu == 60 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&lt;")
        span_start = i + 1
      } else if cu == 62 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&gt;")
        span_start = i + 1
      } else if cu == 34 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&quot;")
        span_start = i + 1
      } else if cu == 39 {
        if i > span_start {
          buf.write_substring(raw, span_start, i - span_start)
        }
        buf.write_string("&#39;")
        span_start = i + 1
      }
    }
  }
  if span_start < n {
    buf.write_substring(raw, span_start, n - span_start)
  }
  buf.to_string()
}

///|
/// Escapes JSON for safe embedding inside `<script type="application/json">` under strict CSP.
/// Neutralizes `<`, `>`, `&`, U+2028, and U+2029 using standard JSON unicode escapes so
/// payloads containing `</script>` cannot break out of the script element (`SWB-021`).
/// Returns `raw_json` directly without allocating when no escapable character is present.
pub fn escape_script_json(raw_json : String) -> String {
  let n = raw_json.length()
  let mut first = -1
  for i = 0; i < n; i = i + 1 {
    let code = raw_json.code_unit_at(i).to_int()
    if code == 60 ||
      code == 62 ||
      code == 38 ||
      code == 0x2028 ||
      code == 0x2029 {
      first = i
      break
    }
  }
  if first < 0 {
    return raw_json
  }
  let buf = StringBuilder(capacity=n + 24)
  let mut span_start = 0
  for i = first; i < n; i = i + 1 {
    let code = raw_json.code_unit_at(i).to_int()
    if code == 60 {
      if i > span_start {
        buf.write_substring(raw_json, span_start, i - span_start)
      }
      buf.write_string("\\u003c")
      span_start = i + 1
    } else if code == 62 {
      if i > span_start {
        buf.write_substring(raw_json, span_start, i - span_start)
      }
      buf.write_string("\\u003e")
      span_start = i + 1
    } else if code == 38 {
      if i > span_start {
        buf.write_substring(raw_json, span_start, i - span_start)
      }
      buf.write_string("\\u0026")
      span_start = i + 1
    } else if code == 0x2028 {
      if i > span_start {
        buf.write_substring(raw_json, span_start, i - span_start)
      }
      buf.write_string("\\u2028")
      span_start = i + 1
    } else if code == 0x2029 {
      if i > span_start {
        buf.write_substring(raw_json, span_start, i - span_start)
      }
      buf.write_string("\\u2029")
      span_start = i + 1
    }
  }
  if span_start < n {
    buf.write_substring(raw_json, span_start, n - span_start)
  }
  buf.to_string()
}

///|
/// Validates a CSP nonce token (`[A-Za-z0-9+/_=-]+`, non-empty).
pub fn validate_csp_nonce(nonce : String) -> Result[Unit, SafetyError] {
  let n = nonce.length()
  if n == 0 {
    return Err(InvalidNonce(nonce))
  }
  for i = 0; i < n; i = i + 1 {
    let c = nonce.code_unit_at(i).to_int()
    if !is_ascii_alpha_cu(c) &&
      !is_ascii_digit_cu(c) &&
      c != 43 &&
      c != 47 &&
      c != 95 &&
      c != 61 &&
      c != 45 {
      return Err(InvalidNonce(nonce))
    }
  }
  Ok(())
}

///|
/// Emits a CSP-nonce-safe `<script type="application/json">` hydration payload element (`SWB-021`).
pub fn render_hydration_script(
  id : String,
  raw_json : String,
  nonce~ : String? = None,
) -> Result[String, SafetyError] {
  if !is_valid_attr_name(id) {
    return Err(InvalidAttrName(id))
  }
  let nonce_attr = match nonce {
    Some(n) =>
      match validate_csp_nonce(n) {
        Ok(_) => " nonce=\"" + n + "\""
        Err(e) => return Err(e)
      }
    None => ""
  }
  let escaped = escape_script_json(raw_json)
  Ok(
    "<script id=\"" +
    escape_html_attr(id) +
    "\" type=\"application/json\"" +
    nonce_attr +
    ">" +
    escaped +
    "</script>",
  )
}

///|
fn is_svg_anim_tag(tag : String) -> Bool {
  match tag.length() {
    3 => eq_ascii_ci(tag, "set")
    7 => eq_ascii_ci(tag, "animate")
    13 => eq_ascii_ci(tag, "animatemotion")
    16 => eq_ascii_ci(tag, "animatetransform")
    _ => false
  }
}

///|
fn validate_element_sink_value(
  tag : String,
  name : String,
  val : String,
) -> Result[Unit, SafetyError] {
  let nlen = name.length()
  if nlen == 0 {
    return Ok(())
  }
  // O(1) first-char + length switch across all document, event, URL, and SVG-anim sinks.
  match ascii_lower_cu(name.code_unit_at(0).to_int()) {
    97 => // 'a': action
      if nlen == 6 && eq_ascii_ci(name, "action") && !is_safe_url(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    100 => // 'd': <object data>
      if nlen == 4 &&
        tag.length() == 6 &&
        eq_ascii_ci(name, "data") &&
        eq_ascii_ci(tag, "object") &&
        !is_safe_url(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    102 => // 'f': formaction, from (SVG anim)
      if nlen == 10 && eq_ascii_ci(name, "formaction") {
        if !is_safe_url(val) {
          return Err(UnsafeUrl(attr=name, url=val))
        }
      } else if nlen == 4 && eq_ascii_ci(name, "from") && is_svg_anim_tag(tag) {
        if !is_safe_svg_anim_values(val) {
          return Err(UnsafeUrl(attr=name, url=val))
        }
      }
    104 => // 'h': href
      if nlen == 4 && eq_ascii_ci(name, "href") && !is_safe_url(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    105 => // 'i': innerhtml
      if nlen == 9 && eq_ascii_ci(name, "innerhtml") {
        return Err(InvalidAttrName(name))
      }
    111 => // 'o': on*, outerhtml
      if nlen >= 2 {
        let c1 = name.code_unit_at(1).to_int()
        if c1 == 110 || c1 == 78 {
          return Err(EventHandlerAttrForbidden(name))
        }
        if nlen == 9 && eq_ascii_ci(name, "outerhtml") {
          return Err(InvalidAttrName(name))
        }
      }
    112 => // 'p': ping, poster
      if nlen == 4 && eq_ascii_ci(name, "ping") {
        if !is_safe_url_list(val) {
          return Err(UnsafeUrl(attr=name, url=val))
        }
      } else if nlen == 6 && eq_ascii_ci(name, "poster") && !is_safe_url(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    115 => // 's': src, srcdoc, srcset
      if nlen == 3 && eq_ascii_ci(name, "src") {
        if !is_safe_url(val) {
          return Err(UnsafeUrl(attr=name, url=val))
        }
      } else if nlen == 6 {
        if eq_ascii_ci(name, "srcdoc") {
          return Err(InvalidAttrName(name))
        }
        if eq_ascii_ci(name, "srcset") && !is_safe_srcset(val) {
          return Err(UnsafeUrl(attr=name, url=val))
        }
      }
    116 => // 't': to (SVG anim)
      if nlen == 2 &&
        eq_ascii_ci(name, "to") &&
        is_svg_anim_tag(tag) &&
        !is_safe_svg_anim_values(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    118 => // 'v': values (SVG anim)
      if nlen == 6 &&
        eq_ascii_ci(name, "values") &&
        is_svg_anim_tag(tag) &&
        !is_safe_svg_anim_values(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    120 => // 'x': xlink:href
      if nlen == 10 && eq_ascii_ci(name, "xlink:href") && !is_safe_url(val) {
        return Err(UnsafeUrl(attr=name, url=val))
      }
    _ => ()
  }
  Ok(())
}

///|
/// Fast-path attribute validator for callers that have already validated `tag`.
fn validate_attr_for_valid_tag(
  tag : String,
  attr : String,
  val : String,
) -> Result[Unit, SafetyError] {
  if !is_valid_attr_syntax(attr) {
    return Err(InvalidAttrName(attr))
  }
  validate_element_sink_value(tag, attr, val)
}

///|
/// Validates `(tag, attr, val)` jointly under the shared element-aware `SWB-021` policy:
/// tag syntax + raw-text refusal, attribute grammar, document-valued sink rejection (`srcdoc`),
/// `on*` event handler rejection, and URL sink allowlisting (`href`, `src`, `action`,
/// `formaction`, `xlink:href`, `poster`, `<object data>`, `srcset`, `ping`).
pub fn validate_element_attr(
  tag : String,
  attr : String,
  val : String,
) -> Result[Unit, SafetyError] {
  match validate_tag_name(tag) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  validate_attr_for_valid_tag(tag, attr, val)
}

///|
/// Validates a string DOM property write `(tag, prop, val)` under the exact same
/// element-aware `SWB-021` sink policy as `validate_element_attr`.
pub fn validate_element_prop_str(
  tag : String,
  prop : String,
  val : String,
) -> Result[Unit, SafetyError] {
  if prop.is_empty() {
    return Err(InvalidAttrName(prop))
  }
  validate_element_sink_value(tag, prop, val)
}

///|
/// Validates a boolean DOM property write `(tag, prop)` under the shared `SWB-021` policy.
pub fn validate_element_prop_bool(
  tag : String,
  prop : String,
) -> Result[Unit, SafetyError] {
  ignore(tag)
  if prop.is_empty() || is_disallowed_document_sink(prop) {
    return Err(InvalidAttrName(prop))
  }
  if is_event_handler_attr(prop) {
    return Err(EventHandlerAttrForbidden(prop))
  }
  Ok(())
}

///|
/// Validates that a tag is safe and that void elements never carry child nodes (`SWB-021`).
pub fn validate_element_children(
  tag : String,
  child_count : Int,
) -> Result[Unit, SafetyError] {
  match validate_tag_name(tag) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if is_void_element(tag) && child_count > 0 {
    return Err(VoidElementCannotHaveChildren(tag))
  }
  Ok(())
}
