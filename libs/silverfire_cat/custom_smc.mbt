///|
/// Pure-MoonBit zero-dependency RFC 8259 JSON parser/validator (`SF-CAT-18`, Audit `SF-CAT-21`)
/// and high-level JS/CLI atlas API (`list_presets_json`, `render_preset_json`,
/// `render_preset_svg`, `render_preset_svg_ex`, `validate_custom_smc`,
/// `export_atlas_presets_json`).

///|
priv enum JVal {
  JNull
  JBool(Bool)
  JInt(Int)
  JStr(String)
  JArr(Array[JVal])
  JObj(Map[String, JVal])
}

///|
priv struct JParser {
  chars : Array[Char]
  mut pos : Int
}

///|
fn JParser::new(src : String) -> JParser {
  let chars : Array[Char] = []
  for ch in src {
    chars.push(ch)
  }
  { chars, pos: 0 }
}

///|
fn JParser::skip_ws(self : JParser) -> Unit {
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == ' ' || c == '\n' || c == '\r' || c == '\t' {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn JParser::peek(self : JParser) -> Char? {
  self.skip_ws()
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn hex_digit_val(c : Char) -> Int? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(10 + c.to_int() - 'a'.to_int())
  } else if c >= 'A' && c <= 'F' {
    Some(10 + c.to_int() - 'A'.to_int())
  } else {
    None
  }
}

///|
fn JParser::parse_hex4(self : JParser) -> Result[Int, CatError] {
  if self.pos + 4 > self.chars.length() {
    return Err(InvalidCustomJson("truncated \\uXXXX escape"))
  }
  let mut val = 0
  for i = 0; i < 4; i = i + 1 {
    match hex_digit_val(self.chars[self.pos + i]) {
      Some(d) => val = (val << 4) | d
      None => return Err(InvalidCustomJson("invalid hex digit in \\uXXXX escape"))
    }
  }
  self.pos = self.pos + 4
  Ok(val)
}

///|
/// Full RFC 8259 string decoder (`SF-CAT-18`):
/// - Rejects unescaped C0 controls (< 0x20),
/// - Supports `\"`, `\\`, `\/`, `\b`, `\f`, `\n`, `\r`, `\t`, and `\uXXXX` incl. UTF-16 surrogate pairs,
/// - Rejects unknown escape sequences and lone surrogates!
fn JParser::parse_str(self : JParser) -> Result[String, CatError] {
  self.skip_ws()
  if self.pos >= self.chars.length() || self.chars[self.pos] != '"' {
    return Err(InvalidCustomJson("expected '\"' at pos " + self.pos.to_string()))
  }
  self.pos = self.pos + 1
  let sb = StringBuilder()
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos = self.pos + 1
    if c == '"' {
      return Ok(sb.to_string())
    }
    if c.to_int() < 0x20 {
      return Err(
        InvalidCustomJson(
          "unescaped C0 control character U+00" + c.to_int().to_string(),
        ),
      )
    }
    if c == '\\' {
      if self.pos >= self.chars.length() {
        return Err(InvalidCustomJson("unterminated escape sequence"))
      }
      let esc = self.chars[self.pos]
      self.pos = self.pos + 1
      match esc {
        '"' => sb.write_char('"')
        '\\' => sb.write_char('\\')
        '/' => sb.write_char('/')
        'b' => sb.write_char('\u{0008}')
        'f' => sb.write_char('\u{000C}')
        'n' => sb.write_char('\n')
        'r' => sb.write_char('\r')
        't' => sb.write_char('\t')
        'u' => {
          let code = match self.parse_hex4() {
            Err(e) => return Err(e)
            Ok(v) => v
          }
          if code >= 0xD800 && code <= 0xDBFF {
            // High surrogate MUST be followed by \uDC00..\uDFFF low surrogate
            if self.pos + 2 > self.chars.length() ||
              self.chars[self.pos] != '\\' ||
              self.chars[self.pos + 1] != 'u' {
              return Err(InvalidCustomJson("unpaired high UTF-16 surrogate"))
            }
            self.pos = self.pos + 2
            let low = match self.parse_hex4() {
              Err(e) => return Err(e)
              Ok(v) => v
            }
            if low < 0xDC00 || low > 0xDFFF {
              return Err(InvalidCustomJson("invalid low UTF-16 surrogate"))
            }
            let scalar = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
            sb.write_char(Int::unsafe_to_char(scalar))
          } else if code >= 0xDC00 && code <= 0xDFFF {
            return Err(InvalidCustomJson("unpaired low UTF-16 surrogate"))
          } else {
            sb.write_char(Int::unsafe_to_char(code))
          }
        }
        _ =>
          return Err(
            InvalidCustomJson("invalid JSON escape sequence \\" + esc.to_string()),
          )
      }
    } else {
      sb.write_char(c)
    }
  }
  Err(InvalidCustomJson("unterminated string"))
}

///|
fn JParser::parse_int(self : JParser) -> Result[Int, CatError] {
  self.skip_ws()
  let mut neg = false
  if self.pos < self.chars.length() && self.chars[self.pos] == '-' {
    neg = true
    self.pos = self.pos + 1
  }
  let start = self.pos
  let mut acc : Int64 = 0L
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c >= '0' && c <= '9' {
      let d = (c.to_int() - '0'.to_int()).to_int64()
      acc = acc * 10L + d
      if acc > 2147483647L {
        return Err(InvalidCustomJson("integer overflow in JSON input"))
      }
      self.pos = self.pos + 1
    } else {
      break
    }
  }
  if self.pos == start {
    return Err(InvalidCustomJson("expected integer at pos " + self.pos.to_string()))
  }
  let v = acc.to_int()
  Ok(if neg { -v } else { v })
}

///|
fn JParser::consume_literal(self : JParser, lit : String) -> Bool {
  self.skip_ws()
  let mut i = 0
  for ch in lit {
    if self.pos + i >= self.chars.length() || self.chars[self.pos + i] != ch {
      return false
    }
    i = i + 1
  }
  self.pos = self.pos + i
  true
}

///|
fn JParser::parse_val(self : JParser) -> Result[JVal, CatError] {
  match self.peek() {
    None => Err(InvalidCustomJson("unexpected end of JSON"))
    Some('"') =>
      match self.parse_str() {
        Err(e) => Err(e)
        Ok(s) => Ok(JStr(s))
      }
    Some('[') => {
      self.pos = self.pos + 1
      let arr : Array[JVal] = []
      if self.peek() == Some(']') {
        self.pos = self.pos + 1
        return Ok(JArr(arr))
      }
      while true {
        match self.parse_val() {
          Err(e) => return Err(e)
          Ok(v) => arr.push(v)
        }
        match self.peek() {
          Some(',') => self.pos = self.pos + 1
          Some(']') => {
            self.pos = self.pos + 1
            return Ok(JArr(arr))
          }
          _ => return Err(InvalidCustomJson("expected ',' or ']' in array"))
        }
      }
      Ok(JArr(arr))
    }
    Some('{') => {
      self.pos = self.pos + 1
      let obj : Map[String, JVal] = Map([])
      if self.peek() == Some('}') {
        self.pos = self.pos + 1
        return Ok(JObj(obj))
      }
      while true {
        let key = match self.parse_str() {
          Err(e) => return Err(e)
          Ok(k) => k
        }
        if self.peek() != Some(':') {
          return Err(InvalidCustomJson("expected ':' after key " + key))
        }
        self.pos = self.pos + 1
        let v = match self.parse_val() {
          Err(e) => return Err(e)
          Ok(val) => val
        }
        obj.set(key, v)
        match self.peek() {
          Some(',') => self.pos = self.pos + 1
          Some('}') => {
            self.pos = self.pos + 1
            return Ok(JObj(obj))
          }
          _ => return Err(InvalidCustomJson("expected ',' or '}' in object"))
        }
      }
      Ok(JObj(obj))
    }
    Some('t') =>
      if self.consume_literal("true") {
        Ok(JBool(true))
      } else {
        Err(InvalidCustomJson("invalid literal starting with 't'"))
      }
    Some('f') =>
      if self.consume_literal("false") {
        Ok(JBool(false))
      } else {
        Err(InvalidCustomJson("invalid literal starting with 'f'"))
      }
    Some('n') =>
      if self.consume_literal("null") {
        Ok(JNull)
      } else {
        Err(InvalidCustomJson("invalid literal starting with 'n'"))
      }
    Some(c) if (c >= '0' && c <= '9') || c == '-' =>
      match self.parse_int() {
        Err(e) => Err(e)
        Ok(n) => Ok(JInt(n))
      }
    Some(_) => Err(InvalidCustomJson("unexpected token at pos " + self.pos.to_string()))
  }
}

///|
/// Reject any raw unpaired UTF-16 surrogate code units (`0xD800..0xDFFF`) before
/// JSON tokenization (`R2-07` + `R2-F3`).
fn validate_utf16_well_formed(src : String) -> Result[Unit, CatError] {
  let n = src.length()
  let mut i = 0
  while i < n {
    let cu = src.code_unit_at(i).to_int()
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 < n {
        let lo = src.code_unit_at(i + 1).to_int()
        if lo >= 0xDC00 && lo <= 0xDFFF {
          i = i + 2
          continue
        }
      }
      return Err(
        InvalidCustomJson(
          "unpaired raw high UTF-16 surrogate at code unit " + i.to_string(),
        ),
      )
    }
    if cu >= 0xDC00 && cu <= 0xDFFF {
      return Err(
        InvalidCustomJson(
          "unpaired raw low UTF-16 surrogate at code unit " + i.to_string(),
        ),
      )
    }
    i = i + 1
  }
  Ok(())
}

///|
fn jobj_opt_str(
  m : Map[String, JVal],
  k : String,
  def : String,
) -> Result[String, CatError] {
  match m.get(k) {
    None => Ok(def)
    Some(JStr(s)) => Ok(s)
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be a string"))
  }
}

///|
fn jobj_req_str(m : Map[String, JVal], k : String) -> Result[String, CatError] {
  match m.get(k) {
    Some(JStr(s)) => Ok(s)
    None => Err(InvalidCustomJson("missing required string field '" + k + "'"))
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be a string"))
  }
}

///|
fn jobj_opt_bool(
  m : Map[String, JVal],
  k : String,
  def : Bool,
) -> Result[Bool, CatError] {
  match m.get(k) {
    None => Ok(def)
    Some(JBool(b)) => Ok(b)
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be a boolean"))
  }
}

///|
fn jobj_opt_int(
  m : Map[String, JVal],
  k : String,
  def : Int,
) -> Result[Int, CatError] {
  match m.get(k) {
    None => Ok(def)
    Some(JInt(n)) => Ok(n)
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be an integer"))
  }
}

///|
fn jobj_req_int(m : Map[String, JVal], k : String) -> Result[Int, CatError] {
  match m.get(k) {
    Some(JInt(n)) => Ok(n)
    None => Err(InvalidCustomJson("missing required integer field '" + k + "'"))
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be an integer"))
  }
}

///|
fn jobj_opt_str_arr(
  m : Map[String, JVal],
  k : String,
) -> Result[Array[String], CatError] {
  let out : Array[String] = []
  match m.get(k) {
    None => Ok(out)
    Some(JArr(xs)) => {
      for x in xs {
        match x {
          JStr(s) => out.push(s)
          _ =>
            return Err(
              InvalidCustomJson("array field '" + k + "' must contain strings only"),
            )
        }
      }
      Ok(out)
    }
    Some(_) => Err(InvalidCustomJson("field '" + k + "' must be an array"))
  }
}

///|
fn parse_discipline_str(s : String) -> Result[WireDiscipline, CatError] {
  match s {
    "Linear" => Ok(Linear)
    "Affine" => Ok(Affine)
    "Relevant" => Ok(Relevant)
    "Cartesian" => Ok(Cartesian)
    "Effect" => Ok(Effect)
    _ => Err(InvalidCustomJson("unknown WireDiscipline: " + s))
  }
}

///|
fn parse_multiplicity_str(s : String) -> Result[Multiplicity, CatError] {
  match s {
    "One" => Ok(One)
    "AtMostOne" => Ok(AtMostOne)
    "AtLeastOne" => Ok(AtLeastOne)
    "Many" => Ok(Many)
    _ => Err(InvalidCustomJson("unknown Multiplicity: " + s))
  }
}

///|
/// Fail-closed visibility parser (Audit `SF-CAT-21`: rejects unknown strings instead of defaulting to Public!).
fn parse_visibility_str(s : String) -> Result[Visibility, CatError] {
  match s {
    "Secret" => Ok(Secret)
    "Public" => Ok(Public)
    _ => Err(InvalidCustomJson("unknown Visibility: " + s))
  }
}

///|
fn parse_type_expr_jobj(m : Map[String, JVal]) -> Result[TypeExpr, CatError] {
  let base = match m.get("type") {
    Some(JStr(s)) => s
    Some(_) => return Err(InvalidCustomJson("field 'type' must be a string"))
    None =>
      match m.get("ty") {
        Some(JStr(s)) => s
        Some(_) => return Err(InvalidCustomJson("field 'ty' must be a string"))
        None => "Atom"
      }
  }
  match m.get("tags") {
    None => Ok(Atom(base))
    Some(JObj(tm)) => {
      let pairs : Array[(String, String)] = []
      let mut bad_tag = false
      tm.each(fn(k, v) {
        match v {
          JStr(sv) => pairs.push((k, sv))
          _ => bad_tag = true
        }
      })
      if bad_tag {
        return Err(InvalidCustomJson("all values in 'tags' object must be strings"))
      }
      if pairs.is_empty() {
        Ok(Atom(base))
      } else {
        Ok(Tagged(base, sort_tag_pairs(pairs)))
      }
    }
    Some(_) => Err(InvalidCustomJson("field 'tags' must be a JSON object"))
  }
}

///|
fn parse_port_jval(v : JVal) -> Result[CatPort, CatError] {
  match v {
    JObj(m) => {
      let name = match jobj_opt_str(m, "name", "p") {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let ty = match parse_type_expr_jobj(m) {
        Err(e) => return Err(e)
        Ok(t) => t
      }
      let disc_str = match jobj_opt_str(m, "discipline", "Cartesian") {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let disc = match parse_discipline_str(disc_str) {
        Err(e) => return Err(e)
        Ok(d) => d
      }
      let mult : Multiplicity = match m.get("multiplicity") {
        Some(JStr(ms)) =>
          match parse_multiplicity_str(ms) {
            Err(e) => return Err(e)
            Ok(mv) => mv
          }
        None => disc.default_multiplicity()
        _ => return Err(InvalidCustomJson("multiplicity must be a string"))
      }
      let vis : Visibility = match m.get("visibility") {
        Some(JStr(vs)) =>
          match parse_visibility_str(vs) {
            Err(e) => return Err(e)
            Ok(vv) => vv
          }
        None => Public
        _ => return Err(InvalidCustomJson("visibility must be a string"))
      }
      Ok({ name, ty: ty.canonicalize(), discipline: disc, multiplicity: mult, visibility: vis })
    }
    _ => Err(InvalidCustomJson("port entry must be a JSON object"))
  }
}

///|
fn parse_ports_field(m : Map[String, JVal], k : String) -> Result[Array[CatPort], CatError] {
  let out : Array[CatPort] = []
  match m.get(k) {
    None => Ok(out)
    Some(JArr(xs)) => {
      for x in xs {
        match parse_port_jval(x) {
          Err(e) => return Err(e)
          Ok(p) => out.push(p)
        }
      }
      Ok(out)
    }
    _ => Err(InvalidCustomJson("field '" + k + "' must be an array"))
  }
}

///|
fn parse_wire_end(v : JVal) -> Result[WireEnd, CatError] {
  match v {
    JObj(m) => {
      let k = match jobj_req_str(m, "kind") {
        Err(e) => return Err(e)
        Ok(s) => s
      }
      let idx = match jobj_opt_int(m, "port", 0) {
        Err(e) => return Err(e)
        Ok(n) => n
      }
      match k {
        "BoundaryIn" => Ok(BoundaryIn(idx))
        "BoundaryOut" => Ok(BoundaryOut(idx))
        "CellOut" =>
          match jobj_req_str(m, "cell") {
            Err(e) => Err(e)
            Ok(cid) => Ok(CellOut(cid, idx))
          }
        "CellIn" =>
          match jobj_req_str(m, "cell") {
            Err(e) => Err(e)
            Ok(cid) => Ok(CellIn(cid, idx))
          }
        _ => Err(InvalidCustomJson("unknown WireEnd kind: " + k))
      }
    }
    _ => Err(InvalidCustomJson("WireEnd must be a JSON object"))
  }
}

///|
fn parse_feedback_guards(
  root : Map[String, JVal],
) -> Result[Array[(String, String, TypeExpr)], CatError] {
  let out : Array[(String, String, TypeExpr)] = []
  match root.get("feedback_guards") {
    None => Ok(out)
    Some(JArr(xs)) => {
      for x in xs {
        match x {
          JObj(gm) => {
            let g = match jobj_req_str(gm, "guard") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let init_s = match jobj_req_str(gm, "init") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let st_str = match jobj_req_str(gm, "state_type") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            out.push((g, init_s, Atom(st_str)))
          }
          _ =>
            return Err(
              InvalidCustomJson("feedback_guards entries must be JSON objects"),
            )
        }
      }
      Ok(out)
    }
    Some(_) => Err(InvalidCustomJson("field 'feedback_guards' must be an array"))
  }
}

///|
fn parse_custom_smc_diagram(raw_json : String) -> Result[StringDiagram, CatError] {
  match validate_utf16_well_formed(raw_json) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let parser = JParser::new(raw_json)
  let root = match parser.parse_val() {
    Err(e) => return Err(e)
    Ok(JObj(m)) => m
    Ok(_) => return Err(InvalidCustomJson("root must be a JSON object"))
  }
  match parser.peek() {
    None => ()
    Some(_) => return Err(InvalidCustomJson("unexpected trailing tokens after JSON root"))
  }
  let id = match jobj_opt_str(root, "id", "custom-smc") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let title = match jobj_opt_str(root, "title", "Custom SMC Diagram") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let subtitle = match jobj_opt_str(root, "subtitle", "Interactive Silverfire Studio SMC") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let domain = match jobj_opt_str(root, "domain", "Custom") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let doc_label = match jobj_opt_str(root, "doctrine", "SubstructuralFreydSMC") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let has_dagger = match jobj_opt_bool(root, "has_dagger", false) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let has_feedback = match jobj_opt_bool(root, "has_feedback", false) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let fb_guards = match parse_feedback_guards(root) {
    Err(e) => return Err(e)
    Ok(gs) => gs
  }
  let doctrine : DiagramDoctrine = {
    label: doc_label,
    has_dagger,
    has_feedback,
    feedback_guards: fb_guards,
  }
  let inputs = match parse_ports_field(root, "inputs") {
    Err(e) => return Err(e)
    Ok(ps) => ps
  }
  let outputs = match parse_ports_field(root, "outputs") {
    Err(e) => return Err(e)
    Ok(ps) => ps
  }

  let cells : Array[StringCell] = []
  match root.get("cells") {
    Some(JArr(xs)) =>
      for x in xs {
        match x {
          JObj(cm) => {
            let cid = match jobj_opt_str(cm, "id", "cell") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let label = match jobj_opt_str(cm, "label", cid) {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            // R2-06: distinguish missing vs ill-typed `kind` (rejects `{"kind":17}`!)
            let kind_str = match jobj_opt_str(cm, "kind", "Morphism") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let effs = match jobj_opt_str_arr(cm, "rails") {
              Err(e) => return Err(e)
              Ok(rs) => rs
            }
            // Fail-closed cell kind parsing (`SF-CAT-21`, `R2-03`, `R2-06`)
            let kind : CellKind = match kind_str {
              "Morphism" => {
                let op = match jobj_opt_str(cm, "op", label) {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                Morphism(op, effs)
              }
              "Identity" => Identity
              "Swap" => Swap
              "CopySpider" => CopySpider
              "DiscardSpider" => DiscardSpider
              "Dagger" => {
                let op = match jobj_opt_str(cm, "op", label) {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                Dagger(op)
              }
              "SubDiagram" => {
                let rf = match jobj_opt_str(cm, "ref", label) {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                SubDiagram(rf)
              }
              "Feedback" => {
                let g = match jobj_req_str(cm, "guard") {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                let init_s = match jobj_req_str(cm, "init") {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                let st_str = match jobj_req_str(cm, "state_type") {
                  Err(e) => return Err(e)
                  Ok(s) => s
                }
                let ret_in = match jobj_req_int(cm, "return_input_port") {
                  Err(e) => return Err(e)
                  Ok(n) => n
                }
                let fb_out = match jobj_req_int(cm, "feedback_output_port") {
                  Err(e) => return Err(e)
                  Ok(n) => n
                }
                Feedback({
                  guard_predicate: g,
                  init_state_expr: init_s,
                  state_carrier: Atom(st_str),
                  return_input_port: ret_in,
                  feedback_output_port: fb_out,
                })
              }
              _ => return Err(InvalidCustomJson("unknown cell kind: " + kind_str))
            }
            let box_class : BoxClass = match cm.get("box_class") {
              Some(JStr("Pure")) => Pure
              Some(JStr("Causal")) => Causal
              Some(JStr("Effectful")) => Effectful(effs)
              None => if effs.is_empty() { Pure } else { Effectful(effs) }
              Some(JStr(other)) =>
                return Err(InvalidCustomJson("unknown box_class: " + other))
              _ => return Err(InvalidCustomJson("box_class must be a string"))
            }
            let cins = match parse_ports_field(cm, "inputs") {
              Err(e) => return Err(e)
              Ok(ps) => ps
            }
            let couts = match parse_ports_field(cm, "outputs") {
              Err(e) => return Err(e)
              Ok(ps) => ps
            }
            let declass = match jobj_opt_bool(cm, "declassifies", false) {
              Err(e) => return Err(e)
              Ok(b) => b
            }
            cells.push({
              id: cid,
              label,
              kind,
              box_class,
              declassifies: declass,
              public_output_deps: [],
              inputs: cins,
              outputs: couts,
              evidence: [],
            })
          }
          _ => return Err(InvalidCustomJson("cell entry must be an object"))
        }
      }
    None => ()
    _ => return Err(InvalidCustomJson("cells must be an array"))
  }

  let wires : Array[StringWire] = []
  match root.get("wires") {
    Some(JArr(xs)) =>
      for x in xs {
        match x {
          JObj(wm) => {
            let wid = match jobj_opt_str(wm, "id", "w") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let src = match wm.get("source") {
              Some(v) =>
                match parse_wire_end(v) {
                  Err(e) => return Err(e)
                  Ok(end) => end
                }
              None => return Err(InvalidCustomJson("wire missing source"))
            }
            let snk = match wm.get("sink") {
              Some(v) =>
                match parse_wire_end(v) {
                  Err(e) => return Err(e)
                  Ok(end) => end
                }
              None => return Err(InvalidCustomJson("wire missing sink"))
            }
            let ty = match parse_type_expr_jobj(wm) {
              Err(e) => return Err(e)
              Ok(t) => t
            }
            let disc_str = match jobj_opt_str(wm, "discipline", "Cartesian") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            let disc = match parse_discipline_str(disc_str) {
              Err(e) => return Err(e)
              Ok(d) => d
            }
            let vis : Visibility = match wm.get("visibility") {
              Some(JStr(vs)) =>
                match parse_visibility_str(vs) {
                  Err(e) => return Err(e)
                  Ok(vv) => vv
                }
              None => Public
              _ => return Err(InvalidCustomJson("wire visibility must be a string"))
            }
            let wlbl = match jobj_opt_str(wm, "label", "") {
              Err(e) => return Err(e)
              Ok(s) => s
            }
            wires.push({
              id: wid,
              source: src,
              sink: snk,
              ty,
              discipline: disc,
              visibility: vis,
              label: wlbl,
            })
          }
          _ => return Err(InvalidCustomJson("wire entry must be an object"))
        }
      }
    None => ()
    _ => return Err(InvalidCustomJson("wires must be an array"))
  }

  Ok({
    binding: DiagramBinding::standalone(id, title, subtitle, domain),
    doctrine,
    inputs,
    outputs,
    cells,
    wires,
  })
}

///|
/// Width-budgeted custom SMC validator & SVG renderer.
pub fn validate_custom_smc_ex(
  raw_json : String,
  width_budget : Int,
  instance_prefix : String,
  inline_mode : Bool,
) -> String {
  let raw = match parse_custom_smc_diagram(raw_json) {
    Err(e) =>
      return "{\"ok\":false,\"error_code\":" +
      json_str(e.code()) +
      ",\"error_message\":" +
      json_str(e.message()) +
      "}"
    Ok(d) => d
  }
  match validate_string_diagram(raw) {
    Err(e) =>
      "{\"ok\":false,\"error_code\":" +
      json_str(e.code()) +
      ",\"error_message\":" +
      json_str(e.message()) +
      "}"
    Ok(v) => {
      let vd = ValidatedDiagram::String(v)
      let svg_mid = render_svg_ex(
        vd,
        Midnight,
        width_budget~,
        instance_prefix~,
        inline_mode~,
      )
      let svg_vel = render_svg_ex(
        vd,
        Vellum,
        width_budget~,
        instance_prefix~,
        inline_mode~,
      )
      let diag_json = encode_diagram_json_string(vd)
      "{\"ok\":true,\"semantic_digest\":" +
      json_str(v.semantic_digest().to_hex()) +
      ",\"svg_midnight\":" +
      json_str(svg_mid) +
      ",\"svg_vellum\":" +
      json_str(svg_vel) +
      ",\"diagram\":" +
      diag_json +
      "}"
    }
  }
}

///|
/// Parse and validate a custom SMC JSON string through the real MoonBit
/// substructural validator and return canonical JSON with Midnight & Vellum SVGs
/// on success, or typed `CatError` JSON on failure.
pub fn validate_custom_smc(raw_json : String) -> String {
  validate_custom_smc_ex(raw_json, 0, "", false)
}

///|
pub fn list_presets_json() -> String {
  match all_atlas_presets() {
    Err(e) =>
      "{\"ok\":false,\"error_code\":" +
      json_str(e.code()) +
      ",\"error_message\":" +
      json_str(e.message()) +
      "}"
    Ok(presets) => {
      let sb = StringBuilder()
      sb.write_string("{\"schema\":\"silverfire.cat.atlas.v1\",\"count\":")
      sb.write_string(presets.length().to_string())
      sb.write_string(",\"presets\":[")
      for i = 0; i < presets.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let p = presets[i]
        let ov_ids = sort_overlays(p.overlays).map(fn(o) { o.id })
        sb.write_string(
          "{\"id\":" +
          json_str(p.id) +
          ",\"domain\":" +
          json_str(p.domain) +
          ",\"title\":" +
          json_str(p.title) +
          ",\"subtitle\":" +
          json_str(p.subtitle) +
          ",\"kind\":" +
          json_str(p.diagram.kind_label()) +
          ",\"semantic_digest\":" +
          json_str(p.diagram.semantic_digest().to_hex()) +
          ",\"counterfactual_ids\":" +
          json_str_array(ov_ids) +
          "}",
        )
      }
      sb.write_string("]}")
      sb.to_string()
    }
  }
}

///|
pub fn render_preset_json(id : String, counterfactual_id : String) -> String {
  match find_atlas_preset(id) {
    Err(e) =>
      "{\"ok\":false,\"error_code\":" +
      json_str(e.code()) +
      ",\"error_message\":" +
      json_str(e.message()) +
      "}"
    Ok(p) => {
      let base = encode_diagram_json_string(p.diagram, overlays=p.overlays)
      if counterfactual_id == "" {
        base
      } else {
        "{\"active_counterfactual_id\":" +
        json_str(counterfactual_id) +
        ",\"diagram\":" +
        base +
        "}"
      }
    }
  }
}

///|
/// Width-budgeted dual-mode SVG preset renderer (`inline_mode = true` emits CSS-variable
/// styled zero-`<style>` inline SVG with `data-sf-id` + `data-sf-reflow="1"` + explicit
/// `instance_prefix`; `inline_mode = false` emits self-contained standalone `.svg`).
pub fn render_preset_svg_ex(
  id : String,
  theme_str : String,
  counterfactual_id : String,
  width_budget : Int,
  instance_prefix : String,
  inline_mode : Bool,
) -> String {
  let theme = match theme_str {
    "vellum" | "Vellum" => Vellum
    _ => Midnight
  }
  match find_atlas_preset(id) {
    Err(e) =>
      "<svg xmlns=\"http://www.w3.org/2000/svg\" role=\"img\" width=\"320\" height=\"60\" viewBox=\"0 0 320 60\"><title>Error</title><text x=\"12\" y=\"32\" font-size=\"13\">" +
      escape_xml_str(e.code() + ": " + e.message()) +
      "</text></svg>"
    Ok(p) => {
      let cf_opt : String? = if counterfactual_id == "" {
        None
      } else {
        Some(counterfactual_id)
      }
      render_svg_ex(
        p.diagram,
        theme,
        overlays=p.overlays,
        show_counterfactual_id=cf_opt,
        width_budget~,
        instance_prefix~,
        inline_mode~,
      )
    }
  }
}

///|
/// Backward-compatible standalone SVG preset renderer (`width_budget=0, inline_mode=false`).
pub fn render_preset_svg(
  id : String,
  theme_str : String,
  counterfactual_id : String,
) -> String {
  render_preset_svg_ex(id, theme_str, counterfactual_id, 0, id, false)
}

///|
pub fn export_atlas_presets_json() -> String {
  match all_atlas_presets() {
    Err(e) =>
      "{\"ok\":false,\"error_code\":" +
      json_str(e.code()) +
      ",\"error_message\":" +
      json_str(e.message()) +
      "}"
    Ok(presets) => {
      let sb = StringBuilder()
      sb.write_string(
        "{\"schema\":\"silverfire.cat.atlas.v1\",\"digest_guarantees\":\"permutation-invariant over node/wire/naturality tables; preserves boundary and causal state-rail order; bit-identical across native, wasm, wasm-gc, and js\",\"count\":" +
        presets.length().to_string() +
        ",\"presets\":[",
      )
      for i = 0; i < presets.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let p = presets[i]
        let json_body = encode_diagram_json_string(p.diagram, overlays=p.overlays)
        let json_digest = @pv.sha256_bytes(utf8_bytes_of(json_body)).to_hex()
        let svg_mid = render_svg(p.diagram, Midnight, overlays=p.overlays)
        let svg_vel = render_svg(p.diagram, Vellum, overlays=p.overlays)
        let svg_mid_digest = @pv.sha256_utf8_hex(svg_mid)
        let svg_vel_digest = @pv.sha256_utf8_hex(svg_vel)
        sb.write_string(
          "{\"id\":" +
          json_str(p.id) +
          ",\"domain\":" +
          json_str(p.domain) +
          ",\"title\":" +
          json_str(p.title) +
          ",\"subtitle\":" +
          json_str(p.subtitle) +
          ",\"kind\":" +
          json_str(p.diagram.kind_label()) +
          ",\"semantic_digest\":" +
          json_str(p.diagram.semantic_digest().to_hex()) +
          ",\"canonical_json_sha256\":" +
          json_str(json_digest) +
          ",\"svg_midnight_sha256\":" +
          json_str(svg_mid_digest) +
          ",\"svg_vellum_sha256\":" +
          json_str(svg_vel_digest) +
          ",\"envelope\":" +
          json_body +
          "}",
        )
      }
      sb.write_string("]}")
      sb.to_string()
    }
  }
}
