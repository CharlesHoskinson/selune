///|
/// Canonical sorted-keys JSON serializer (matching Python `json.dumps(sort_keys=True,
/// separators=(",", ":"), ensure_ascii=False)` byte-for-byte for SHA-256 content addressing),
/// pretty sorted-keys JSON serializer, and JSON helper accessors.

///|
pub fn jstr(s : String) -> Json {
  Json::string(s)
}

///|
pub fn jint(n : Int) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
pub fn jint64(n : Int64) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
pub fn jnum(d : Double) -> Json {
  Json::number(d)
}

///|
pub fn jbool(b : Bool) -> Json {
  Json::boolean(b)
}

///|
pub fn jnull() -> Json {
  Json::null()
}

///|
pub fn jarr(items : Array[Json]) -> Json {
  Json::array(items)
}

///|
pub fn jobj(entries : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([], capacity=entries.length())
  for pair in entries {
    m[pair.0] = pair.1
  }
  Json::object(m)
}

///|
pub fn jstr_arr(items : Array[String]) -> Json {
  let out : Array[Json] = Array(capacity=items.length())
  for s in items {
    out.push(Json::string(s))
  }
  Json::array(out)
}

///|
pub fn parse_json_str(s : String) -> Result[Json, String] {
  try Ok(@json.parse(s)) catch {
    e => Err("JSON parse error: \{e}")
  }
}

///|
pub fn jget(j : Json, key : String) -> Json? {
  match j {
    Object(m) => m.get(key)
    _ => None
  }
}

///|
pub fn jget_str(j : Json, key : String) -> String? {
  match jget(j, key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
pub fn jget_str_or(j : Json, key : String, fallback : String) -> String {
  match jget_str(j, key) {
    Some(s) => s
    None => fallback
  }
}

///|
pub fn jget_int(j : Json, key : String) -> Int? {
  match jget(j, key) {
    Some(Number(d, ..)) => Some(d.to_int())
    _ => None
  }
}

///|
pub fn jget_int64(j : Json, key : String) -> Int64? {
  match jget(j, key) {
    Some(Number(d, repr~)) =>
      match repr {
        Some(r) =>
          match parse_int64_opt(r) {
            Some(v) => Some(v)
            None => Some(d.to_int64())
          }
        None => Some(d.to_int64())
      }
    _ => None
  }
}

///|
pub fn jget_bool(j : Json, key : String) -> Bool? {
  match jget(j, key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
pub fn jget_arr(j : Json, key : String) -> Array[Json] {
  match jget(j, key) {
    Some(Array(a)) => a
    _ => []
  }
}

///|
pub fn jget_str_arr(j : Json, key : String) -> Array[String] {
  let out : Array[String] = []
  for item in jget_arr(j, key) {
    match item {
      String(s) => out.push(s)
      _ => ()
    }
  }
  out
}

///|
pub fn jget_obj(j : Json, key : String) -> Map[String, Json]? {
  match jget(j, key) {
    Some(Object(m)) => Some(m)
    _ => None
  }
}

///|
pub fn jclone_obj_without(j : Json, drop_key : String) -> Json {
  match j {
    Object(m) => {
      let out : Map[String, Json] = Map([], capacity=m.length())
      m.each((k, v) => if k != drop_key { out[k] = v })
      Json::object(out)
    }
    _ => j
  }
}

///|
fn write_hex_byte(buf : StringBuilder, b : Int) -> Unit {
  let hex = "0123456789abcdef"
  buf.write_char(hex[(b >> 4) & 0xF].to_int().unsafe_to_char())
  buf.write_char(hex[b & 0xF].to_int().unsafe_to_char())
}

///|
fn write_json_escaped_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 34 {
      buf.write_string("\\\"")
    } else if c == 92 {
      buf.write_string("\\\\")
    } else if c == 8 {
      buf.write_string("\\b")
    } else if c == 12 {
      buf.write_string("\\f")
    } else if c == 10 {
      buf.write_string("\\n")
    } else if c == 13 {
      buf.write_string("\\r")
    } else if c == 9 {
      buf.write_string("\\t")
    } else if c < 32 {
      buf.write_string("\\u00")
      write_hex_byte(buf, c)
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.write_char('"')
}

///|
fn write_json_num(buf : StringBuilder, d : Double, repr : String?) -> Unit {
  match repr {
    Some(r) =>
      if !r.is_empty() {
        buf.write_string(r)
        return
      }
    None => ()
  }
  if d.trunc() == d && d >= -9007199254740991.0 && d <= 9007199254740991.0 {
    buf.write_string(d.to_int64().to_string())
  } else {
    buf.write_string(d.to_string())
  }
}

///|
fn write_canonical_json(buf : StringBuilder, j : Json) -> Unit {
  match j {
    Null => buf.write_string("null")
    True => buf.write_string("true")
    False => buf.write_string("false")
    Number(d, repr~) => write_json_num(buf, d, repr)
    String(s) => write_json_escaped_str(buf, s)
    Array(items) => {
      buf.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_json(buf, items[i])
      }
      buf.write_char(']')
    }
    Object(m) => {
      let keys : Array[String] = []
      m.each((k, _v) => keys.push(k))
      sort_strings_lex(keys)
      buf.write_char('{')
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(',')
        }
        let k = keys[i]
        write_json_escaped_str(buf, k)
        buf.write_char(':')
        match m.get(k) {
          Some(v) => write_canonical_json(buf, v)
          None => buf.write_string("null")
        }
      }
      buf.write_char('}')
    }
  }
}

///|
pub fn canonical_json(j : Json) -> String {
  let buf = StringBuilder()
  write_canonical_json(buf, j)
  buf.to_string()
}

///|
fn write_indent(buf : StringBuilder, depth : Int) -> Unit {
  for _i = 0; _i < depth * 2; _i = _i + 1 {
    buf.write_char(' ')
  }
}

///|
fn write_pretty_json(buf : StringBuilder, j : Json, depth : Int) -> Unit {
  match j {
    Null => buf.write_string("null")
    True => buf.write_string("true")
    False => buf.write_string("false")
    Number(d, repr~) => write_json_num(buf, d, repr)
    String(s) => write_json_escaped_str(buf, s)
    Array(items) =>
      if items.is_empty() {
        buf.write_string("[]")
      } else {
        buf.write_string("[\n")
        for i = 0; i < items.length(); i = i + 1 {
          write_indent(buf, depth + 1)
          write_pretty_json(buf, items[i], depth + 1)
          if i + 1 < items.length() {
            buf.write_char(',')
          }
          buf.write_char('\n')
        }
        write_indent(buf, depth)
        buf.write_char(']')
      }
    Object(m) => {
      let keys : Array[String] = []
      m.each((k, _v) => keys.push(k))
      sort_strings_lex(keys)
      if keys.is_empty() {
        buf.write_string("{}")
      } else {
        buf.write_string("{\n")
        for i = 0; i < keys.length(); i = i + 1 {
          let k = keys[i]
          write_indent(buf, depth + 1)
          write_json_escaped_str(buf, k)
          buf.write_string(": ")
          match m.get(k) {
            Some(v) => write_pretty_json(buf, v, depth + 1)
            None => buf.write_string("null")
          }
          if i + 1 < keys.length() {
            buf.write_char(',')
          }
          buf.write_char('\n')
        }
        write_indent(buf, depth)
        buf.write_char('}')
      }
    }
  }
}

///|
pub fn pretty_json(j : Json) -> String {
  let buf = StringBuilder()
  write_pretty_json(buf, j, 0)
  buf.write_char('\n')
  buf.to_string()
}

///|
pub fn write_json_atomic(path : String, j : Json) -> Result[Unit, String] {
  write_file_str_atomic(path, pretty_json(j))
}

///|
pub fn read_json_file(path : String) -> Result[Json, String] {
  match read_file_str(path) {
    Ok(s) => parse_json_str(s)
    Err(e) => Err(e)
  }
}

///|
pub fn round_decimals(val : Double, places : Int) -> Json {
  let mut scale = 1.0
  for _i = 0; _i < places; _i = _i + 1 {
    scale = scale * 10.0
  }
  let scaled = (val * scale + (if val >= 0.0 { 0.5 } else { -0.5 })).to_int64()
  let whole = scaled / scale.to_int64()
  let frac = (if scaled < 0L { -scaled } else { scaled }) % scale.to_int64()
  if frac == 0L {
    return Json::number(whole.to_double(), repr="\{whole}.0")
  }
  let frac_s = frac.to_string()
  let pad = StringBuilder()
  for _i = frac_s.length(); _i < places; _i = _i + 1 {
    pad.write_char('0')
  }
  pad.write_string(frac_s)
  let mut f = pad.to_string()
  while f.length() > 1 && f.has_suffix("0") {
    f = substr(f, 0, f.length() - 1)
  }
  let sign = if scaled < 0L && whole == 0L { "-" } else { "" }
  let repr = "\{sign}\{whole}.\{f}"
  Json::number(val, repr~)
}
