///|
/// SCIP SymbolRole bitset flags (matching official `scip.proto`).
pub let scip_role_definition : Int32 = 1

///|
pub let scip_role_import : Int32 = 2

///|
pub let scip_role_read_access : Int32 = 8

///|
pub let scip_role_test : Int32 = 32

///|
#derive(Debug, Eq)
pub(all) struct ScipToolInfo {
  name : String
  version : String
  arguments : Array[String]
}

///|
#derive(Debug, Eq)
pub(all) struct ScipMetadata {
  version : Int32
  tool_info : ScipToolInfo
  project_root : String
  text_document_encoding : Int32
}

///|
#derive(Debug, Eq)
pub(all) struct ScipSignature {
  language : String
  text : String
}

///|
#derive(Debug, Eq)
pub(all) struct ScipSymbolInfo {
  symbol : String
  documentation : Array[String]
  kind : Int32
  display_name : String
  signature_documentation : ScipSignature?
}

///|
#derive(Debug, Eq)
pub(all) struct ScipOccurrence {
  symbol : String
  symbol_roles : Int32
  range : Array[Int32]
}

///|
#derive(Debug, Eq)
pub(all) struct ScipDocument {
  language : String
  relative_path : String
  position_encoding : Int32
  symbols : Array[ScipSymbolInfo]
  occurrences : Array[ScipOccurrence]
}

///|
#derive(Debug, Eq)
pub(all) struct ScipIndex {
  metadata : ScipMetadata
  documents : Array[ScipDocument]
}

///|
/// Map MoonBit definition kinds to official `scip.proto` `SymbolInformation.Kind` enum values.
pub fn scip_kind_code(kind : String) -> Int32 {
  match kind {
    "const" => 8
    "enum" => 11
    "fn" => 17
    "test" => 17
    "trait_impl" => 20
    "method" => 26
    "package" => 35
    "struct" => 49
    "trait" => 53
    "type" => 54
    "typealias" => 55
    "let" => 60
    "error" => 63
    _ => 0
  }
}

///|
fn scip_suffix(kind : String) -> String {
  match kind {
    "fn" | "method" | "test" => "()."
    "struct"
    | "enum"
    | "type"
    | "trait"
    | "trait_impl"
    | "error"
    | "typealias" => "#"
    "package" => "/"
    _ => "."
  }
}

///|
fn is_scip_simple_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '+' ||
  ch == '-' ||
  ch == '$'
}

///|
fn scip_escape_ident(ident : String) -> String {
  if ident.length() == 0 {
    return "``"
  }
  let mut simple = true
  for ch in ident {
    if !is_scip_simple_char(ch) {
      simple = false
      break
    }
  }
  if simple {
    ident
  } else {
    let sb = StringBuilder()
    sb.write_char('`')
    for ch in ident {
      if ch == '`' {
        sb.write_string("``")
      } else {
        sb.write_char(ch)
      }
    }
    sb.write_char('`')
    sb.to_string()
  }
}

///|
/// Format a canonical SCIP symbol string per `scip.proto` grammar:
/// `moonbit moon <module> <version> <pkg>/<name><suffix>`
pub fn format_scip_symbol(
  package_name : String,
  kind : String,
  name : String,
  module_name~ : String = "ledgerflow",
  version~ : String = "0.1.0",
) -> String {
  let sb = StringBuilder()
  sb.write_string("moonbit moon ")
  sb.write_string(module_name)
  sb.write_char(' ')
  sb.write_string(version)
  sb.write_char(' ')
  for seg in package_name.split("/") {
    let seg_str = seg.to_owned()
    if seg_str.length() > 0 {
      sb.write_string(scip_escape_ident(seg_str))
      sb.write_char('/')
    }
  }
  sb.write_string(scip_escape_ident(name))
  sb.write_string(scip_suffix(kind))
  sb.to_string()
}

///|
/// Export revision-scoped facts to a deterministic SCIP Index matching `scip.proto`.
/// Only authoritative code provenances are emitted as code reference occurrences
/// (`llm_inferred` guesses are never mixed into compiler-backed SCIP references).
pub fn export_scip_index(
  revision : String,
  entities : Array[@facts.EntityRecord],
  edges : Array[@facts.EdgeRecord],
  project_root~ : String = "file:///workspace",
  module_name~ : String = "ledgerflow",
  version~ : String = "0.1.0",
) -> ScipIndex {
  let logical_map : Map[String, @facts.EntityRecord] = Map([])
  let defver_list : Array[@facts.EntityRecord] = []
  let defver_map : Map[String, @facts.EntityRecord] = Map([])
  for e in entities {
    match e.entity_type {
      LogicalDefinition => logical_map.set(e.entity_id, e)
      DefinitionVersion => {
        defver_list.push(e)
        defver_map.set(e.entity_id, e)
      }
      _ => ()
    }
  }
  defver_list.sort_by(fn(a, b) { @facts.lex_compare(a.entity_id, b.entity_id) })

  // Map Document -> LogicalDefinition descriptions (DESCRIBES edges)
  let doc_path_by_id : Map[String, String] = Map([])
  for e in entities {
    match e.entity_type {
      Document => {
        let mut dp = ""
        for kv in e.extra_props {
          if kv.0 == "path" {
            dp = kv.1
          }
        }
        if dp.length() > 0 {
          doc_path_by_id.set(e.entity_id, dp)
        }
      }
      _ => ()
    }
  }
  let docs_by_logical : Map[String, Array[String]] = Map([])
  for ed in edges {
    match ed.rel_type {
      DESCRIBES =>
        match doc_path_by_id.get(ed.from_id) {
          Some(dp) => {
            let line = "See `\{dp}` (\{ed.provenance.to_wire()})"
            match docs_by_logical.get(ed.to_id) {
              Some(arr) => arr.push(line)
              None => docs_by_logical.set(ed.to_id, [line])
            }
          }
          None => ()
        }
      _ => ()
    }
  }

  let doc_map : Map[String, ScipDocument] = Map([])
  let ver_to_sym : Map[String, String] = Map([])

  for ver in defver_list {
    let lid = ver.logical_id.unwrap_or(ver.entity_id)
    let log_ent = logical_map.get(lid)
    let kind = match ver.kind {
      Some(k) => k
      None =>
        match log_ent {
          Some(le) => le.kind.unwrap_or("fn")
          None => "fn"
        }
    }
    let name = match ver.name {
      Some(n) => n
      None =>
        match log_ent {
          Some(le) => le.name.unwrap_or(ver.entity_id)
          None => ver.entity_id
        }
    }
    let sym = format_scip_symbol(
      ver.package_name,
      kind,
      name,
      module_name~,
      version~,
    )
    ver_to_sym.set(ver.entity_id, sym)

    let sp : @facts.SourceSpan = match ver.span {
      Some(s) => s
      None =>
        {
          file_path: "packages/\{ver.package_name}/lib.mbt",
          start_line: 0,
          start_col: 0,
          end_line: 0,
          end_col: name.length(),
        }
    }
    let rel_path = if sp.file_path.has_prefix("/") {
      sp.file_path[1:].to_owned()
    } else {
      sp.file_path
    }
    let doc = match doc_map.get(rel_path) {
      Some(d) => d
      None => {
        let created : ScipDocument = {
          language: "moonbit",
          relative_path: rel_path,
          position_encoding: 1,
          symbols: [],
          occurrences: [],
        }
        doc_map.set(rel_path, created)
        created
      }
    }
    let docs_arr : Array[String] = []
    match ver.doc_comment {
      Some(dc) => docs_arr.push(dc)
      None => ()
    }
    match docs_by_logical.get(lid) {
      Some(linked) => {
        let sorted_linked = linked.copy()
        sorted_linked.sort_by(@facts.lex_compare)
        for dl in sorted_linked {
          docs_arr.push(dl)
        }
      }
      None => ()
    }
    let sig_doc : ScipSignature? = match ver.signature {
      Some(s) => Some({ language: "moonbit", text: s, })
      None => None
    }
    doc.symbols.push({
      symbol: sym,
      documentation: docs_arr,
      kind: scip_kind_code(kind),
      display_name: name,
      signature_documentation: sig_doc,
    })
    let roles = if kind == "test" {
      scip_role_definition | scip_role_test
    } else {
      scip_role_definition
    }
    let range = if sp.start_line == sp.end_line {
      [sp.start_line, sp.start_col, sp.end_col]
    } else {
      [sp.start_line, sp.start_col, sp.end_line, sp.end_col]
    }
    doc.occurrences.push({ symbol: sym, symbol_roles: roles, range, })
  }

  let sorted_edges = edges.copy()
  sorted_edges.sort_by(fn(a, b) { @facts.lex_compare(a.edge_id, b.edge_id) })
  for ed in sorted_edges {
    let is_ref_edge = match ed.rel_type {
      CALLS | DEPENDS_ON => true
      _ => false
    }
    if !is_ref_edge || !ed.provenance.is_authoritative_code() {
      continue
    }
    match ver_to_sym.get(ed.to_id) {
      None => continue
      Some(target_sym) => {
        let call_file = match ed.call_site_file {
          Some(f) => Some(f)
          None =>
            match defver_map.get(ed.from_id) {
              Some(src) =>
                match src.span {
                  Some(sp) => Some(sp.file_path)
                  None => None
                }
              None => None
            }
        }
        match call_file {
          None => continue
          Some(cf) => {
            let rel_path = if cf.has_prefix("/") {
              cf[1:].to_owned()
            } else {
              cf
            }
            let doc = match doc_map.get(rel_path) {
              Some(d) => d
              None => {
                let created : ScipDocument = {
                  language: "moonbit",
                  relative_path: rel_path,
                  position_encoding: 1,
                  symbols: [],
                  occurrences: [],
                }
                doc_map.set(rel_path, created)
                created
              }
            }
            let line = ed.call_site_line.unwrap_or(0)
            let col = ed.call_site_col.unwrap_or(0)
            doc.occurrences.push({
              symbol: target_sym,
              symbol_roles: scip_role_read_access,
              range: [line, col, col + 1],
            })
          }
        }
      }
    }
  }

  let doc_keys : Array[String] = []
  for k, _ in doc_map {
    doc_keys.push(k)
  }
  doc_keys.sort_by(@facts.lex_compare)

  let documents : Array[ScipDocument] = []
  for k in doc_keys {
    match doc_map.get(k) {
      Some(d) => {
        d.symbols.sort_by(fn(a, b) { @facts.lex_compare(a.symbol, b.symbol) })
        d.occurrences.sort_by(fn(a, b) {
          let lcmp = a.range[0].compare(b.range[0])
          if lcmp != 0 {
            lcmp
          } else {
            let ccmp = a.range[1].compare(b.range[1])
            if ccmp != 0 {
              ccmp
            } else {
              @facts.lex_compare(a.symbol, b.symbol)
            }
          }
        })
        documents.push(d)
      }
      None => ()
    }
  }

  {
    metadata: {
      version: 0,
      tool_info: {
        name: "moonbit-agentic-export",
        version: "1.0.0",
        arguments: ["export-scip", "--revision=" + revision],
      },
      project_root,
      text_document_encoding: 1,
    },
    documents,
  }
}

///|
/// Serialize a `ScipIndex` to canonical SCIP-compatible JSON.
pub fn ScipIndex::to_json_string(self : ScipIndex) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"documents\":[")
  for i = 0; i < self.documents.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let d = self.documents[i]
    sb.write_string("{\"language\":")
    sb.write_string(@facts.json_escape(d.language))
    sb.write_string(",\"occurrences\":[")
    for j = 0; j < d.occurrences.length(); j = j + 1 {
      if j > 0 {
        sb.write_char(',')
      }
      let o = d.occurrences[j]
      sb.write_string("{\"range\":[")
      for r = 0; r < o.range.length(); r = r + 1 {
        if r > 0 {
          sb.write_char(',')
        }
        sb.write_string(o.range[r].to_string())
      }
      sb.write_string("],\"symbol\":")
      sb.write_string(@facts.json_escape(o.symbol))
      sb.write_string(",\"symbol_roles\":")
      sb.write_string(o.symbol_roles.to_string())
      sb.write_char('}')
    }
    sb.write_string("],\"position_encoding\":")
    sb.write_string(d.position_encoding.to_string())
    sb.write_string(",\"relative_path\":")
    sb.write_string(@facts.json_escape(d.relative_path))
    sb.write_string(",\"symbols\":[")
    for j = 0; j < d.symbols.length(); j = j + 1 {
      if j > 0 {
        sb.write_char(',')
      }
      let s = d.symbols[j]
      sb.write_string("{\"display_name\":")
      sb.write_string(@facts.json_escape(s.display_name))
      sb.write_string(",\"documentation\":[")
      for k = 0; k < s.documentation.length(); k = k + 1 {
        if k > 0 {
          sb.write_char(',')
        }
        sb.write_string(@facts.json_escape(s.documentation[k]))
      }
      sb.write_string("],\"kind\":")
      sb.write_string(s.kind.to_string())
      match s.signature_documentation {
        Some(sd) => {
          sb.write_string(",\"signature_documentation\":{\"language\":")
          sb.write_string(@facts.json_escape(sd.language))
          sb.write_string(",\"text\":")
          sb.write_string(@facts.json_escape(sd.text))
          sb.write_char('}')
        }
        None => ()
      }
      sb.write_string(",\"symbol\":")
      sb.write_string(@facts.json_escape(s.symbol))
      sb.write_char('}')
    }
    sb.write_string("]}")
  }
  sb.write_string("],\"external_symbols\":[],\"metadata\":{\"project_root\":")
  sb.write_string(@facts.json_escape(self.metadata.project_root))
  sb.write_string(",\"text_document_encoding\":")
  sb.write_string(self.metadata.text_document_encoding.to_string())
  sb.write_string(",\"tool_info\":{\"arguments\":[")
  for i = 0; i < self.metadata.tool_info.arguments.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(@facts.json_escape(self.metadata.tool_info.arguments[i]))
  }
  sb.write_string("],\"name\":")
  sb.write_string(@facts.json_escape(self.metadata.tool_info.name))
  sb.write_string(",\"version\":")
  sb.write_string(@facts.json_escape(self.metadata.tool_info.version))
  sb.write_string("},\"version\":")
  sb.write_string(self.metadata.version.to_string())
  sb.write_string("}}")
  sb.to_string()
}

///|
fn pb_push_varint(buf : Array[Byte], v : Int32) -> Unit {
  let mut x = v.reinterpret_as_uint()
  for ;; {
    let b = (x & 0x7FU).to_byte()
    x = x >> 7
    if x != 0U {
      buf.push((b.to_int() | 0x80).to_byte())
    } else {
      buf.push(b)
      break
    }
  }
}

///|
fn pb_push_tag(buf : Array[Byte], field_num : Int32, wire_type : Int32) -> Unit {
  pb_push_varint(buf, (field_num << 3) | wire_type)
}

///|
fn pb_push_int(buf : Array[Byte], field_num : Int32, val : Int32) -> Unit {
  if val != 0 {
    pb_push_tag(buf, field_num, 0)
    pb_push_varint(buf, val)
  }
}

///|
fn pb_push_bytes(
  buf : Array[Byte],
  field_num : Int32,
  data : Array[Byte],
) -> Unit {
  if data.length() > 0 {
    pb_push_tag(buf, field_num, 2)
    pb_push_varint(buf, data.length())
    for b in data {
      buf.push(b)
    }
  }
}

///|
fn pb_push_str(buf : Array[Byte], field_num : Int32, s : String) -> Unit {
  if s.length() > 0 {
    let encoded = @utf8.encode(s)
    pb_push_tag(buf, field_num, 2)
    pb_push_varint(buf, encoded.length())
    for i = 0; i < encoded.length(); i = i + 1 {
      buf.push(encoded[i])
    }
  }
}

///|
/// Encode a `ScipIndex` into deterministic binary Proto3 `.scip` wire format
/// strictly matching `scip.proto` field numbers (with `Metadata` first for streaming).
pub fn encode_scip_protobuf(index : ScipIndex) -> Bytes {
  let out : Array[Byte] = []

  // Field 1: Metadata
  let ti_buf : Array[Byte] = []
  pb_push_str(ti_buf, 1, index.metadata.tool_info.name)
  pb_push_str(ti_buf, 2, index.metadata.tool_info.version)
  for a in index.metadata.tool_info.arguments {
    pb_push_str(ti_buf, 3, a)
  }
  let meta_buf : Array[Byte] = []
  pb_push_int(meta_buf, 1, index.metadata.version)
  pb_push_bytes(meta_buf, 2, ti_buf)
  pb_push_str(meta_buf, 3, index.metadata.project_root)
  pb_push_int(meta_buf, 4, index.metadata.text_document_encoding)
  pb_push_bytes(out, 1, meta_buf)

  // Field 2: repeated Document
  for doc in index.documents {
    let doc_buf : Array[Byte] = []
    pb_push_str(doc_buf, 1, doc.relative_path)
    for occ in doc.occurrences {
      let occ_buf : Array[Byte] = []
      let range_buf : Array[Byte] = []
      for r in occ.range {
        pb_push_varint(range_buf, r)
      }
      pb_push_bytes(occ_buf, 1, range_buf)
      pb_push_str(occ_buf, 2, occ.symbol)
      pb_push_int(occ_buf, 3, occ.symbol_roles)
      if occ.range.length() == 3 {
        let slr_buf : Array[Byte] = []
        pb_push_int(slr_buf, 1, occ.range[0])
        pb_push_int(slr_buf, 2, occ.range[1])
        pb_push_int(slr_buf, 3, occ.range[2])
        pb_push_bytes(occ_buf, 8, slr_buf)
      } else if occ.range.length() == 4 {
        let mlr_buf : Array[Byte] = []
        pb_push_int(mlr_buf, 1, occ.range[0])
        pb_push_int(mlr_buf, 2, occ.range[1])
        pb_push_int(mlr_buf, 3, occ.range[2])
        pb_push_int(mlr_buf, 4, occ.range[3])
        pb_push_bytes(occ_buf, 9, mlr_buf)
      }
      pb_push_bytes(doc_buf, 2, occ_buf)
    }
    for sym in doc.symbols {
      let sym_buf : Array[Byte] = []
      pb_push_str(sym_buf, 1, sym.symbol)
      for dline in sym.documentation {
        pb_push_str(sym_buf, 3, dline)
      }
      pb_push_int(sym_buf, 5, sym.kind)
      pb_push_str(sym_buf, 6, sym.display_name)
      match sym.signature_documentation {
        Some(sd) => {
          let sig_buf : Array[Byte] = []
          pb_push_str(sig_buf, 4, sd.language)
          pb_push_str(sig_buf, 5, sd.text)
          pb_push_bytes(sym_buf, 7, sig_buf)
        }
        None => ()
      }
      pb_push_bytes(doc_buf, 3, sym_buf)
    }
    pb_push_str(doc_buf, 4, doc.language)
    pb_push_int(doc_buf, 6, doc.position_encoding)
    pb_push_bytes(out, 2, doc_buf)
  }

  Bytes::from_array(out[:])
}

///|
/// Decoded Proto3 wire-format field for independent `.scip` binary verification.
#derive(Debug, Eq)
pub(all) enum PbFieldValue {
  Varint(Int64)
  LengthDelimited(Bytes)
}

///|
#derive(Debug, Eq)
pub(all) struct PbField {
  field_num : Int
  wire_type : Int
  value : PbFieldValue
}

///|
/// Independent minimal Proto3 wire-format decoder for verifying emitted `.scip` framing.
pub fn decode_scip_protobuf_fields(
  buf : Bytes,
) -> Array[PbField] raise @facts.FactError {
  let fields : Array[PbField] = []
  let n = buf.length()
  let mut i = 0
  let read_varint = fn() -> Int64 raise @facts.FactError {
    let mut shift = 0
    let mut val = 0L
    while true {
      if i >= n {
        raise @facts.FactError::ParseError("Truncated varint in protobuf stream")
      }
      let b = buf[i].to_int()
      i = i + 1
      val = val | ((b & 0x7F).to_int64() << shift)
      if (b & 0x80) == 0 {
        return val
      }
      shift = shift + 7
      if shift >= 64 {
        raise @facts.FactError::ParseError("Varint overflow in protobuf stream")
      }
    }
    val
  }
  while i < n {
    let tag = read_varint()
    let fnum = (tag >> 3).to_int()
    let wtype = (tag & 7L).to_int()
    if wtype == 0 {
      let v = read_varint()
      fields.push({ field_num: fnum, wire_type: wtype, value: Varint(v) })
    } else if wtype == 2 {
      let len = read_varint().to_int()
      if len < 0 || i + len > n {
        raise @facts.FactError::ParseError("Truncated length-delimited field in protobuf stream")
      }
      let start = i
      let payload = Bytes::makei(len, fn(k) { buf[start + k] })
      i = i + len
      fields.push({ field_num: fnum, wire_type: wtype, value: LengthDelimited(payload) })
    } else {
      raise @facts.FactError::ParseError("Unexpected protobuf wire type \{wtype} at offset \{i}")
    }
  }
  fields
}

///|
/// Export a SCIP index directly from a revision snapshot JSON (`{revision, entities, edges}`).
pub fn export_scip_index_from_snapshot(
  snapshot : Json,
  project_root~ : String = "file:///workspace",
  module_name~ : String = "ledgerflow",
  version~ : String = "0.1.0",
) -> ScipIndex raise @facts.FactError {
  match snapshot {
    Object(m) => {
      let rev = match m.get("revision") {
        Some(String(r)) => r
        _ => raise @facts.FactError::ParseError("Snapshot missing string 'revision'")
      }
      let ents : Array[@facts.EntityRecord] = []
      match m.get("entities") {
        Some(Array(arr)) =>
          for item in arr {
            ents.push(@facts.entity_from_json(item, "*"))
          }
        _ => ()
      }
      let edges : Array[@facts.EdgeRecord] = []
      match m.get("edges") {
        Some(Array(arr)) =>
          for item in arr {
            edges.push(@facts.edge_from_json(item))
          }
        _ => ()
      }
      export_scip_index(rev, ents, edges, project_root~, module_name~, version~)
    }
    _ => raise @facts.FactError::ParseError("Snapshot must be a JSON object")
  }
}
