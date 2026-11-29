///| Deterministic JSON decoder & encoder for `moonbit-syntax-extract/1`
/// (exact wire format emitted by `libs/syntax/bridge/mbt-ts-bridge`).

///|
fn get_obj(j : Json, ctx : String) -> Map[String, Json] raise SyntaxJsonError {
  match j {
    Object(m) => m
    _ => raise InvalidFieldType(ctx + ": expected object")
  }
}

///|
fn get_field(
  m : Map[String, Json],
  key : String,
) -> Json raise SyntaxJsonError {
  match m.get(key) {
    Some(v) => v
    None => raise MissingField(key)
  }
}

///|
fn get_str(
  m : Map[String, Json],
  key : String,
) -> String raise SyntaxJsonError {
  match get_field(m, key) {
    String(s) => s
    _ => raise InvalidFieldType(key + ": expected string")
  }
}

///|
fn get_opt_str(
  m : Map[String, Json],
  key : String,
) -> String? raise SyntaxJsonError {
  match m.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise InvalidFieldType(key + ": expected string or null")
  }
}

///|
fn get_bool(m : Map[String, Json], key : String) -> Bool raise SyntaxJsonError {
  match get_field(m, key) {
    True => true
    False => false
    _ => raise InvalidFieldType(key + ": expected bool")
  }
}

///|
fn get_int(m : Map[String, Json], key : String) -> Int raise SyntaxJsonError {
  match get_field(m, key) {
    Number(n, ..) => n.to_int()
    _ => raise InvalidFieldType(key + ": expected number")
  }
}

///|
fn get_str_array(
  m : Map[String, Json],
  key : String,
) -> Array[String] raise SyntaxJsonError {
  match get_field(m, key) {
    Array(xs) => {
      let out : Array[String] = []
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => raise InvalidFieldType(key + ": expected string element")
        }
      }
      out
    }
    _ => raise InvalidFieldType(key + ": expected array")
  }
}

///|
fn decode_span(j : Json, ctx : String) -> Span raise SyntaxJsonError {
  let m = get_obj(j, ctx)
  {
    start_byte: get_int(m, "start_byte"),
    end_byte: get_int(m, "end_byte"),
    start_row: get_int(m, "start_row"),
    start_col: get_int(m, "start_col"),
    end_row: get_int(m, "end_row"),
    end_col: get_int(m, "end_col"),
  }
}

///|
fn decode_opt_span(
  m : Map[String, Json],
  key : String,
) -> Span? raise SyntaxJsonError {
  match m.get(key) {
    None | Some(Null) => None
    Some(v) => Some(decode_span(v, key))
  }
}

///|
fn decode_anchor(j : Json, ctx : String) -> EditAnchor raise SyntaxJsonError {
  let m = get_obj(j, ctx)
  {
    start_byte: get_int(m, "start_byte"),
    end_byte: get_int(m, "end_byte"),
    start_line: get_int(m, "start_line"),
    end_line: get_int(m, "end_line"),
  }
}

///|
fn decode_opt_anchor(
  m : Map[String, Json],
  key : String,
) -> EditAnchor? raise SyntaxJsonError {
  match m.get(key) {
    None | Some(Null) => None
    Some(v) => Some(decode_anchor(v, key))
  }
}

///|
fn decode_decl_anchors(j : Json) -> DeclAnchors raise SyntaxJsonError {
  let m = get_obj(j, "anchors")
  {
    decl: decode_anchor(get_field(m, "decl"), "anchors.decl"),
    name: decode_opt_anchor(m, "name"),
    signature: decode_opt_anchor(m, "signature"),
    body: decode_opt_anchor(m, "body"),
  }
}

///|
fn decode_error(j : Json) -> SyntaxError raise SyntaxJsonError {
  let m = get_obj(j, "error")
  { kind: get_str(m, "kind"), span: decode_span(j, "error.span") }
}

///|
fn decode_import(j : Json) -> ImportEntry raise SyntaxJsonError {
  let m = get_obj(j, "import")
  {
    pkg: get_str(m, "package"),
    alias_: get_opt_str(m, "alias"),
    for_kind: get_str(m, "for_kind"),
    span: decode_span(get_field(m, "span"), "import.span"),
  }
}

///|
fn decode_foreign_export(j : Json) -> ForeignExport raise SyntaxJsonError {
  let m = get_obj(j, "foreign_export")
  {
    kind: get_str(m, "kind"),
    name: get_str(m, "name"),
    target: get_str(m, "target"),
    symbol: get_str(m, "symbol"),
    span: decode_span(get_field(m, "span"), "foreign_export.span"),
  }
}

///|
fn decode_decl(j : Json) -> DeclInfo raise SyntaxJsonError {
  let m = get_obj(j, "declaration")
  {
    kind: get_str(m, "kind"),
    name: get_str(m, "name"),
    receiver: get_opt_str(m, "receiver"),
    trait_name: get_opt_str(m, "trait_name"),
    target_type: get_opt_str(m, "target_type"),
    visibility: get_str(m, "visibility"),
    is_async: get_bool(m, "is_async"),
    is_extern: get_bool(m, "is_extern"),
    extern_linkage: get_opt_str(m, "extern_linkage"),
    extern_source: get_opt_str(m, "extern_source"),
    attributes: get_str_array(m, "attributes"),
    derives: get_str_array(m, "derives"),
    has_body: get_bool(m, "has_body"),
    span: decode_span(get_field(m, "span"), "decl.span"),
    name_span: decode_opt_span(m, "name_span"),
    signature_span: decode_opt_span(m, "signature_span"),
    body_span: decode_opt_span(m, "body_span"),
    signature_text: get_str(m, "signature_text"),
    body_text: get_opt_str(m, "body_text"),
    anchors: decode_decl_anchors(get_field(m, "anchors")),
  }
}

///| Parse `moonbit-syntax-extract/1` JSON output from `mbt-ts-bridge` into `SyntaxExtract`.
pub fn parse_bridge_json(
  json_str : String,
) -> SyntaxExtract raise SyntaxJsonError {
  let root = @json.parse(json_str) catch {
    err => raise InvalidJson(err.to_string())
  }
  let m = get_obj(root, "root")
  let fk_str = get_str(m, "file_kind")
  let file_kind = match FileKind::from_string(fk_str) {
    Some(fk) => fk
    None => raise InvalidFieldType("unknown file_kind: " + fk_str)
  }
  let errors : Array[SyntaxError] = []
  match get_field(m, "errors") {
    Array(xs) =>
      for x in xs {
        errors.push(decode_error(x))
      }
    _ => raise InvalidFieldType("errors: expected array")
  }
  let imports : Array[ImportEntry] = []
  match get_field(m, "imports") {
    Array(xs) =>
      for x in xs {
        imports.push(decode_import(x))
      }
    _ => raise InvalidFieldType("imports: expected array")
  }
  let foreign_exports : Array[ForeignExport] = []
  match get_field(m, "foreign_exports") {
    Array(xs) =>
      for x in xs {
        foreign_exports.push(decode_foreign_export(x))
      }
    _ => raise InvalidFieldType("foreign_exports: expected array")
  }
  let declarations : Array[DeclInfo] = []
  match get_field(m, "declarations") {
    Array(xs) =>
      for x in xs {
        declarations.push(decode_decl(x))
      }
    _ => raise InvalidFieldType("declarations: expected array")
  }
  {
    schema: get_str(m, "schema"),
    grammar: get_str(m, "grammar"),
    file_kind,
    path: get_str(m, "path"),
    has_error: get_bool(m, "has_error"),
    error_count: get_int(m, "error_count"),
    errors,
    package_name: get_opt_str(m, "package_name"),
    imports,
    foreign_exports,
    declarations,
  }
}

///|
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    match c {
      34 => buf.write_string("\\\"")
      92 => buf.write_string("\\\\")
      10 => buf.write_string("\\n")
      13 => buf.write_string("\\r")
      9 => buf.write_string("\\t")
      _ => buf.write_string(s[i:i + 1].to_owned())
    }
  }
  buf.write_char('"')
}

///|
fn write_opt_str(buf : StringBuilder, s : String?) -> Unit {
  match s {
    None => buf.write_string("null")
    Some(v) => write_json_str(buf, v)
  }
}

///|
fn write_span(buf : StringBuilder, sp : Span) -> Unit {
  buf.write_string("{\"start_byte\":")
  buf.write_string(sp.start_byte.to_string())
  buf.write_string(",\"end_byte\":")
  buf.write_string(sp.end_byte.to_string())
  buf.write_string(",\"start_row\":")
  buf.write_string(sp.start_row.to_string())
  buf.write_string(",\"start_col\":")
  buf.write_string(sp.start_col.to_string())
  buf.write_string(",\"end_row\":")
  buf.write_string(sp.end_row.to_string())
  buf.write_string(",\"end_col\":")
  buf.write_string(sp.end_col.to_string())
  buf.write_char('}')
}

///|
fn write_opt_span(buf : StringBuilder, sp : Span?) -> Unit {
  match sp {
    None => buf.write_string("null")
    Some(v) => write_span(buf, v)
  }
}

///|
fn write_anchor(buf : StringBuilder, a : EditAnchor) -> Unit {
  buf.write_string("{\"start_byte\":")
  buf.write_string(a.start_byte.to_string())
  buf.write_string(",\"end_byte\":")
  buf.write_string(a.end_byte.to_string())
  buf.write_string(",\"start_line\":")
  buf.write_string(a.start_line.to_string())
  buf.write_string(",\"end_line\":")
  buf.write_string(a.end_line.to_string())
  buf.write_char('}')
}

///|
fn write_opt_anchor(buf : StringBuilder, a : EditAnchor?) -> Unit {
  match a {
    None => buf.write_string("null")
    Some(v) => write_anchor(buf, v)
  }
}

///| Serialize a `SyntaxExtract` to deterministic `moonbit-syntax-extract/1` JSON.
pub fn to_json_string(ex : SyntaxExtract) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":")
  write_json_str(buf, ex.schema)
  buf.write_string(",\"grammar\":")
  write_json_str(buf, ex.grammar)
  buf.write_string(",\"file_kind\":")
  write_json_str(buf, ex.file_kind.to_string())
  buf.write_string(",\"path\":")
  write_json_str(buf, ex.path)
  buf.write_string(",\"has_error\":")
  buf.write_string(if ex.has_error { "true" } else { "false" })
  buf.write_string(",\"error_count\":")
  buf.write_string(ex.error_count.to_string())
  buf.write_string(",\"errors\":[")
  for i = 0; i < ex.errors.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let e = ex.errors[i]
    buf.write_string("{\"kind\":")
    write_json_str(buf, e.kind)
    buf.write_string(",\"start_byte\":")
    buf.write_string(e.span.start_byte.to_string())
    buf.write_string(",\"end_byte\":")
    buf.write_string(e.span.end_byte.to_string())
    buf.write_string(",\"start_row\":")
    buf.write_string(e.span.start_row.to_string())
    buf.write_string(",\"start_col\":")
    buf.write_string(e.span.start_col.to_string())
    buf.write_string(",\"end_row\":")
    buf.write_string(e.span.end_row.to_string())
    buf.write_string(",\"end_col\":")
    buf.write_string(e.span.end_col.to_string())
    buf.write_char('}')
  }
  buf.write_string("],\"package_name\":")
  write_opt_str(buf, ex.package_name)
  buf.write_string(",\"imports\":[")
  for i = 0; i < ex.imports.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let imp = ex.imports[i]
    buf.write_string("{\"package\":")
    write_json_str(buf, imp.pkg)
    buf.write_string(",\"alias\":")
    write_opt_str(buf, imp.alias_)
    buf.write_string(",\"for_kind\":")
    write_json_str(buf, imp.for_kind)
    buf.write_string(",\"span\":")
    write_span(buf, imp.span)
    buf.write_char('}')
  }
  buf.write_string("],\"foreign_exports\":[")
  for i = 0; i < ex.foreign_exports.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let fe = ex.foreign_exports[i]
    buf.write_string("{\"kind\":")
    write_json_str(buf, fe.kind)
    buf.write_string(",\"name\":")
    write_json_str(buf, fe.name)
    buf.write_string(",\"target\":")
    write_json_str(buf, fe.target)
    buf.write_string(",\"symbol\":")
    write_json_str(buf, fe.symbol)
    buf.write_string(",\"span\":")
    write_span(buf, fe.span)
    buf.write_char('}')
  }
  buf.write_string("],\"declarations\":[")
  for i = 0; i < ex.declarations.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let d = ex.declarations[i]
    buf.write_string("{\"kind\":")
    write_json_str(buf, d.kind)
    buf.write_string(",\"name\":")
    write_json_str(buf, d.name)
    buf.write_string(",\"receiver\":")
    write_opt_str(buf, d.receiver)
    buf.write_string(",\"trait_name\":")
    write_opt_str(buf, d.trait_name)
    buf.write_string(",\"target_type\":")
    write_opt_str(buf, d.target_type)
    buf.write_string(",\"visibility\":")
    write_json_str(buf, d.visibility)
    buf.write_string(",\"is_async\":")
    buf.write_string(if d.is_async { "true" } else { "false" })
    buf.write_string(",\"is_extern\":")
    buf.write_string(if d.is_extern { "true" } else { "false" })
    buf.write_string(",\"extern_linkage\":")
    write_opt_str(buf, d.extern_linkage)
    buf.write_string(",\"extern_source\":")
    write_opt_str(buf, d.extern_source)
    buf.write_string(",\"attributes\":[")
    for k = 0; k < d.attributes.length(); k = k + 1 {
      if k > 0 {
        buf.write_char(',')
      }
      write_json_str(buf, d.attributes[k])
    }
    buf.write_string("],\"derives\":[")
    for k = 0; k < d.derives.length(); k = k + 1 {
      if k > 0 {
        buf.write_char(',')
      }
      write_json_str(buf, d.derives[k])
    }
    buf.write_string("],\"has_body\":")
    buf.write_string(if d.has_body { "true" } else { "false" })
    buf.write_string(",\"span\":")
    write_span(buf, d.span)
    buf.write_string(",\"name_span\":")
    write_opt_span(buf, d.name_span)
    buf.write_string(",\"signature_span\":")
    write_opt_span(buf, d.signature_span)
    buf.write_string(",\"body_span\":")
    write_opt_span(buf, d.body_span)
    buf.write_string(",\"signature_text\":")
    write_json_str(buf, d.signature_text)
    buf.write_string(",\"body_text\":")
    write_opt_str(buf, d.body_text)
    buf.write_string(",\"anchors\":{\"decl\":")
    write_anchor(buf, d.anchors.decl)
    buf.write_string(",\"name\":")
    write_opt_anchor(buf, d.anchors.name)
    buf.write_string(",\"signature\":")
    write_opt_anchor(buf, d.anchors.signature)
    buf.write_string(",\"body\":")
    write_opt_anchor(buf, d.anchors.body)
    buf.write_string("}}")
  }
  buf.write_string("]}")
  buf.to_string()
}
