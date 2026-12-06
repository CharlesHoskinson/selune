///| Lightweight, strict RFC 8259 pure-MoonBit JSON DOM parser shared across
/// V032 Warden gates (`WD-MANIFEST-001`, `WD-QUINT-001`, `WD-BENCH-001`,
/// `WD-KG-001`, `WD-BOUNDARY-001`, `WD-SCQA-001`).

///|
priv enum WJson {
  JNull
  JBool(Bool)
  JNum(String)
  JStr(String)
  JArr(Array[WJson])
  JObj(Array[(String, WJson)])
}

///|
priv struct WJsonParser {
  raw : FixedArray[Byte]
  len : Int
  mut pos : Int
}

///|
fn WJsonParser::skip_ws(self : WJsonParser) -> Unit {
  while self.pos < self.len {
    let b = self.raw[self.pos]
    if b == b' ' || b == b'\t' || b == b'\r' || b == b'\n' {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn WJsonParser::parse_string(self : WJsonParser) -> Result[String, String] {
  if self.pos >= self.len || self.raw[self.pos] != b'"' {
    return Err("expected '\"' at offset " + self.pos.to_string())
  }
  self.pos = self.pos + 1
  let out : Array[Byte] = []
  while self.pos < self.len {
    let b = self.raw[self.pos]
    self.pos = self.pos + 1
    if b == b'"' {
      return Ok(bytes_array_to_string(out))
    }
    if b < 0x20 {
      return Err("unescaped control byte in JSON string")
    }
    if b == b'\\' {
      if self.pos >= self.len {
        return Err("unterminated escape in JSON string")
      }
      let esc = self.raw[self.pos]
      self.pos = self.pos + 1
      match esc {
        b'"' => out.push(b'"')
        b'\\' => out.push(b'\\')
        b'/' => out.push(b'/')
        b'b' => out.push(b'\x08')
        b'f' => out.push(b'\x0c')
        b'n' => out.push(b'\n')
        b'r' => out.push(b'\r')
        b't' => out.push(b'\t')
        b'u' => {
          if self.pos + 4 > self.len {
            return Err("truncated \\uXXXX escape in JSON string")
          }
          let mut cp = 0
          for k = 0; k < 4; k = k + 1 {
            let h = self.raw[self.pos + k]
            let d = if h >= b'0' && h <= b'9' {
              h.to_int() - 48
            } else if h >= b'a' && h <= b'f' {
              h.to_int() - 87
            } else if h >= b'A' && h <= b'F' {
              h.to_int() - 55
            } else {
              return Err("invalid hex digit in \\uXXXX escape")
            }
            cp = (cp << 4) | d
          }
          self.pos = self.pos + 4
          if cp < 0x80 {
            out.push(cp.to_byte())
          } else if cp < 0x800 {
            out.push((0xC0 | (cp >> 6)).to_byte())
            out.push((0x80 | (cp & 0x3F)).to_byte())
          } else {
            out.push((0xE0 | (cp >> 12)).to_byte())
            out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
            out.push((0x80 | (cp & 0x3F)).to_byte())
          }
        }
        _ => return Err("invalid JSON escape sequence")
      }
    } else {
      out.push(b)
    }
  }
  Err("unterminated JSON string")
}

///|
fn WJsonParser::parse_number(self : WJsonParser) -> Result[String, String] {
  let start = self.pos
  if self.pos < self.len && self.raw[self.pos] == b'-' {
    self.pos = self.pos + 1
  }
  if self.pos >= self.len {
    return Err("incomplete JSON number")
  }
  if self.raw[self.pos] == b'0' {
    self.pos = self.pos + 1
  } else if is_ascii_digit(self.raw[self.pos]) {
    while self.pos < self.len && is_ascii_digit(self.raw[self.pos]) {
      self.pos = self.pos + 1
    }
  } else {
    return Err("invalid JSON number at offset " + start.to_string())
  }
  if self.pos < self.len && self.raw[self.pos] == b'.' {
    self.pos = self.pos + 1
    let frac_start = self.pos
    while self.pos < self.len && is_ascii_digit(self.raw[self.pos]) {
      self.pos = self.pos + 1
    }
    if self.pos == frac_start {
      return Err("invalid JSON number fraction")
    }
  }
  if self.pos < self.len &&
    (self.raw[self.pos] == b'e' || self.raw[self.pos] == b'E') {
    self.pos = self.pos + 1
    if self.pos < self.len &&
      (self.raw[self.pos] == b'+' || self.raw[self.pos] == b'-') {
      self.pos = self.pos + 1
    }
    let exp_start = self.pos
    while self.pos < self.len && is_ascii_digit(self.raw[self.pos]) {
      self.pos = self.pos + 1
    }
    if self.pos == exp_start {
      return Err("invalid JSON number exponent")
    }
  }
  let out : Array[Byte] = []
  for i = start; i < self.pos; i = i + 1 {
    out.push(self.raw[i])
  }
  Ok(bytes_array_to_string(out))
}

///|
fn WJsonParser::parse_value(
  self : WJsonParser,
  depth : Int,
) -> Result[WJson, String] {
  if depth > 64 {
    return Err("JSON nesting depth exceeded 64")
  }
  self.skip_ws()
  if self.pos >= self.len {
    return Err("unexpected EOF in JSON")
  }
  let b = self.raw[self.pos]
  if b == b'"' {
    match self.parse_string() {
      Ok(s) => Ok(JStr(s))
      Err(e) => Err(e)
    }
  } else if b == b'{' {
    self.pos = self.pos + 1
    self.skip_ws()
    let entries : Array[(String, WJson)] = []
    if self.pos < self.len && self.raw[self.pos] == b'}' {
      self.pos = self.pos + 1
      return Ok(JObj(entries))
    }
    while true {
      self.skip_ws()
      let key = match self.parse_string() {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      self.skip_ws()
      if self.pos >= self.len || self.raw[self.pos] != b':' {
        return Err("expected ':' after JSON object key '" + key + "'")
      }
      self.pos = self.pos + 1
      let val = match self.parse_value(depth + 1) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      entries.push((key, val))
      self.skip_ws()
      if self.pos >= self.len {
        return Err("unterminated JSON object")
      }
      if self.raw[self.pos] == b',' {
        self.pos = self.pos + 1
      } else if self.raw[self.pos] == b'}' {
        self.pos = self.pos + 1
        return Ok(JObj(entries))
      } else {
        return Err("expected ',' or '}' in JSON object")
      }
    }
    Ok(JObj(entries))
  } else if b == b'[' {
    self.pos = self.pos + 1
    self.skip_ws()
    let items : Array[WJson] = []
    if self.pos < self.len && self.raw[self.pos] == b']' {
      self.pos = self.pos + 1
      return Ok(JArr(items))
    }
    while true {
      let val = match self.parse_value(depth + 1) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      items.push(val)
      self.skip_ws()
      if self.pos >= self.len {
        return Err("unterminated JSON array")
      }
      if self.raw[self.pos] == b',' {
        self.pos = self.pos + 1
      } else if self.raw[self.pos] == b']' {
        self.pos = self.pos + 1
        return Ok(JArr(items))
      } else {
        return Err("expected ',' or ']' in JSON array")
      }
    }
    Ok(JArr(items))
  } else if b == b't' &&
    self.pos + 4 <= self.len &&
    bytes_match_at(self.raw, self.pos, to_fixed_bytes("true")) {
    self.pos = self.pos + 4
    Ok(JBool(true))
  } else if b == b'f' &&
    self.pos + 5 <= self.len &&
    bytes_match_at(self.raw, self.pos, to_fixed_bytes("false")) {
    self.pos = self.pos + 5
    Ok(JBool(false))
  } else if b == b'n' &&
    self.pos + 4 <= self.len &&
    bytes_match_at(self.raw, self.pos, to_fixed_bytes("null")) {
    self.pos = self.pos + 4
    Ok(JNull)
  } else if b == b'-' || is_ascii_digit(b) {
    match self.parse_number() {
      Ok(num) => Ok(JNum(num))
      Err(e) => Err(e)
    }
  } else {
    Err("unexpected JSON token at offset " + self.pos.to_string())
  }
}

///|
fn wjson_parse(src : String) -> Result[WJson, String] {
  let raw = to_fixed_bytes(src)
  let p : WJsonParser = { raw, len: raw.length(), pos: 0 }
  let val = match p.parse_value(0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  p.skip_ws()
  if p.pos != p.len {
    return Err("trailing characters after JSON document")
  }
  Ok(val)
}

///|
fn wjson_get(v : WJson, key : String) -> WJson? {
  match v {
    JObj(entries) => {
      for pair in entries {
        if pair.0 == key {
          return Some(pair.1)
        }
      }
      None
    }
    _ => None
  }
}

///|
fn wjson_as_str(v : WJson) -> String? {
  match v {
    JStr(s) => Some(s)
    _ => None
  }
}

///|
fn wjson_as_bool(v : WJson) -> Bool? {
  match v {
    JBool(b) => Some(b)
    _ => None
  }
}

///|
fn wjson_as_int(v : WJson) -> Int? {
  match v {
    JNum(s) => {
      let raw = to_fixed_bytes(s)
      if raw.length() == 0 {
        return None
      }
      let mut i = 0
      let mut neg = false
      if raw[0] == b'-' {
        neg = true
        i = 1
      }
      if i >= raw.length() {
        return None
      }
      let mut acc = 0
      while i < raw.length() {
        if !is_ascii_digit(raw[i]) {
          return None
        }
        acc = acc * 10 + (raw[i].to_int() - 48)
        i = i + 1
      }
      Some(if neg { -acc } else { acc })
    }
    _ => None
  }
}

///|
fn wjson_get_str(v : WJson, key : String) -> String? {
  match wjson_get(v, key) {
    Some(x) => wjson_as_str(x)
    None => None
  }
}

///|
fn wjson_get_bool(v : WJson, key : String) -> Bool? {
  match wjson_get(v, key) {
    Some(x) => wjson_as_bool(x)
    None => None
  }
}

///|
fn wjson_get_int(v : WJson, key : String) -> Int? {
  match wjson_get(v, key) {
    Some(x) => wjson_as_int(x)
    None => None
  }
}

///|
fn wjson_get_str_array(v : WJson, key : String) -> Array[String]? {
  match wjson_get(v, key) {
    Some(JArr(xs)) => {
      let out : Array[String] = []
      for item in xs {
        match item {
          JStr(s) => out.push(s)
          _ => return None
        }
      }
      Some(out)
    }
    _ => None
  }
}
