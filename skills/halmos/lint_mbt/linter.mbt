///|
/// Pure MoonBit 4-target (`native`, `wasm`, `wasm-gc`, `js`) deterministic linter
/// for Halmos-grade mathematical exposition and SVG diagram-label alignment.
///
/// Emits structured `HalmosLintIssue` diagnostics ONLY (`HLM-001`..`HLM-007`);
/// never fabricates a numeric "authenticity score".

///|
#derive(Eq, Debug)
pub(all) enum HalmosSeverity {
  Fail
  Warn
}

///|
pub fn HalmosSeverity::as_str(self : HalmosSeverity) -> String {
  match self {
    Fail => "fail"
    Warn => "warn"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HalmosLintIssue {
  rule_id : String
  severity : HalmosSeverity
  line : Int
  excerpt : String
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct HalmosLintReport {
  issues : Array[HalmosLintIssue]
  error_count : Int
  warning_count : Int
  sentence_count : Int
  word_count : Int
  passed : Bool
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else if cp < 0x20 {
      sb.write_char(' ')
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
/// Serialize a `HalmosLintReport` as deterministic compact JSON.
pub fn HalmosLintReport::to_json(self : HalmosLintReport) -> String {
  let sb = StringBuilder(capacity=256 + self.issues.length() * 128)
  sb.write_string("{\"passed\":")
  sb.write_string(self.passed.to_string())
  sb.write_string(",\"error_count\":")
  sb.write_string(self.error_count.to_string())
  sb.write_string(",\"warning_count\":")
  sb.write_string(self.warning_count.to_string())
  sb.write_string(",\"sentence_count\":")
  sb.write_string(self.sentence_count.to_string())
  sb.write_string(",\"word_count\":")
  sb.write_string(self.word_count.to_string())
  sb.write_string(",\"issues\":[")
  for i = 0; i < self.issues.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let iss = self.issues[i]
    sb.write_string("{\"rule_id\":")
    sb.write_string(json_escape(iss.rule_id))
    sb.write_string(",\"severity\":")
    sb.write_string(json_escape(iss.severity.as_str()))
    sb.write_string(",\"line\":")
    sb.write_string(iss.line.to_string())
    sb.write_string(",\"excerpt\":")
    sb.write_string(json_escape(iss.excerpt))
    sb.write_string(",\"detail\":")
    sb.write_string(json_escape(iss.detail))
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn chars_of(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for ch in s {
    out.push(ch)
  }
  out
}

///|
fn slice_chars(cs : Array[Char], start : Int, end_excl : Int) -> String {
  let s = if start < 0 { 0 } else { start }
  let e = if end_excl > cs.length() { cs.length() } else { end_excl }
  if e <= s {
    return ""
  }
  let sb = StringBuilder(capacity=e - s)
  for i = s; i < e; i = i + 1 {
    sb.write_char(cs[i])
  }
  sb.to_string()
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn is_ascii_alpha(c : Char) -> Bool {
  let n = c.to_int()
  (n >= 65 && n <= 90) || (n >= 97 && n <= 122)
}

///|
fn is_ascii_digit(c : Char) -> Bool {
  let n = c.to_int()
  n >= 48 && n <= 57
}

///|
fn is_word_char(c : Char) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == '_'
}

///|
fn ascii_lower_char(c : Char) -> Char {
  let n = c.to_int()
  if n >= 65 && n <= 90 {
    (n + 32).unsafe_to_char()
  } else {
    c
  }
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    sb.write_char(ascii_lower_char(ch))
  }
  sb.to_string()
}

///|
fn trim_ws(s : String) -> String {
  let cs = chars_of(s)
  let mut lo = 0
  let mut hi = cs.length()
  while lo < hi && is_ws(cs[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_ws(cs[hi - 1]) {
    hi = hi - 1
  }
  slice_chars(cs, lo, hi)
}

///|
fn make_excerpt(s : String, max_len? : Int = 90) -> String {
  let cs = chars_of(trim_ws(s))
  if cs.length() <= max_len {
    slice_chars(cs, 0, cs.length())
  } else {
    slice_chars(cs, 0, max_len) + "..."
  }
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=64)
  for ch in text {
    if ch == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn chars_match_at(
  hay : Array[Char],
  pos : Int,
  needle : Array[Char],
) -> Bool {
  if pos < 0 || pos + needle.length() > hay.length() {
    return false
  }
  for i = 0; i < needle.length(); i = i + 1 {
    if hay[pos + i] != needle[i] {
      return false
    }
  }
  true
}

///|
fn find_sub_chars(
  hay : Array[Char],
  needle : Array[Char],
  start : Int,
) -> Int {
  if needle.is_empty() {
    return start
  }
  let lim = hay.length() - needle.length()
  let mut i = if start < 0 { 0 } else { start }
  while i <= lim {
    if chars_match_at(hay, i, needle) {
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// Match `needle` (already lowercase) in `hay` (already lowercase) with word boundaries
/// on alphabetic ends, returning the start index or `-1`.
fn find_word_phrase(
  hay : Array[Char],
  needle_str : String,
  start : Int,
) -> Int {
  let needle = chars_of(needle_str)
  if needle.is_empty() {
    return -1
  }
  let mut pos = if start < 0 { 0 } else { start }
  let lim = hay.length() - needle.length()
  while pos <= lim {
    if chars_match_at(hay, pos, needle) {
      let left_ok = if is_word_char(needle[0]) {
        pos == 0 || !is_word_char(hay[pos - 1])
      } else {
        true
      }
      let end_idx = pos + needle.length()
      let right_ok = if is_word_char(needle[needle.length() - 1]) {
        end_idx == hay.length() || !is_word_char(hay[end_idx])
      } else {
        true
      }
      if left_ok && right_ok {
        return pos
      }
    }
    pos = pos + 1
  }
  -1
}

///|
fn has_word_phrase(hay : Array[Char], needle_str : String) -> Bool {
  find_word_phrase(hay, needle_str, 0) >= 0
}

///|
fn is_thematic_break(trimmed : String) -> Bool {
  let cs = chars_of(trimmed)
  if cs.length() < 3 {
    return false
  }
  let first = cs[0]
  if first != '-' && first != '*' && first != '_' {
    return false
  }
  for c in cs {
    if c != first && c != ' ' {
      return false
    }
  }
  true
}

///|
fn strip_heading_prefix(trimmed : String) -> Bool {
  let cs = chars_of(trimmed)
  let mut i = 0
  while i < cs.length() && i < 6 && cs[i] == '#' {
    i = i + 1
  }
  i > 0 && i < cs.length() && cs[i] == ' '
}

///|
fn fence_char_if_any(trimmed : String) -> (Char, Int)? {
  let cs = chars_of(trimmed)
  if cs.length() < 3 {
    return None
  }
  let c = cs[0]
  if c != '`' && c != '~' {
    return None
  }
  let mut k = 0
  while k < cs.length() && cs[k] == c {
    k = k + 1
  }
  if k >= 3 {
    Some((c, k))
  } else {
    None
  }
}

///|
fn strip_blockquote_and_list(trimmed : String) -> (String, Bool) {
  let mut cs = chars_of(trimmed)
  let mut pos = 0
  while pos < cs.length() && cs[pos] == '>' {
    pos = pos + 1
    while pos < cs.length() && is_ws(cs[pos]) {
      pos = pos + 1
    }
  }
  let after_bq = trim_ws(slice_chars(cs, pos, cs.length()))
  cs = chars_of(after_bq)
  if cs.length() >= 2 &&
    (cs[0] == '-' || cs[0] == '*' || cs[0] == '+') &&
    cs[1] == ' ' {
    return (trim_ws(slice_chars(cs, 2, cs.length())), true)
  }
  // Ordered list: digits followed by '.' or ')' and space
  let mut d = 0
  while d < cs.length() && is_ascii_digit(cs[d]) {
    d = d + 1
  }
  if d > 0 &&
    d + 1 < cs.length() &&
    (cs[d] == '.' || cs[d] == ')') &&
    cs[d + 1] == ' ' {
    return (trim_ws(slice_chars(cs, d + 2, cs.length())), true)
  }
  (after_bq, false)
}

///|
/// Strip markdown link syntax `[label](url)` -> `label` and `**bold**` -> `bold`
/// while preserving inline code spans and inline math spans untouched.
fn strip_markdown_inline_wrappers(line : String) -> String {
  let cs = chars_of(line)
  let n = cs.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    if cs[i] == '`' {
      sb.write_char('`')
      i = i + 1
      while i < n && cs[i] != '`' {
        sb.write_char(cs[i])
        i = i + 1
      }
      if i < n {
        sb.write_char('`')
        i = i + 1
      }
    } else if cs[i] == '$' {
      sb.write_char('$')
      i = i + 1
      while i < n && cs[i] != '$' {
        sb.write_char(cs[i])
        i = i + 1
      }
      if i < n {
        sb.write_char('$')
        i = i + 1
      }
    } else if cs[i] == '*' && i + 1 < n && cs[i + 1] == '*' {
      i = i + 2
    } else if cs[i] == '[' {
      let close_b = find_sub_chars(cs, [']'], i + 1)
      if close_b > i && close_b + 1 < n && cs[close_b + 1] == '(' {
        let close_p = find_sub_chars(cs, [')'], close_b + 2)
        if close_p > close_b + 1 {
          sb.write_string(slice_chars(cs, i + 1, close_b))
          i = close_p + 1
          continue
        }
      }
      sb.write_char('[')
      i = i + 1
    } else {
      sb.write_char(cs[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
priv struct ParagraphBlock {
  lines : Array[(Int, String)]
}

///|
fn extract_markdown_paragraphs(text : String) -> Array[ParagraphBlock] {
  let raw_lines = split_lines(text)
  let n = raw_lines.length()
  let mut i = 0
  // Skip YAML frontmatter
  if n >= 2 && trim_ws(raw_lines[0]) == "---" {
    let mut j = 1
    while j < n {
      let tj = trim_ws(raw_lines[j])
      if tj == "---" || tj == "..." {
        i = j + 1
        break
      }
      j = j + 1
    }
  }
  let paras : Array[ParagraphBlock] = []
  let mut cur : Array[(Int, String)] = []
  let mut fence_char : Char? = None
  let mut fence_len = 0
  let mut in_display_math = false

  let flush = () => {
    if !cur.is_empty() {
      paras.push({ lines: cur })
      cur = []
    }
  }

  while i < n {
    let lineno = i + 1
    let trimmed = trim_ws(raw_lines[i])
    i = i + 1

    match fence_char {
      Some(fc) => {
        match fence_char_if_any(trimmed) {
          Some((c2, l2)) if c2 == fc && l2 >= fence_len => fence_char = None
          _ => ()
        }
        continue
      }
      None =>
        match fence_char_if_any(trimmed) {
          Some((fc, fl)) => {
            flush()
            fence_char = Some(fc)
            fence_len = fl
            continue
          }
          None => ()
        }
    }

    if in_display_math {
      if trimmed.contains("$$") || trimmed.contains("\\]") {
        in_display_math = false
      }
      continue
    }
    if trimmed.has_prefix("$$") {
      flush()
      let cs = chars_of(trimmed)
      if find_sub_chars(cs, ['$', '$'], 2) < 0 {
        in_display_math = true
      }
      continue
    }
    if trimmed.has_prefix("\\[") {
      flush()
      if !trimmed.contains("\\]") {
        in_display_math = true
      }
      continue
    }
    if trimmed.is_empty() || is_thematic_break(trimmed) {
      flush()
      continue
    }
    // Skip Markdown tables
    if trimmed.has_prefix("|") && trimmed.has_suffix("|") {
      flush()
      continue
    }
    // Skip standalone image lines
    if trimmed.has_prefix("![") && trimmed.has_suffix(")") {
      flush()
      continue
    }
    // Skip headings
    if strip_heading_prefix(trimmed) {
      flush()
      continue
    }
    let (body0, is_list) = strip_blockquote_and_list(trimmed)
    if is_list {
      flush()
    }
    let body = strip_markdown_inline_wrappers(body0)
    if !body.is_empty() {
      cur.push((lineno, body))
    }
  }
  flush()
  paras
}

///|
fn extract_html_paragraphs(text : String) -> Array[ParagraphBlock] {
  let cs = chars_of(text)
  let n = cs.length()
  let paras : Array[ParagraphBlock] = []
  let mut cur_line = 1
  let mut para_start_line = 1
  let buf = StringBuilder(capacity=128)
  let mut skip_tag : String? = None

  let flush = () => {
    let s = trim_ws(buf.to_string())
    buf.reset()
    if !s.is_empty() {
      paras.push({ lines: [(para_start_line, s)] })
    }
  }

  let mut i = 0
  while i < n {
    if cs[i] == '\n' {
      cur_line = cur_line + 1
      match skip_tag {
        None => buf.write_char(' ')
        Some(_) => ()
      }
      i = i + 1
      continue
    }
    if cs[i] == '<' {
      let close = find_sub_chars(cs, ['>'], i + 1)
      if close < 0 {
        break
      }
      let inner = trim_ws(slice_chars(cs, i + 1, close))
      let lower_inner = ascii_lower(inner)
      // Count newlines inside tag
      for k = i; k <= close; k = k + 1 {
        if cs[k] == '\n' {
          cur_line = cur_line + 1
        }
      }
      match skip_tag {
        Some(stag) => {
          if lower_inner.has_prefix("/" + stag) {
            skip_tag = None
          }
          i = close + 1
          continue
        }
        None => {
          if lower_inner.has_prefix("script") {
            flush()
            skip_tag = Some("script")
          } else if lower_inner.has_prefix("style") {
            flush()
            skip_tag = Some("style")
          } else if lower_inner.has_prefix("pre") {
            flush()
            skip_tag = Some("pre")
          } else if lower_inner.has_prefix("svg") {
            flush()
            skip_tag = Some("svg")
          } else if lower_inner.has_prefix("math") &&
            lower_inner.contains("display=\"block\"") {
            flush()
            skip_tag = Some("math")
          } else if lower_inner == "code" ||
            lower_inner.has_prefix("code ") ||
            lower_inner == "/code" {
            buf.write_char('`')
          } else if lower_inner.has_prefix("p") &&
            (lower_inner.length() == 1 || lower_inner.has_prefix("p ")) {
            flush()
            para_start_line = cur_line
          } else if lower_inner == "/p" ||
            lower_inner == "/li" ||
            lower_inner == "/div" ||
            lower_inner == "/section" ||
            lower_inner == "/blockquote" ||
            lower_inner == "br" ||
            lower_inner == "br/" {
            flush()
            para_start_line = cur_line
          } else if lower_inner == "li" || lower_inner.has_prefix("li ") {
            flush()
            para_start_line = cur_line
          } else if lower_inner.has_prefix("h1") ||
            lower_inner.has_prefix("h2") ||
            lower_inner.has_prefix("h3") ||
            lower_inner.has_prefix("h4") {
            flush()
            skip_tag = Some(slice_chars(chars_of(lower_inner), 0, 2))
          }
          i = close + 1
          continue
        }
      }
    }
    match skip_tag {
      Some(_) => i = i + 1
      None => {
        if buf.is_empty() && !is_ws(cs[i]) {
          para_start_line = cur_line
        }
        if cs[i] == '&' {
          let semi = find_sub_chars(cs, [';'], i + 1)
          if semi > i && semi - i <= 8 {
            let ent = slice_chars(cs, i + 1, semi)
            if ent == "amp" {
              buf.write_char('&')
              i = semi + 1
              continue
            } else if ent == "lt" {
              buf.write_char('<')
              i = semi + 1
              continue
            } else if ent == "gt" {
              buf.write_char('>')
              i = semi + 1
              continue
            } else if ent == "quot" {
              buf.write_char('"')
              i = semi + 1
              continue
            } else if ent == "nbsp" {
              buf.write_char(' ')
              i = semi + 1
              continue
            }
          }
        }
        buf.write_char(cs[i])
        i = i + 1
      }
    }
  }
  flush()
  paras
}

///|
priv struct SentenceSpan {
  line : Int
  para_idx : Int
  raw : String
}

///|
fn ends_with_abbrev(prefix : String) -> Bool {
  let cs = chars_of(trim_ws(prefix))
  if cs.is_empty() || cs[cs.length() - 1] != '.' {
    return false
  }
  let mut start = cs.length() - 1
  while start > 0 && !is_ws(cs[start - 1]) {
    start = start - 1
  }
  let tok = slice_chars(cs, start, cs.length())
  let low = ascii_lower(tok)
  // Single uppercase initial like "R."
  if cs.length() - start == 2 &&
    cs[start].to_int() >= 65 &&
    cs[start].to_int() <= 90 {
    return true
  }
  low == "e.g." ||
  low == "i.e." ||
  low == "cf." ||
  low == "vs." ||
  low == "etc." ||
  low == "fig." ||
  low == "eq." ||
  low == "eqs." ||
  low == "sec." ||
  low == "thm." ||
  low == "lem." ||
  low == "prop." ||
  low == "cor." ||
  low == "def." ||
  low == "rem." ||
  low == "no." ||
  low == "ch." ||
  low == "vol." ||
  low == "p." ||
  low == "pp." ||
  low == "al."
}

///|
fn split_paragraph_sentences(
  para : ParagraphBlock,
  para_idx : Int,
) -> Array[SentenceSpan] {
  // Flatten paragraph lines while tracking character offset -> line number
  let joined = StringBuilder(capacity=256)
  let line_starts : Array[(Int, Int)] = []
  let mut char_pos = 0
  for idx = 0; idx < para.lines.length(); idx = idx + 1 {
    if idx > 0 {
      joined.write_char(' ')
      char_pos = char_pos + 1
    }
    let (lno, txt) = para.lines[idx]
    line_starts.push((char_pos, lno))
    joined.write_string(txt)
    char_pos = char_pos + chars_of(txt).length()
  }
  let line_at = (offset : Int) => {
    let mut best = line_starts[0].1
    for entry in line_starts {
      if entry.0 <= offset {
        best = entry.1
      } else {
        break
      }
    }
    best
  }

  let cs = chars_of(joined.to_string())
  let n = cs.length()
  let out : Array[SentenceSpan] = []
  let mut seg_start = 0
  let mut i = 0
  let mut in_backtick = false
  let mut in_dollar = false
  let mut in_paren_math = false

  while i < n {
    let c = cs[i]
    if !in_dollar && !in_paren_math && c == '`' {
      in_backtick = !in_backtick
      i = i + 1
      continue
    }
    if in_backtick {
      i = i + 1
      continue
    }
    if !in_paren_math && c == '$' && (i == 0 || cs[i - 1] != '\\') {
      in_dollar = !in_dollar
      i = i + 1
      continue
    }
    if !in_dollar && c == '\\' && i + 1 < n && cs[i + 1] == '(' {
      in_paren_math = true
      i = i + 2
      continue
    }
    if in_paren_math && c == '\\' && i + 1 < n && cs[i + 1] == ')' {
      in_paren_math = false
      i = i + 2
      continue
    }
    if !in_dollar && !in_paren_math && (c == '.' || c == '!' || c == '?') {
      // Skip decimals like 3.14 and ellipses ...
      if c == '.' &&
        i > 0 &&
        i + 1 < n &&
        is_ascii_digit(cs[i - 1]) &&
        is_ascii_digit(cs[i + 1]) {
        i = i + 1
        continue
      }
      if c == '.' && i + 1 < n && cs[i + 1] == '.' {
        i = i + 1
        continue
      }
      let next_is_boundary = i + 1 == n ||
        is_ws(cs[i + 1]) ||
        cs[i + 1] == '"' ||
        cs[i + 1] == ')' ||
        cs[i + 1] == ']'
      if next_is_boundary {
        let cand = slice_chars(cs, seg_start, i + 1)
        if c == '.' && ends_with_abbrev(cand) {
          i = i + 1
          continue
        }
        let mut end_pos = i + 1
        while end_pos < n &&
              (cs[end_pos] == '"' || cs[end_pos] == ')' || cs[end_pos] == ']') {
          end_pos = end_pos + 1
        }
        let sent_txt = trim_ws(slice_chars(cs, seg_start, end_pos))
        if !sent_txt.is_empty() {
          out.push({ line: line_at(seg_start), para_idx, raw: sent_txt })
        }
        i = end_pos
        while i < n && is_ws(cs[i]) {
          i = i + 1
        }
        seg_start = i
        continue
      }
    }
    i = i + 1
  }
  let tail = trim_ws(slice_chars(cs, seg_start, n))
  if !tail.is_empty() {
    out.push({ line: line_at(seg_start), para_idx, raw: tail })
  }
  out
}

///|
/// Strip ONLY inline backtick spans `` `...` `` (preserving inline math `$...$` for HLM-002).
fn strip_backtick_code(s : String) -> String {
  let cs = chars_of(s)
  let n = cs.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    if cs[i] == '`' {
      sb.write_char(' ')
      i = i + 1
      while i < n && cs[i] != '`' {
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
    } else {
      sb.write_char(cs[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// Strip inline backtick spans AND inline math spans (`$...$` and `\(...\)`) for prose lexical checks.
fn strip_code_and_math(s : String) -> String {
  let cs = chars_of(s)
  let n = cs.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    if cs[i] == '`' {
      sb.write_char(' ')
      i = i + 1
      while i < n && cs[i] != '`' {
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
    } else if cs[i] == '$' && (i == 0 || cs[i - 1] != '\\') {
      sb.write_char(' ')
      i = i + 1
      while i < n && !(cs[i] == '$' && cs[i - 1] != '\\') {
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
    } else if cs[i] == '\\' && i + 1 < n && cs[i + 1] == '(' {
      sb.write_char(' ')
      i = i + 2
      while i < n && !(cs[i] == '\\' && i + 1 < n && cs[i + 1] == ')') {
        i = i + 1
      }
      if i + 1 < n {
        i = i + 2
      }
    } else {
      sb.write_char(cs[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn count_words(s : String) -> Int {
  let cs = chars_of(s)
  let mut in_tok = false
  let mut cnt = 0
  for c in cs {
    if is_ws(c) {
      in_tok = false
    } else if !in_tok {
      in_tok = true
      cnt = cnt + 1
    }
  }
  cnt
}

///|
fn is_math_start_char(c : Char) -> Bool {
  let cp = c.to_int()
  // Common Unicode math / logic operators & Greek letters
  c == '∀' ||
  c == '∃' ||
  c == '⇒' ||
  c == '⇔' ||
  c == '∴' ||
  c == '∈' ||
  c == '∉' ||
  c == '⊆' ||
  c == '⊂' ||
  c == '≤' ||
  c == '≥' ||
  c == '≠' ||
  c == '≈' ||
  c == '≡' ||
  c == '∑' ||
  c == '∏' ||
  c == '∫' ||
  c == '√' ||
  c == '∞' ||
  c == '→' ||
  c == '↦' ||
  c == '←' ||
  c == '↔' ||
  c == '∧' ||
  c == '∨' ||
  c == '¬' ||
  c == '⊕' ||
  c == '⊗' ||
  c == '∘' ||
  (cp >= 0x0391 && cp <= 0x03C9) // Greek Α..ω
}

///|
/// HLM-001 (FAIL): Sentence starts with a math symbol (`$`, `\(`, `∀`, `∃`, `⇒`),
/// bare backtick identifier, or single-letter non-word math token (`f is...`, `x > 0...`).
fn check_hlm001_symbol_start(
  sent : SentenceSpan,
  out : Array[HalmosLintIssue],
) -> Unit {
  let cs = chars_of(sent.raw)
  let mut i = 0
  while i < cs.length() &&
        (
          is_ws(cs[i]) ||
          cs[i] == '"' ||
          cs[i] == '\'' ||
          cs[i] == '(' ||
          cs[i] == '[' ||
          cs[i] == '\u201c' ||
          cs[i] == '\u2018'
        ) {
    i = i + 1
  }
  if i >= cs.length() {
    return
  }
  let c = cs[i]
  if c == '$' || (c == '\\' && i + 1 < cs.length() && cs[i + 1] == '(') {
    out.push({
      rule_id: "HLM-001",
      severity: Fail,
      line: sent.line,
      excerpt: make_excerpt(sent.raw),
      detail: "Sentence starts with a math span; open with an English noun phrase (e.g., 'The map $f$...').",
    })
    return
  }
  if is_math_start_char(c) {
    out.push({
      rule_id: "HLM-001",
      severity: Fail,
      line: sent.line,
      excerpt: make_excerpt(sent.raw),
      detail: "Sentence starts with a mathematical symbol; spell out the English word or put a noun in apposition.",
    })
    return
  }
  if c == '`' {
    out.push({
      rule_id: "HLM-001",
      severity: Fail,
      line: sent.line,
      excerpt: make_excerpt(sent.raw),
      detail: "Sentence starts with a backtick identifier; introduce its noun first (e.g., 'The box `sign_core`...').",
    })
    return
  }
  // Single-letter math token other than English words "A" or "I"
  if is_ascii_alpha(c) && c != 'A' && c != 'a' && c != 'I' {
    let next_is_sep = i + 1 == cs.length() ||
      cs[i + 1] == ' ' ||
      cs[i + 1] == '=' ||
      cs[i + 1] == '<' ||
      cs[i + 1] == '>' ||
      cs[i + 1] == ',' ||
      cs[i + 1] == ':' ||
      cs[i + 1] == '+' ||
      cs[i + 1] == '-' ||
      cs[i + 1] == '_' ||
      cs[i + 1] == '^' ||
      cs[i + 1] == '('
    if next_is_sep {
      out.push({
        rule_id: "HLM-001",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Sentence starts with a single-letter math token; precede it with its mathematical noun.",
      })
    }
  }
}

///|
/// HLM-002 (FAIL): Logical symbols (`∀`, `∃`, `⇒`, `⇔`, `∴`, `\forall`, `\exists`, `\implies`, `\therefore`)
/// inside running prose outside display math.
fn check_hlm002_prose_logic(
  sent : SentenceSpan,
  out : Array[HalmosLintIssue],
) -> Unit {
  let no_code = strip_backtick_code(sent.raw)
  let cs = chars_of(no_code)
  for c in cs {
    if c == '∀' || c == '∃' || c == '⇒' || c == '⇔' || c == '∴' {
      out.push({
        rule_id: "HLM-002",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Logical symbol '" +
        c.to_string() +
        "' used in running prose; write English words ('for every', 'there exists', 'implies').",
      })
      return
    }
  }
  let macros = ["\\forall", "\\exists", "\\implies", "\\therefore"]
  for mac in macros {
    let mc = chars_of(mac)
    let mut pos = 0
    while true {
      let idx = find_sub_chars(cs, mc, pos)
      if idx < 0 {
        break
      }
      let end_idx = idx + mc.length()
      if end_idx == cs.length() || !is_ascii_alpha(cs[end_idx]) {
        out.push({
          rule_id: "HLM-002",
          severity: Fail,
          line: sent.line,
          excerpt: make_excerpt(sent.raw),
          detail: "Logical macro '" +
          mac +
          "' used in running prose outside display math; write the English phrase instead.",
        })
        return
      }
      pos = end_idx
    }
  }
}

///|
fn is_exempt_simply_phrase(hay : Array[Char], pos_after_simply : Int) -> Bool {
  let mut k = pos_after_simply
  while k < hay.length() && is_ws(hay[k]) {
    k = k + 1
  }
  let exempt_terms = [
    "connected", "transitive", "ordered", "laced", "periodic",
  ]
  for term in exempt_terms {
    let tc = chars_of(term)
    if chars_match_at(hay, k, tc) {
      let end_idx = k + tc.length()
      if end_idx == hay.length() || !is_word_char(hay[end_idx]) {
        return true
      }
    }
  }
  false
}

///|
/// HLM-003 (FAIL): Banned handwave words, explicitly exempting technical terms
/// such as `simply connected`, `simply transitive`, `simply ordered`, `simply laced`.
fn check_hlm003_handwaves(
  sent : SentenceSpan,
  out : Array[HalmosLintIssue],
) -> Unit {
  let clean = ascii_lower(strip_code_and_math(sent.raw))
  let hay = chars_of(clean)
  let fixed_handwaves = [
    "clearly", "obviously", "trivially", "easily seen", "it is easy to see", "easy to see",
    "easy to verify", "needless to say", "straightforward to see", "straightforward to verify",
    "evidently", "plainly", "by inspection",
  ]
  for hw in fixed_handwaves {
    if has_word_phrase(hay, hw) {
      out.push({
        rule_id: "HLM-003",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Banned handwave '" +
        hw +
        "': show the short step explicitly or cite its proof.",
      })
    }
  }
  // Check "simply" with technical-term compound exemption
  let mut search_from = 0
  while true {
    let idx = find_word_phrase(hay, "simply", search_from)
    if idx < 0 {
      break
    }
    let after = idx + 6
    if !is_exempt_simply_phrase(hay, after) {
      out.push({
        rule_id: "HLM-003",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Banned adverbial handwave 'simply': state the mechanism directly (technical uses like 'simply connected' are exempt).",
      })
      break
    }
    search_from = after
  }
}

///|
fn has_not_x_but_y(hay : Array[Char]) -> Bool {
  let mut pos = 0
  while true {
    let idx = find_word_phrase(hay, "not", pos)
    if idx < 0 {
      return false
    }
    let scan_start = idx + 3
    let max_end = if scan_start + 65 < hay.length() {
      scan_start + 65
    } else {
      hay.length()
    }
    let mut k = scan_start
    while k < max_end {
      let c = hay[k]
      if c == '.' || c == '!' || c == '?' || c == ';' || c == ':' {
        break
      }
      if c == ',' && k > scan_start + 2 {
        let mut m = k + 1
        while m < max_end && is_ws(hay[m]) {
          m = m + 1
        }
        let but_cs = chars_of("but")
        if chars_match_at(hay, m, but_cs) {
          let after_but = m + 3
          if after_but == hay.length() || !is_word_char(hay[after_but]) {
            return true
          }
        }
      }
      k = k + 1
    }
    pos = scan_start
  }
  false
}

///|
/// HLM-004 (FAIL): Meta-caricature and banned AI-slop tells.
fn check_hlm004_caricature_and_slop(
  sent : SentenceSpan,
  out : Array[HalmosLintIssue],
) -> Unit {
  let clean = ascii_lower(strip_code_and_math(sent.raw))
  let hay = chars_of(clean)
  let banned = [
    "as halmos", "halmos would", "in the spirit of halmos", "halmos-style", "halmos style",
    "whilst", "betwixt", "whence", "henceforth", "heretofore", "aforementioned",
    "delve", "delves", "delved", "delving", "tapestry", "pivotal", "utilize", "utilizes",
    "utilized", "utilizing", "leverage", "leverages", "leveraged", "leveraging",
    "it is worth noting", "it is important to note", "worth noting that", "in conclusion,",
    "in summary,", "to summarize,", "testament to", "due to the fact that",
  ]
  for pat in banned {
    if has_word_phrase(hay, pat) {
      out.push({
        rule_id: "HLM-004",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Meta-caricature or AI-slop phrase '" +
        pat +
        "': cut filler and state the mathematical fact directly.",
      })
    }
  }
  if has_not_x_but_y(hay) {
    out.push({
      rule_id: "HLM-004",
      severity: Fail,
      line: sent.line,
      excerpt: make_excerpt(sent.raw),
      detail: "Staged 'not X, but Y' contrast template detected; state directly what the mathematical object is.",
    })
  }
}

///|
/// HLM-005 (FAIL): `iff` used inside a definition sentence (`is called`, `we define`, `is said to be`, etc.).
fn check_hlm005_iff_in_definition(
  sent : SentenceSpan,
  out : Array[HalmosLintIssue],
) -> Unit {
  let clean = ascii_lower(strip_code_and_math(sent.raw))
  let hay = chars_of(clean)
  if !has_word_phrase(hay, "iff") {
    return
  }
  let def_cues = [
    "is called", "are called", "we define", "is said to be", "are said to be", "we say",
    "defined as", "is defined to be",
  ]
  for cue in def_cues {
    if has_word_phrase(hay, cue) {
      out.push({
        rule_id: "HLM-005",
        severity: Fail,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Misuse of 'iff' inside a definition sentence ('" +
        cue +
        "'); write 'if' in definitions and reserve 'iff' for biconditional statements.",
      })
      return
    }
  }
}

///|
/// Extract inline math bodies (`$...$` and `\(...\)`) outside backtick code spans.
fn extract_inline_math_bodies(s : String) -> Array[String] {
  let no_code = strip_backtick_code(s)
  let cs = chars_of(no_code)
  let n = cs.length()
  let out : Array[String] = []
  let mut i = 0
  while i < n {
    if cs[i] == '$' && (i == 0 || cs[i - 1] != '\\') {
      let start = i + 1
      i = start
      while i < n && !(cs[i] == '$' && cs[i - 1] != '\\') {
        i = i + 1
      }
      if i < n {
        out.push(slice_chars(cs, start, i))
        i = i + 1
      }
    } else if cs[i] == '\\' && i + 1 < n && cs[i + 1] == '(' {
      let start = i + 2
      i = start
      while i < n && !(cs[i] == '\\' && i + 1 < n && cs[i + 1] == ')') {
        i = i + 1
      }
      if i + 1 < n {
        out.push(slice_chars(cs, start, i))
        i = i + 2
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
/// Strip `\text{...}`, `\mathrm{...}`, `\operatorname{...}` and escaped `\_` so
/// readable identifier names do not count as subscript index soup.
fn strip_math_text_macros(body : String) -> String {
  let cs = chars_of(body)
  let n = cs.length()
  let sb = StringBuilder(capacity=n)
  let macros = ["\\text{", "\\mathrm{", "\\operatorname{"]
  let mut i = 0
  while i < n {
    if cs[i] == '\\' && i + 1 < n && cs[i + 1] == '_' {
      i = i + 2
      continue
    }
    let mut matched = false
    for mac in macros {
      let mc = chars_of(mac)
      if chars_match_at(cs, i, mc) {
        let close = find_sub_chars(cs, ['}'], i + mc.length())
        if close >= 0 {
          i = close + 1
          matched = true
          break
        }
      }
    }
    if matched {
      continue
    }
    sb.write_char(cs[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn has_nested_subscript(body : String) -> Bool {
  let cs = chars_of(body)
  let n = cs.length()
  for i = 0; i < n; i = i + 1 {
    if cs[i] == '_' && i + 1 < n {
      if cs[i + 1] == '{' {
        let mut depth = 1
        let mut j = i + 2
        while j < n && depth > 0 {
          if cs[j] == '{' {
            depth = depth + 1
          } else if cs[j] == '}' {
            depth = depth - 1
          } else if cs[j] == '_' {
            return true
          }
          j = j + 1
        }
        // Adjacent `_{...}_{...}`
        if j < n && cs[j] == '_' {
          return true
        }
      } else if i + 2 < n && cs[i + 2] == '_' {
        return true
      }
    }
  }
  false
}

///|
fn count_subscripts_in_math(body : String) -> Int {
  let cs = chars_of(body)
  let mut cnt = 0
  for c in cs {
    if c == '_' {
      cnt = cnt + 1
    }
  }
  cnt
}

///|
/// HLM-006 (WARN): Subscript/index soup (`_{...}_{...}`, nested subscripts, or >2
/// subscripted symbols per sentence) and cadence diagnostics (>45-word sentences,
/// monotone uniform-length runs).
fn check_hlm006_subscripts_and_cadence(
  sentences : Array[SentenceSpan],
  out : Array[HalmosLintIssue],
) -> Unit {
  let lengths : Array[Int] = []
  for sent in sentences {
    let w = count_words(sent.raw)
    lengths.push(w)
    if w > 45 {
      out.push({
        rule_id: "HLM-006",
        severity: Warn,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Long sentence (" +
        w.to_string() +
        " words > 45); split the main claim from its supporting mechanism.",
      })
    }
    let math_bodies = extract_inline_math_bodies(sent.raw)
    let mut sub_count = 0
    let mut nested = false
    for body in math_bodies {
      let cleaned = strip_math_text_macros(body)
      if has_nested_subscript(cleaned) {
        nested = true
      }
      sub_count = sub_count + count_subscripts_in_math(cleaned)
    }
    if nested {
      out.push({
        rule_id: "HLM-006",
        severity: Warn,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "Nested or chained subscript index soup detected (`_{...}_{...}` or `x_{i_j}`); simplify notation.",
      })
    } else if sub_count > 2 {
      out.push({
        rule_id: "HLM-006",
        severity: Warn,
        line: sent.line,
        excerpt: make_excerpt(sent.raw),
        detail: "High subscript density (" +
        sub_count.to_string() +
        " subscripted symbols > 2 in one sentence); cut unneeded indices.",
      })
    }
  }
  // Check uniform monotone cadence runs (5+ consecutive sentences in same paragraph within +-3 words at mean >= 15)
  let n = sentences.length()
  if n >= 5 {
    let mut i = 0
    while i <= n - 5 {
      let p_id = sentences[i].para_idx
      let mut same_para = true
      let mut sum = 0
      let mut min_w = lengths[i]
      let mut max_w = lengths[i]
      for k = 0; k < 5; k = k + 1 {
        if sentences[i + k].para_idx != p_id {
          same_para = false
          break
        }
        let lw = lengths[i + k]
        sum = sum + lw
        if lw < min_w {
          min_w = lw
        }
        if lw > max_w {
          max_w = lw
        }
      }
      if same_para && sum >= 75 && max_w - min_w <= 6 {
        out.push({
          rule_id: "HLM-006",
          severity: Warn,
          line: sentences[i].line,
          excerpt: make_excerpt(sentences[i].raw),
          detail: "Monotone sentence-length run (5 consecutive sentences between " +
          min_w.to_string() +
          " and " +
          max_w.to_string() +
          " words); vary short pivots with longer explanatory arcs.",
        })
        i = i + 5
      } else {
        i = i + 1
      }
    }
  }
}

///|
/// HLM-007 (FAIL): Verify every required SVG diagram label token appears verbatim in `prose`.
pub fn check_diagram_alignment(
  prose : String,
  expected_labels : Array[String],
) -> Array[HalmosLintIssue] {
  let out : Array[HalmosLintIssue] = []
  for label in expected_labels {
    let trimmed = trim_ws(label)
    if trimmed.is_empty() {
      continue
    }
    if !prose.contains(trimmed) {
      out.push({
        rule_id: "HLM-007",
        severity: Fail,
        line: 1,
        excerpt: trimmed,
        detail: "Required SVG diagram label '" +
        trimmed +
        "' is missing verbatim from companion prose.",
      })
    }
  }
  out
}

///|
/// Lint Markdown or HTML mathematical exposition across rules `HLM-001`..`HLM-006`,
/// plus optional `HLM-007` diagram label alignment when `expected_labels` is non-empty.
pub fn lint_prose(
  text : String,
  is_html? : Bool = false,
  expected_labels? : Array[String] = [],
) -> HalmosLintReport {
  let paras = if is_html {
    extract_html_paragraphs(text)
  } else {
    extract_markdown_paragraphs(text)
  }
  let sentences : Array[SentenceSpan] = []
  let mut total_words = 0
  for p_idx = 0; p_idx < paras.length(); p_idx = p_idx + 1 {
    let sents = split_paragraph_sentences(paras[p_idx], p_idx)
    for s in sents {
      total_words = total_words + count_words(s.raw)
      sentences.push(s)
    }
  }
  let issues : Array[HalmosLintIssue] = []
  for sent in sentences {
    check_hlm001_symbol_start(sent, issues)
    check_hlm002_prose_logic(sent, issues)
    check_hlm003_handwaves(sent, issues)
    check_hlm004_caricature_and_slop(sent, issues)
    check_hlm005_iff_in_definition(sent, issues)
  }
  check_hlm006_subscripts_and_cadence(sentences, issues)
  if !expected_labels.is_empty() {
    // Check required SVG labels strictly against extracted prose (excluding <svg>, <script>, <style>)
    let prose_sb = StringBuilder(capacity=text.length())
    for sent in sentences {
      prose_sb.write_string(sent.raw)
      prose_sb.write_char('\n')
    }
    let align_issues = check_diagram_alignment(
      prose_sb.to_string(),
      expected_labels,
    )
    for ai in align_issues {
      issues.push(ai)
    }
  }
  let mut error_count = 0
  let mut warning_count = 0
  for iss in issues {
    match iss.severity {
      Fail => error_count = error_count + 1
      Warn => warning_count = warning_count + 1
    }
  }
  {
    issues,
    error_count,
    warning_count,
    sentence_count: sentences.length(),
    word_count: total_words,
    passed: error_count == 0,
  }
}
