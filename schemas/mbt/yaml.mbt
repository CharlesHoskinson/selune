///| Pure MoonBit YAML 1.2 parser and serializer (`parse_yaml`, `json_to_yaml`).
/// Supports comments, block mappings, block sequences (both indented and same-indent
/// `- ` under mapping keys), multiline plain scalars, literal/folded block scalars
/// (`|`, `>`, `|-`, `>+`, etc.), single/double quoted strings, flow lists/maps,
/// and YAML 1.2 Core Schema scalar typing (null, bool, int, float, string).

///|
fn split_lines_lf(input : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  let mut prev_cr = false
  for ch in input {
    if ch == '\r' {
      prev_cr = true
    } else if ch == '\n' {
      out.push(buf.to_string())
      buf.reset()
      prev_cr = false
    } else {
      if prev_cr {
        out.push(buf.to_string())
        buf.reset()
        prev_cr = false
      }
      buf.write_char(ch)
    }
  }
  if prev_cr || buf.to_string().length() > 0 || input.length() == 0 {
    out.push(buf.to_string())
  }
  out
}

///|
fn chars_slice_to_string(chars : Array[Char], start : Int, end : Int) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < end && i < chars.length() {
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
fn count_leading_spaces(chars : Array[Char]) -> Int {
  let mut i = 0
  while i < chars.length() && chars[i] == ' ' {
    i = i + 1
  }
  i
}

///|
fn trim_spaces_tabs(s : String) -> String {
  let chars = str_to_chars(s)
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && (chars[lo] == ' ' || chars[lo] == '\t') {
    lo = lo + 1
  }
  while hi > lo && (chars[hi - 1] == ' ' || chars[hi - 1] == '\t') {
    hi = hi - 1
  }
  chars_slice_to_string(chars, lo, hi)
}

///|
fn trim_leading_ws(s : String) -> String {
  let chars = str_to_chars(s)
  let mut lo = 0
  while lo < chars.length() && (chars[lo] == ' ' || chars[lo] == '\t') {
    lo = lo + 1
  }
  chars_slice_to_string(chars, lo, chars.length())
}

///|
fn trim_trailing_ws(s : String) -> String {
  let chars = str_to_chars(s)
  let mut hi = chars.length()
  while hi > 0 && (chars[hi - 1] == ' ' || chars[hi - 1] == '\t') {
    hi = hi - 1
  }
  chars_slice_to_string(chars, 0, hi)
}

///|
fn is_blank_or_comment_line(line : String) -> Bool {
  let chars = str_to_chars(line)
  let mut i = 0
  while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
  i == chars.length() || chars[i] == '#'
}

///|
fn is_doc_start_line(line : String) -> Bool {
  let chars = str_to_chars(line)
  if chars.length() < 3 {
    return false
  }
  if chars[0] == '-' && chars[1] == '-' && chars[2] == '-' {
    if chars.length() == 3 {
      return true
    }
    let next = chars[3]
    next == ' ' || next == '\t'
  } else {
    false
  }
}

///|
fn is_doc_end_line(line : String) -> Bool {
  let chars = str_to_chars(line)
  if chars.length() < 3 {
    return false
  }
  if chars[0] == '.' && chars[1] == '.' && chars[2] == '.' {
    if chars.length() == 3 {
      return true
    }
    let next = chars[3]
    next == ' ' || next == '\t'
  } else {
    false
  }
}

///|
fn is_seq_item_prefix(chars : Array[Char], offset : Int) -> Bool {
  if offset >= chars.length() || chars[offset] != '-' {
    return false
  }
  if offset + 1 == chars.length() {
    return true
  }
  let next = chars[offset + 1]
  next == ' ' || next == '\t'
}

///| Strip trailing `# comment` outside quotes (only when `#` is preceded by whitespace or at start).
fn strip_inline_comment(s : String) -> String {
  let chars = str_to_chars(s)
  let mut in_single = false
  let mut in_double = false
  let mut i = 0
  while i < chars.length() {
    let ch = chars[i]
    if in_single {
      if ch == '\'' {
        if i + 1 < chars.length() && chars[i + 1] == '\'' {
          i = i + 2
          continue
        } else {
          in_single = false
        }
      }
    } else if in_double {
      if ch == '\\' {
        i = i + 2
        continue
      } else if ch == '"' {
        in_double = false
      }
    } else if ch == '\'' {
      in_single = true
    } else if ch == '"' {
      in_double = true
    } else if ch == '#' {
      if i == 0 || chars[i - 1] == ' ' || chars[i - 1] == '\t' {
        return trim_trailing_ws(chars_slice_to_string(chars, 0, i))
      }
    }
    i = i + 1
  }
  trim_trailing_ws(s)
}

///| Find index of block mapping `:` separator outside quotes and flow brackets.
fn find_mapping_colon(s : String) -> Int? {
  let chars = str_to_chars(s)
  let mut in_single = false
  let mut in_double = false
  let mut flow_depth = 0
  let mut i = 0
  while i < chars.length() {
    let ch = chars[i]
    if in_single {
      if ch == '\'' {
        if i + 1 < chars.length() && chars[i + 1] == '\'' {
          i = i + 2
          continue
        } else {
          in_single = false
        }
      }
    } else if in_double {
      if ch == '\\' {
        i = i + 2
        continue
      } else if ch == '"' {
        in_double = false
      }
    } else if ch == '\'' {
      in_single = true
    } else if ch == '"' {
      in_double = true
    } else if ch == '[' || ch == '{' {
      flow_depth = flow_depth + 1
    } else if ch == ']' || ch == '}' {
      if flow_depth > 0 {
        flow_depth = flow_depth - 1
      }
    } else if flow_depth == 0 && ch == '#' &&
              (i == 0 || chars[i - 1] == ' ' || chars[i - 1] == '\t') {
      return None
    } else if flow_depth == 0 && ch == ':' {
      if i + 1 == chars.length() || chars[i + 1] == ' ' || chars[i + 1] == '\t' {
        return Some(i)
      }
    }
    i = i + 1
  }
  None
}

///|
fn hex_digit_val(ch : Char) -> Int? {
  let cp = ch.to_int()
  if cp >= 48 && cp <= 57 {
    Some(cp - 48)
  } else if cp >= 97 && cp <= 102 {
    Some(cp - 87)
  } else if cp >= 65 && cp <= 70 {
    Some(cp - 55)
  } else {
    None
  }
}

///| Parse a double-quoted YAML string starting at index `start` (pointing at `"`).
/// Returns `(decoded_string, next_index)` on success.
fn parse_double_quoted_at(
  chars : Array[Char],
  start : Int,
) -> Result[(String, Int), String] {
  if start >= chars.length() || chars[start] != '"' {
    return Err("expected '\"'")
  }
  let buf = StringBuilder()
  let mut i = start + 1
  while i < chars.length() {
    let ch = chars[i]
    if ch == '"' {
      return Ok((buf.to_string(), i + 1))
    }
    if ch == '\\' {
      i = i + 1
      if i >= chars.length() {
        return Err("unterminated escape in double-quoted YAML string")
      }
      let esc = chars[i]
      match esc {
        '0' => buf.write_char('\u{00}')
        'a' => buf.write_char('\u{07}')
        'b' => buf.write_char('\u{08}')
        't' => buf.write_char('\t')
        'n' => buf.write_char('\n')
        'v' => buf.write_char('\u{0b}')
        'f' => buf.write_char('\u{0c}')
        'r' => buf.write_char('\r')
        'e' => buf.write_char('\u{1b}')
        ' ' => buf.write_char(' ')
        '"' => buf.write_char('"')
        '/' => buf.write_char('/')
        '\\' => buf.write_char('\\')
        'N' => buf.write_char('\u{85}')
        '_' => buf.write_char('\u{a0}')
        '\n' => {
          // Escaped line break: skip following leading spaces/tabs
          while i + 1 < chars.length() &&
                (chars[i + 1] == ' ' || chars[i + 1] == '\t') {
            i = i + 1
          }
        }
        'x' | 'u' | 'U' => {
          let count = if esc == 'x' { 2 } else if esc == 'u' { 4 } else { 8 }
          if i + count >= chars.length() {
            return Err("incomplete hex escape in double-quoted YAML string")
          }
          let mut code = 0
          for k = 1; k <= count; k = k + 1 {
            match hex_digit_val(chars[i + k]) {
              Some(v) => code = code * 16 + v
              None => return Err("invalid hex digit in YAML string escape")
            }
          }
          i = i + count
          match code.to_char() {
            Some(c) => buf.write_char(c)
            None => return Err("invalid Unicode code point in YAML escape")
          }
        }
        other => buf.write_char(other)
      }
      i = i + 1
    } else if ch == '\n' {
      // Fold unescaped newline in multiline double-quoted string
      let mut blank_lines = 0
      i = i + 1
      while i < chars.length() {
        while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
          i = i + 1
        }
        if i < chars.length() && chars[i] == '\n' {
          blank_lines = blank_lines + 1
          i = i + 1
        } else {
          break
        }
      }
      if blank_lines == 0 {
        buf.write_char(' ')
      } else {
        for _k = 0; _k < blank_lines; _k = _k + 1 {
          buf.write_char('\n')
        }
      }
    } else {
      buf.write_char(ch)
      i = i + 1
    }
  }
  Err("unterminated double-quoted YAML string")
}

///| Parse a single-quoted YAML string starting at `start` (pointing at `'`).
fn parse_single_quoted_at(
  chars : Array[Char],
  start : Int,
) -> Result[(String, Int), String] {
  if start >= chars.length() || chars[start] != '\'' {
    return Err("expected \"'\"")
  }
  let buf = StringBuilder()
  let mut i = start + 1
  while i < chars.length() {
    let ch = chars[i]
    if ch == '\'' {
      if i + 1 < chars.length() && chars[i + 1] == '\'' {
        buf.write_char('\'')
        i = i + 2
      } else {
        return Ok((buf.to_string(), i + 1))
      }
    } else if ch == '\n' {
      let mut blank_lines = 0
      i = i + 1
      while i < chars.length() {
        while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
          i = i + 1
        }
        if i < chars.length() && chars[i] == '\n' {
          blank_lines = blank_lines + 1
          i = i + 1
        } else {
          break
        }
      }
      if blank_lines == 0 {
        buf.write_char(' ')
      } else {
        for _k = 0; _k < blank_lines; _k = _k + 1 {
          buf.write_char('\n')
        }
      }
    } else {
      buf.write_char(ch)
      i = i + 1
    }
  }
  Err("unterminated single-quoted YAML string")
}

///|
fn is_yaml_int_base10(s : String) -> Bool {
  let chars = str_to_chars(s)
  if chars.length() == 0 {
    return false
  }
  let mut i = 0
  if chars[0] == '+' || chars[0] == '-' {
    i = 1
  }
  if i >= chars.length() {
    return false
  }
  while i < chars.length() {
    if !is_ascii_digit(chars[i]) {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn is_yaml_hex_int(s : String) -> Bool {
  let chars = str_to_chars(s)
  if chars.length() < 3 || chars[0] != '0' || chars[1] != 'x' {
    return false
  }
  for i = 2; i < chars.length(); i = i + 1 {
    match hex_digit_val(chars[i]) {
      None => return false
      Some(_) => ()
    }
  }
  true
}

///|
fn is_yaml_oct_int(s : String) -> Bool {
  let chars = str_to_chars(s)
  if chars.length() < 3 || chars[0] != '0' || chars[1] != 'o' {
    return false
  }
  for i = 2; i < chars.length(); i = i + 1 {
    let cp = chars[i].to_int()
    if cp < 48 || cp > 55 {
      return false
    }
  }
  true
}

///| Strict YAML 1.2 Core Schema float syntax (rejects multi-dot versions like `1.0.0`).
fn is_yaml_float(s : String) -> Bool {
  let chars = str_to_chars(s)
  let n = chars.length()
  if n == 0 {
    return false
  }
  let mut i = 0
  if chars[0] == '+' || chars[0] == '-' {
    i = 1
  }
  if i >= n {
    return false
  }
  let mut has_digits_before = false
  while i < n && is_ascii_digit(chars[i]) {
    has_digits_before = true
    i = i + 1
  }
  let mut has_dot = false
  let mut has_digits_after = false
  if i < n && chars[i] == '.' {
    has_dot = true
    i = i + 1
    while i < n && is_ascii_digit(chars[i]) {
      has_digits_after = true
      i = i + 1
    }
  }
  if !has_digits_before && !has_digits_after {
    return false
  }
  let mut has_exp = false
  if i < n && (chars[i] == 'e' || chars[i] == 'E') {
    has_exp = true
    i = i + 1
    if i < n && (chars[i] == '+' || chars[i] == '-') {
      i = i + 1
    }
    let mut exp_digits = false
    while i < n && is_ascii_digit(chars[i]) {
      exp_digits = true
      i = i + 1
    }
    if !exp_digits {
      return false
    }
  }
  // Must have consumed entire string AND contain a dot or exponent (else it's an integer)
  i == n && (has_dot || has_exp)
}

///| Resolve a plain (unquoted) YAML 1.2 scalar into a typed `Json` value.
fn resolve_plain_scalar(raw : String) -> Json {
  if raw == "" || raw == "null" || raw == "Null" || raw == "NULL" || raw == "~" {
    return Json::null()
  }
  if raw == "true" || raw == "True" || raw == "TRUE" {
    return Json::boolean(true)
  }
  if raw == "false" || raw == "False" || raw == "FALSE" {
    return Json::boolean(false)
  }
  if is_yaml_int_base10(raw) {
    let parsed_i64 : Int64? = Some(@string.parse_int64(raw)) catch { _ => None }
    match parsed_i64 {
      Some(v) => return Json::number(v.to_double(), repr=raw)
      None => {
        let parsed_f : Double? = Some(@string.parse_double(raw)) catch {
          _ => None
        }
        match parsed_f {
          Some(d) => return Json::number(d, repr=raw)
          None => ()
        }
      }
    }
  }
  if is_yaml_hex_int(raw) {
    let chars = str_to_chars(raw)
    let hex_part = chars_slice_to_string(chars, 2, chars.length())
    let parsed : Int64? = Some(@string.parse_int64(hex_part, radix=16)) catch {
      _ => None
    }
    match parsed {
      Some(v) => return Json::number(v.to_double(), repr=v.to_string())
      None => ()
    }
  }
  if is_yaml_oct_int(raw) {
    let chars = str_to_chars(raw)
    let oct_part = chars_slice_to_string(chars, 2, chars.length())
    let parsed : Int64? = Some(@string.parse_int64(oct_part, radix=8)) catch {
      _ => None
    }
    match parsed {
      Some(v) => return Json::number(v.to_double(), repr=v.to_string())
      None => ()
    }
  }
  if is_yaml_float(raw) {
    let parsed : Double? = Some(@string.parse_double(raw)) catch { _ => None }
    match parsed {
      Some(d) => return Json::number(d, repr=raw)
      None => ()
    }
  }
  Json::string(raw)
}

///| Flow parser for `[...]` and `{...}` YAML flow collections.
priv struct FlowParser {
  chars : Array[Char]
  mut pos : Int
}

///|
fn FlowParser::skip_ws_and_comments(self : FlowParser) -> Unit {
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      self.pos = self.pos + 1
    } else if ch == '#' {
      while self.pos < self.chars.length() && self.chars[self.pos] != '\n' {
        self.pos = self.pos + 1
      }
    } else {
      break
    }
  }
}

///|
fn FlowParser::parse_flow_value(self : FlowParser) -> Result[Json, String] {
  self.skip_ws_and_comments()
  if self.pos >= self.chars.length() {
    return Err("unexpected end of flow YAML value")
  }
  match self.chars[self.pos] {
    '[' => self.parse_flow_seq()
    '{' => self.parse_flow_map()
    '"' =>
      match parse_double_quoted_at(self.chars, self.pos) {
        Ok((s, next_pos)) => {
          self.pos = next_pos
          Ok(Json::string(s))
        }
        Err(e) => Err(e)
      }
    '\'' =>
      match parse_single_quoted_at(self.chars, self.pos) {
        Ok((s, next_pos)) => {
          self.pos = next_pos
          Ok(Json::string(s))
        }
        Err(e) => Err(e)
      }
    _ => {
      let start = self.pos
      while self.pos < self.chars.length() {
        let ch = self.chars[self.pos]
        if ch == ',' || ch == ']' || ch == '}' || ch == '\n' {
          break
        }
        if ch == '#' && self.pos > start &&
           (self.chars[self.pos - 1] == ' ' || self.chars[self.pos - 1] == '\t') {
          break
        }
        self.pos = self.pos + 1
      }
      let raw = trim_spaces_tabs(chars_slice_to_string(self.chars, start, self.pos))
      Ok(resolve_plain_scalar(raw))
    }
  }
}

///|
fn FlowParser::parse_flow_seq(self : FlowParser) -> Result[Json, String] {
  if self.pos >= self.chars.length() || self.chars[self.pos] != '[' {
    return Err("expected '['")
  }
  self.pos = self.pos + 1
  let items : Array[Json] = []
  self.skip_ws_and_comments()
  if self.pos < self.chars.length() && self.chars[self.pos] == ']' {
    self.pos = self.pos + 1
    return Ok(Json::array(items))
  }
  while self.pos < self.chars.length() {
    self.skip_ws_and_comments()
    if self.pos < self.chars.length() && self.chars[self.pos] == ']' {
      self.pos = self.pos + 1
      return Ok(Json::array(items))
    }
    match self.parse_flow_value() {
      Ok(v) => items.push(v)
      Err(e) => return Err(e)
    }
    self.skip_ws_and_comments()
    if self.pos >= self.chars.length() {
      return Err("unterminated flow sequence '['")
    }
    if self.chars[self.pos] == ',' {
      self.pos = self.pos + 1
      continue
    } else if self.chars[self.pos] == ']' {
      self.pos = self.pos + 1
      return Ok(Json::array(items))
    } else {
      return Err("expected ',' or ']' in YAML flow sequence")
    }
  }
  Err("unterminated flow sequence '['")
}

///|
fn FlowParser::parse_flow_key(self : FlowParser) -> Result[String, String] {
  self.skip_ws_and_comments()
  if self.pos >= self.chars.length() {
    return Err("unexpected end of flow mapping key")
  }
  match self.chars[self.pos] {
    '"' =>
      match parse_double_quoted_at(self.chars, self.pos) {
        Ok((s, next_pos)) => {
          self.pos = next_pos
          Ok(s)
        }
        Err(e) => Err(e)
      }
    '\'' =>
      match parse_single_quoted_at(self.chars, self.pos) {
        Ok((s, next_pos)) => {
          self.pos = next_pos
          Ok(s)
        }
        Err(e) => Err(e)
      }
    _ => {
      let start = self.pos
      while self.pos < self.chars.length() {
        let ch = self.chars[self.pos]
        if ch == ':' {
          if self.pos + 1 >= self.chars.length() ||
             self.chars[self.pos + 1] == ' ' ||
             self.chars[self.pos + 1] == '\t' ||
             self.chars[self.pos + 1] == ',' ||
             self.chars[self.pos + 1] == '}' ||
             self.chars[self.pos + 1] == '\n' {
            break
          }
        }
        if ch == ',' || ch == '}' || ch == '\n' {
          break
        }
        self.pos = self.pos + 1
      }
      Ok(trim_spaces_tabs(chars_slice_to_string(self.chars, start, self.pos)))
    }
  }
}

///|
fn FlowParser::parse_flow_map(self : FlowParser) -> Result[Json, String] {
  if self.pos >= self.chars.length() || self.chars[self.pos] != '{' {
    return Err("expected '{'")
  }
  self.pos = self.pos + 1
  let map : Map[String, Json] = Map([])
  self.skip_ws_and_comments()
  if self.pos < self.chars.length() && self.chars[self.pos] == '}' {
    self.pos = self.pos + 1
    return Ok(Json::object(map))
  }
  while self.pos < self.chars.length() {
    self.skip_ws_and_comments()
    if self.pos < self.chars.length() && self.chars[self.pos] == '}' {
      self.pos = self.pos + 1
      return Ok(Json::object(map))
    }
    let key = match self.parse_flow_key() {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    self.skip_ws_and_comments()
    let val = if self.pos < self.chars.length() && self.chars[self.pos] == ':' {
      self.pos = self.pos + 1
      self.skip_ws_and_comments()
      if self.pos < self.chars.length() &&
         (self.chars[self.pos] == ',' || self.chars[self.pos] == '}') {
        Json::null()
      } else {
        match self.parse_flow_value() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      }
    } else {
      Json::null()
    }
    map[key] = val
    self.skip_ws_and_comments()
    if self.pos >= self.chars.length() {
      return Err("unterminated flow mapping '{'")
    }
    if self.chars[self.pos] == ',' {
      self.pos = self.pos + 1
      continue
    } else if self.chars[self.pos] == '}' {
      self.pos = self.pos + 1
      return Ok(Json::object(map))
    } else {
      return Err("expected ',' or '}' in YAML flow mapping")
    }
  }
  Err("unterminated flow mapping '{'")
}

///|
fn parse_key_string(raw_key : String) -> Result[String, String] {
  let trimmed = trim_spaces_tabs(raw_key)
  let chars = str_to_chars(trimmed)
  if chars.length() == 0 {
    return Ok("")
  }
  if chars[0] == '"' {
    match parse_double_quoted_at(chars, 0) {
      Ok((s, end_pos)) =>
        if end_pos == chars.length() {
          Ok(s)
        } else {
          Err("trailing characters after double-quoted YAML key")
        }
      Err(e) => Err(e)
    }
  } else if chars[0] == '\'' {
    match parse_single_quoted_at(chars, 0) {
      Ok((s, end_pos)) =>
        if end_pos == chars.length() {
          Ok(s)
        } else {
          Err("trailing characters after single-quoted YAML key")
        }
      Err(e) => Err(e)
    }
  } else {
    Ok(trimmed)
  }
}

///|
priv struct YamlParser {
  lines : Array[String]
  mut idx : Int
}

///|
fn YamlParser::skip_blank_and_comments(self : YamlParser) -> Unit {
  while self.idx < self.lines.length() {
    let line = self.lines[self.idx]
    if is_blank_or_comment_line(line) {
      self.idx = self.idx + 1
    } else {
      break
    }
  }
}

///|
fn YamlParser::peek_next_content_line(self : YamlParser) -> Int? {
  let mut j = self.idx
  while j < self.lines.length() {
    if is_doc_end_line(self.lines[j]) {
      return None
    }
    if !is_blank_or_comment_line(self.lines[j]) {
      return Some(j)
    }
    j = j + 1
  }
  None
}

///| Parse a block scalar (`|`, `>`, `|-`, `|+`, `>-`, `>+`, optional indent digit).
fn YamlParser::parse_block_scalar(
  self : YamlParser,
  header : String,
  parent_indent : Int,
) -> Result[Json, String] {
  let clean_header = strip_inline_comment(header)
  let hchars = str_to_chars(clean_header)
  if hchars.length() == 0 {
    return Err("empty block scalar header")
  }
  let folded = hchars[0] == '>'
  let mut chomp = 0 // 0 = clip, -1 = strip, 1 = keep
  let mut explicit_indent = 0
  for i = 1; i < hchars.length(); i = i + 1 {
    let c = hchars[i]
    if c == '-' {
      chomp = -1
    } else if c == '+' {
      chomp = 1
    } else if c >= '1' && c <= '9' {
      explicit_indent = c.to_int() - 48
    } else if c == ' ' || c == '\t' {
      ()
    } else {
      return Err("invalid block scalar header: " + clean_header)
    }
  }
  // Determine block indentation
  let mut block_indent = if explicit_indent > 0 {
    parent_indent + explicit_indent
  } else {
    -1
  }
  let raw_lines : Array[String] = []
  let mut trailing_empty = 0
  while self.idx < self.lines.length() {
    let line = self.lines[self.idx]
    if is_doc_end_line(line) || is_doc_start_line(line) {
      break
    }
    let lchars = str_to_chars(line)
    let ind = count_leading_spaces(lchars)
    let is_empty = ind == lchars.length()
    if is_empty {
      if block_indent >= 0 && lchars.length() > block_indent {
        raw_lines.push(chars_slice_to_string(lchars, block_indent, lchars.length()))
        trailing_empty = 0
      } else {
        raw_lines.push("")
        trailing_empty = trailing_empty + 1
      }
      self.idx = self.idx + 1
      continue
    }
    if block_indent < 0 {
      if ind <= parent_indent {
        break
      }
      block_indent = ind
    }
    if ind < block_indent {
      break
    }
    raw_lines.push(chars_slice_to_string(lchars, block_indent, lchars.length()))
    trailing_empty = 0
    self.idx = self.idx + 1
  }

  // Trim trailing empty lines according to chomp mode
  let content_len = raw_lines.length() - trailing_empty
  let buf = StringBuilder()
  if !folded {
    for i = 0; i < content_len; i = i + 1 {
      if i > 0 {
        buf.write_char('\n')
      }
      buf.write_string(raw_lines[i])
    }
  } else {
    let mut prev_was_more_indented = false
    let mut i = 0
    while i < content_len {
      let cur = raw_lines[i]
      if cur == "" {
        buf.write_char('\n')
        i = i + 1
        continue
      }
      let cur_more = cur.has_prefix(" ") || cur.has_prefix("\t")
      if i > 0 {
        let prev = raw_lines[i - 1]
        if prev == "" {
          // Empty line already emitted a newline
          ()
        } else if prev_was_more_indented || cur_more {
          buf.write_char('\n')
        } else {
          buf.write_char(' ')
        }
      }
      buf.write_string(cur)
      prev_was_more_indented = cur_more
      i = i + 1
    }
  }
  if content_len > 0 {
    if chomp == 0 {
      buf.write_char('\n')
    } else if chomp == 1 {
      buf.write_char('\n')
      for _k = 0; _k < trailing_empty; _k = _k + 1 {
        buf.write_char('\n')
      }
    }
  } else if chomp == 1 {
    for _k = 0; _k < trailing_empty; _k = _k + 1 {
      buf.write_char('\n')
    }
  }
  Ok(Json::string(buf.to_string()))
}

///| Collect a flow collection starting with `[` or `{` across as many lines as needed.
fn YamlParser::parse_flow_from_inline(
  self : YamlParser,
  first_line_rest : String,
) -> Result[Json, String] {
  let buf = StringBuilder()
  buf.write_string(first_line_rest)
  let mut depth = 0
  let mut in_single = false
  let mut in_double = false
  let scan = fn(s : String) -> Unit {
    let chars = str_to_chars(s)
    let mut i = 0
    while i < chars.length() {
      let ch = chars[i]
      if in_single {
        if ch == '\'' {
          if i + 1 < chars.length() && chars[i + 1] == '\'' {
            i = i + 2
            continue
          }
          in_single = false
        }
      } else if in_double {
        if ch == '\\' {
          i = i + 2
          continue
        }
        if ch == '"' {
          in_double = false
        }
      } else if ch == '\'' {
        in_single = true
      } else if ch == '"' {
        in_double = true
      } else if ch == '#' && (i == 0 || chars[i - 1] == ' ' || chars[i - 1] == '\t') {
        break
      } else if ch == '[' || ch == '{' {
        depth = depth + 1
      } else if ch == ']' || ch == '}' {
        depth = depth - 1
      }
      i = i + 1
    }
  }
  scan(first_line_rest)
  while depth > 0 && self.idx < self.lines.length() {
    let next_line = self.lines[self.idx]
    self.idx = self.idx + 1
    buf.write_char('\n')
    buf.write_string(next_line)
    scan(next_line)
  }
  let fp : FlowParser = { chars: str_to_chars(buf.to_string()), pos: 0 }
  let val = match fp.parse_flow_value() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  fp.skip_ws_and_comments()
  if fp.pos != fp.chars.length() {
    return Err("unexpected trailing characters after YAML flow collection")
  }
  Ok(val)
}

///| Parse a single- or double-quoted scalar starting on current line, joining continuation lines if unclosed.
fn YamlParser::parse_quoted_from_inline(
  self : YamlParser,
  first_line_rest : String,
  quote : Char,
) -> Result[Json, String] {
  let buf = StringBuilder()
  buf.write_string(first_line_rest)
  while true {
    let chars = str_to_chars(buf.to_string())
    let res = if quote == '"' {
      parse_double_quoted_at(chars, 0)
    } else {
      parse_single_quoted_at(chars, 0)
    }
    match res {
      Ok((s, end_pos)) => {
        // Verify trailing portion is only whitespace or comment
        let tail = chars_slice_to_string(chars, end_pos, chars.length())
        let cleaned = strip_inline_comment(tail)
        if trim_spaces_tabs(cleaned).length() > 0 {
          return Err("unexpected trailing content after quoted YAML string")
        }
        return Ok(Json::string(s))
      }
      Err(e) => {
        if self.idx >= self.lines.length() {
          return Err(e)
        }
        let next_line = self.lines[self.idx]
        self.idx = self.idx + 1
        buf.write_char('\n')
        buf.write_string(next_line)
      }
    }
  }
  Err("unterminated quoted YAML string")
}

///| Parse a plain scalar value starting with `first_line_rest`, folding any indented continuation lines.
fn YamlParser::parse_plain_multiline(
  self : YamlParser,
  first_line_rest : String,
  parent_indent : Int,
) -> Json {
  let first = strip_inline_comment(first_line_rest)
  let buf = StringBuilder()
  buf.write_string(first)
  let mut multiline = false
  while self.idx < self.lines.length() {
    // Count blank lines ahead before the next non-blank line
    let mut look = self.idx
    let mut blank_count = 0
    while look < self.lines.length() {
      let l = self.lines[look]
      let lchars = str_to_chars(l)
      let ind = count_leading_spaces(lchars)
      if ind == lchars.length() {
        blank_count = blank_count + 1
        look = look + 1
      } else if lchars[ind] == '#' {
        // A comment ends plain scalar continuation in YAML 1.2
        return if multiline {
          Json::string(buf.to_string())
        } else {
          resolve_plain_scalar(first)
        }
      } else {
        break
      }
    }
    if look >= self.lines.length() {
      break
    }
    let next_line = self.lines[look]
    if is_doc_start_line(next_line) || is_doc_end_line(next_line) {
      break
    }
    let nchars = str_to_chars(next_line)
    let nind = count_leading_spaces(nchars)
    if nind <= parent_indent {
      break
    }
    // Continuation line of multiline plain scalar
    multiline = true
    if blank_count == 0 {
      buf.write_char(' ')
    } else {
      for _k = 0; _k < blank_count; _k = _k + 1 {
        buf.write_char('\n')
      }
    }
    let cont = strip_inline_comment(
      chars_slice_to_string(nchars, nind, nchars.length()),
    )
    buf.write_string(cont)
    self.idx = look + 1
  }
  if multiline {
    Json::string(buf.to_string())
  } else {
    resolve_plain_scalar(first)
  }
}

///|
fn is_block_scalar_header(s : String) -> Bool {
  let cleaned = strip_inline_comment(s)
  let chars = str_to_chars(cleaned)
  if chars.length() == 0 {
    return false
  }
  if chars[0] != '|' && chars[0] != '>' {
    return false
  }
  for i = 1; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if c != '-' && c != '+' && !(c >= '1' && c <= '9') && c != ' ' && c != '\t' {
      return false
    }
  }
  true
}

///| Parse an inline value string (after `key:` or `- `), where `self.idx` already points to the NEXT line.
fn YamlParser::parse_inline_value(
  self : YamlParser,
  rest : String,
  parent_indent : Int,
) -> Result[Json, String] {
  let trimmed = trim_leading_ws(rest)
  if trimmed.length() == 0 || trimmed.has_prefix("#") {
    return Ok(Json::null())
  }
  if is_block_scalar_header(trimmed) {
    return self.parse_block_scalar(trimmed, parent_indent)
  }
  if trimmed.has_prefix("[") || trimmed.has_prefix("{") {
    return self.parse_flow_from_inline(trimmed)
  }
  if trimmed.has_prefix("\"") {
    return self.parse_quoted_from_inline(trimmed, '"')
  }
  if trimmed.has_prefix("'") {
    return self.parse_quoted_from_inline(trimmed, '\'')
  }
  Ok(self.parse_plain_multiline(trimmed, parent_indent))
}

///|
fn YamlParser::parse_mapping_value(
  self : YamlParser,
  raw_val : String,
  map_indent : Int,
) -> Result[Json, String] {
  let trimmed = trim_leading_ws(raw_val)
  if trimmed.length() == 0 || trimmed.has_prefix("#") {
    match self.peek_next_content_line() {
      None => Ok(Json::null())
      Some(next_idx) => {
        let next_line = self.lines[next_idx]
        let nchars = str_to_chars(next_line)
        let nind = count_leading_spaces(nchars)
        if nind > map_indent {
          self.idx = next_idx
          self.parse_block(nind)
        } else if nind == map_indent && is_seq_item_prefix(nchars, nind) {
          // Same-indent block sequence under a mapping key (YAML 1.2 / PyYAML style)
          self.idx = next_idx
          self.parse_sequence(map_indent)
        } else {
          Ok(Json::null())
        }
      }
    }
  } else {
    self.parse_inline_value(trimmed, map_indent)
  }
}

///|
fn YamlParser::parse_mapping_entries(
  self : YamlParser,
  map : Map[String, Json],
  map_indent : Int,
) -> Result[Json, String] {
  while true {
    self.skip_blank_and_comments()
    if self.idx >= self.lines.length() {
      break
    }
    let line = self.lines[self.idx]
    if is_doc_end_line(line) || is_doc_start_line(line) {
      break
    }
    let lchars = str_to_chars(line)
    let ind = count_leading_spaces(lchars)
    if ind < map_indent {
      break
    }
    if ind > map_indent {
      return Err(
        "unexpected indentation in YAML mapping at line " +
        (self.idx + 1).to_string(),
      )
    }
    if is_seq_item_prefix(lchars, ind) {
      break
    }
    let content = chars_slice_to_string(lchars, ind, lchars.length())
    match find_mapping_colon(content) {
      None =>
        return Err(
          "expected 'key: value' in YAML mapping at line " +
          (self.idx + 1).to_string(),
        )
      Some(colon_idx) => {
        let cchars = str_to_chars(content)
        let raw_key = chars_slice_to_string(cchars, 0, colon_idx)
        let raw_val = chars_slice_to_string(cchars, colon_idx + 1, cchars.length())
        let key = match parse_key_string(raw_key) {
          Ok(k) => k
          Err(e) => return Err(e)
        }
        self.idx = self.idx + 1
        let val = match self.parse_mapping_value(raw_val, map_indent) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        map[key] = val
      }
    }
  }
  Ok(Json::object(map))
}

///|
fn YamlParser::parse_sequence_item_inline(
  self : YamlParser,
  rest : String,
  item_col : Int,
  seq_indent : Int,
) -> Result[Json, String] {
  let rchars = str_to_chars(rest)
  if is_seq_item_prefix(rchars, 0) {
    // Nested inline sequence: `- - item`
    let inner_items : Array[Json] = []
    let after = chars_slice_to_string(rchars, 1, rchars.length())
    let achars = str_to_chars(after)
    let sp = count_leading_spaces(achars)
    let inner_rest = chars_slice_to_string(achars, sp, achars.length())
    let inner_col = item_col + 1 + sp
    let first_item = if inner_rest.length() == 0 || inner_rest.has_prefix("#") {
      match self.peek_next_content_line() {
        Some(ni) => {
          let nchars = str_to_chars(self.lines[ni])
          let nind = count_leading_spaces(nchars)
          if nind > item_col {
            self.idx = ni
            match self.parse_block(nind) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
          } else {
            Json::null()
          }
        }
        None => Json::null()
      }
    } else {
      match self.parse_sequence_item_inline(inner_rest, inner_col, item_col) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
    inner_items.push(first_item)
    // Parse remaining items at `item_col`
    match self.parse_sequence_tail(inner_items, item_col) {
      Ok(arr) => Ok(arr)
      Err(e) => Err(e)
    }
  } else {
    match find_mapping_colon(rest) {
      Some(colon_idx) => {
        let map : Map[String, Json] = Map([])
        let raw_key = chars_slice_to_string(rchars, 0, colon_idx)
        let raw_val = chars_slice_to_string(rchars, colon_idx + 1, rchars.length())
        let key = match parse_key_string(raw_key) {
          Ok(k) => k
          Err(e) => return Err(e)
        }
        let val = match self.parse_mapping_value(raw_val, item_col) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        map[key] = val
        self.parse_mapping_entries(map, item_col)
      }
      None => self.parse_inline_value(rest, seq_indent)
    }
  }
}

///|
fn YamlParser::parse_sequence_tail(
  self : YamlParser,
  items : Array[Json],
  seq_indent : Int,
) -> Result[Json, String] {
  while true {
    self.skip_blank_and_comments()
    if self.idx >= self.lines.length() {
      break
    }
    let line = self.lines[self.idx]
    if is_doc_end_line(line) || is_doc_start_line(line) {
      break
    }
    let lchars = str_to_chars(line)
    let ind = count_leading_spaces(lchars)
    if ind < seq_indent {
      break
    }
    if ind > seq_indent {
      return Err(
        "unexpected indentation in YAML sequence at line " +
        (self.idx + 1).to_string(),
      )
    }
    if !is_seq_item_prefix(lchars, ind) {
      break
    }
    let after = chars_slice_to_string(lchars, ind + 1, lchars.length())
    let achars = str_to_chars(after)
    let sp = count_leading_spaces(achars)
    let rest = chars_slice_to_string(achars, sp, achars.length())
    let item_col = ind + 1 + sp
    self.idx = self.idx + 1
    let item = if rest.length() == 0 || rest.has_prefix("#") {
      match self.peek_next_content_line() {
        Some(ni) => {
          let nchars = str_to_chars(self.lines[ni])
          let nind = count_leading_spaces(nchars)
          if nind > seq_indent {
            self.idx = ni
            match self.parse_block(nind) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
          } else {
            Json::null()
          }
        }
        None => Json::null()
      }
    } else {
      match self.parse_sequence_item_inline(rest, item_col, seq_indent) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
    items.push(item)
  }
  Ok(Json::array(items))
}

///|
fn YamlParser::parse_sequence(
  self : YamlParser,
  seq_indent : Int,
) -> Result[Json, String] {
  let items : Array[Json] = []
  self.parse_sequence_tail(items, seq_indent)
}

///|
fn YamlParser::parse_block(
  self : YamlParser,
  min_indent : Int,
) -> Result[Json, String] {
  self.skip_blank_and_comments()
  if self.idx >= self.lines.length() {
    return Ok(Json::null())
  }
  let line = self.lines[self.idx]
  if is_doc_end_line(line) {
    return Ok(Json::null())
  }
  let lchars = str_to_chars(line)
  let ind = count_leading_spaces(lchars)
  if ind < min_indent {
    return Ok(Json::null())
  }
  if is_seq_item_prefix(lchars, ind) {
    return self.parse_sequence(ind)
  }
  let content = chars_slice_to_string(lchars, ind, lchars.length())
  match find_mapping_colon(content) {
    Some(_) => {
      let map : Map[String, Json] = Map([])
      self.parse_mapping_entries(map, ind)
    }
    None => {
      self.idx = self.idx + 1
      self.parse_inline_value(content, ind)
    }
  }
}

///| Parse a YAML 1.2 document string into `Json`.
pub fn parse_yaml(input : String) -> Result[Json, String] {
  let lines = split_lines_lf(input)
  let parser : YamlParser = { lines, idx: 0 }
  parser.skip_blank_and_comments()
  if parser.idx < parser.lines.length() && is_doc_start_line(parser.lines[parser.idx]) {
    let line = parser.lines[parser.idx]
    let lchars = str_to_chars(line)
    let rest = trim_spaces_tabs(chars_slice_to_string(lchars, 3, lchars.length()))
    parser.idx = parser.idx + 1
    if rest.length() > 0 && !rest.has_prefix("#") {
      return parser.parse_inline_value(rest, 0)
    }
  }
  parser.parse_block(0)
}

///| Decide whether a YAML string scalar requires quoting to preserve exact string identity.
fn yaml_string_needs_quotes(s : String) -> Bool {
  if s.length() == 0 {
    return true
  }
  let chars = str_to_chars(s)
  let first = chars[0]
  let last = chars[chars.length() - 1]
  if first == ' ' || first == '\t' || last == ' ' || last == '\t' || last == ':' {
    return true
  }
  // YAML indicator characters at start of plain scalar
  match first {
    '-' | '?' | ':' | ',' | '[' | ']' | '{' | '}' | '#' | '&' | '*' | '!' |
    '|' | '>' | '\'' | '"' | '%' | '@' | '`' => return true
    _ => ()
  }
  // Strings that would parse as null, bool, or number in YAML 1.1/1.2
  let lower = s.to_lower()
  if lower == "null" || lower == "~" || lower == "true" || lower == "false" ||
     lower == "yes" || lower == "no" || lower == "on" || lower == "off" ||
     lower == ".inf" || lower == "-.inf" || lower == "+.inf" || lower == ".nan" {
    return true
  }
  if is_yaml_int_base10(s) || is_yaml_hex_int(s) || is_yaml_oct_int(s) || is_yaml_float(s) {
    return true
  }
  for i = 0; i < chars.length(); i = i + 1 {
    let ch = chars[i]
    let cp = ch.to_int()
    if cp < 32 || cp == 127 || ch == '\n' || ch == '\r' || ch == '\t' {
      return true
    }
    if ch == ':' && i + 1 < chars.length() && (chars[i + 1] == ' ' || chars[i + 1] == '\t') {
      return true
    }
    if ch == '#' && i > 0 && (chars[i - 1] == ' ' || chars[i - 1] == '\t') {
      return true
    }
  }
  false
}

///|
fn yaml_double_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      '\u{00}' => buf.write_string("\\0")
      _ => {
        let cp = ch.to_int()
        if cp < 32 || cp == 127 {
          buf.write_string("\\x")
          let hi = (cp / 16) & 15
          let lo = cp & 15
          let hex = "0123456789abcdef"
          let hchars = str_to_chars(hex)
          buf.write_char(hchars[hi])
          buf.write_char(hchars[lo])
        } else {
          buf.write_char(ch)
        }
      }
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
fn format_yaml_scalar(s : String) -> String {
  if yaml_string_needs_quotes(s) {
    yaml_double_quote(s)
  } else {
    s
  }
}

///|
fn format_yaml_key(s : String) -> String {
  if yaml_string_needs_quotes(s) ||
     s.contains("[") ||
     s.contains("]") ||
     s.contains("{") ||
     s.contains("}") {
    yaml_double_quote(s)
  } else {
    s
  }
}

///|
fn format_yaml_number(n : Double, repr : String?) -> String {
  match repr {
    Some(r) => r
    None =>
      if !n.is_nan() && !n.is_inf() && @double.floor(n) == n &&
         n >= -9007199254740991.0 && n <= 9007199254740991.0 {
        n.to_int64().to_string()
      } else {
        n.to_string()
      }
  }
}

///|
fn write_indent(buf : StringBuilder, n : Int) -> Unit {
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char(' ')
  }
}

///|
fn is_inline_yaml_value(v : Json) -> Bool {
  match v {
    Null | True | False | Number(_, ..) | String(_) => true
    Array(arr) => arr.length() == 0
    Object(map) => map.length() == 0
  }
}

///|
fn format_inline_yaml(v : Json) -> String {
  match v {
    Null => "null"
    True => "true"
    False => "false"
    Number(n, repr~) => format_yaml_number(n, repr)
    String(s) => format_yaml_scalar(s)
    Array(_) => "[]"
    Object(_) => "{}"
  }
}

///|
fn write_yaml_value(buf : StringBuilder, v : Json, indent : Int) -> Unit {
  match v {
    Null | True | False | Number(_, ..) | String(_) => {
      write_indent(buf, indent)
      buf.write_string(format_inline_yaml(v))
      buf.write_char('\n')
    }
    Array(arr) =>
      if arr.length() == 0 {
        write_indent(buf, indent)
        buf.write_string("[]\n")
      } else {
        for item in arr {
          if is_inline_yaml_value(item) {
            write_indent(buf, indent)
            buf.write_string("- ")
            buf.write_string(format_inline_yaml(item))
            buf.write_char('\n')
          } else {
            match item {
              Object(map) => {
                let mut first = true
                for k, mv in map {
                  if first {
                    write_indent(buf, indent)
                    buf.write_string("- ")
                    first = false
                  } else {
                    write_indent(buf, indent + 2)
                  }
                  buf.write_string(format_yaml_key(k))
                  if is_inline_yaml_value(mv) {
                    buf.write_string(": ")
                    buf.write_string(format_inline_yaml(mv))
                    buf.write_char('\n')
                  } else {
                    buf.write_string(":\n")
                    match mv {
                      Array(_) => write_yaml_value(buf, mv, indent + 2)
                      _ => write_yaml_value(buf, mv, indent + 4)
                    }
                  }
                }
              }
              Array(_) => {
                write_indent(buf, indent)
                buf.write_string("-\n")
                write_yaml_value(buf, item, indent + 2)
              }
              _ => ()
            }
          }
        }
      }
    Object(map) =>
      if map.length() == 0 {
        write_indent(buf, indent)
        buf.write_string("{}\n")
      } else {
        for k, mv in map {
          write_indent(buf, indent)
          buf.write_string(format_yaml_key(k))
          if is_inline_yaml_value(mv) {
            buf.write_string(": ")
            buf.write_string(format_inline_yaml(mv))
            buf.write_char('\n')
          } else {
            buf.write_string(":\n")
            match mv {
              Array(_) => write_yaml_value(buf, mv, indent)
              _ => write_yaml_value(buf, mv, indent + 2)
            }
          }
        }
      }
  }
}

///| Serialize a `Json` value into canonical YAML 1.2 block format.
pub fn json_to_yaml(value : Json) -> String {
  let buf = StringBuilder()
  write_yaml_value(buf, value, 0)
  buf.to_string()
}
