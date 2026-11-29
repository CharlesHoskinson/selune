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
fn normalize_def_range(sp : @facts.SourceSpan, ident_len : Int32) -> Array[Int32] {
  let sl = if sp.start_line < 0 { 0 } else { sp.start_line }
  let sc = if sp.start_col < 0 { 0 } else { sp.start_col }
  let el = if sp.end_line < sl { sl } else { sp.end_line }
  let min_len = if ident_len > 0 { ident_len } else { 1 }
  if sl == el {
    let ec = if sp.end_col <= sc { sc + min_len } else { sp.end_col }
    [sl, sc, ec]
  } else {
    let ec = if sp.end_col < 0 { 0 } else { sp.end_col }
    [sl, sc, el, ec]
  }
}

///|
fn normalize_rel_path(raw : String) -> String {
  let mut p = raw
  while p.has_prefix("./") {
    p = p[2:].to_owned()
  }
  while p.has_prefix("/") {
    p = p[1:].to_owned()
  }
  p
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
  let ver_to_name : Map[String, String] = Map([])
  let logical_to_sym : Map[String, String] = Map([])
  let logical_to_name : Map[String, String] = Map([])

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
    ver_to_name.set(ver.entity_id, name)
    logical_to_sym.set(lid, sym)
    logical_to_name.set(lid, name)

    let sp : @facts.SourceSpan = match ver.span {
      Some(s) => s
      None =>
        match log_ent {
          Some(le) =>
            match le.span {
              Some(ls) => ls
              None =>
                {
                  file_path: "packages/\{ver.package_name}/lib.mbt",
                  start_line: 0,
                  start_col: 0,
                  end_line: 0,
                  end_col: if name.length() > 0 { name.length() } else { 1 },
                }
            }
          None =>
            {
              file_path: "packages/\{ver.package_name}/lib.mbt",
              start_line: 0,
              start_col: 0,
              end_line: 0,
              end_col: if name.length() > 0 { name.length() } else { 1 },
            }
        }
    }
    let rel_path = normalize_rel_path(sp.file_path)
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
    let range = normalize_def_range(sp, name.length())
    doc.occurrences.push({ symbol: sym, symbol_roles: roles, range, })
  }

  let ref_seen : Map[String, Bool] = Map([])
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
    let target_opt : (String, String)? = match ver_to_sym.get(ed.to_id) {
      Some(sym) => Some((sym, ver_to_name.get(ed.to_id).unwrap_or("")))
      None =>
        match logical_to_sym.get(ed.to_id) {
          Some(sym) => Some((sym, logical_to_name.get(ed.to_id).unwrap_or("")))
          None => None
        }
    }
    match target_opt {
      None => continue
      Some((target_sym, target_name)) => {
        let caller_span : @facts.SourceSpan? = match defver_map.get(ed.from_id) {
          Some(src) => src.span
          None =>
            match logical_map.get(ed.from_id) {
              Some(src) => src.span
              None => None
            }
        }
        let call_file = match ed.call_site_file {
          Some(f) if f.length() > 0 => Some(f)
          _ =>
            match caller_span {
              Some(sp) if sp.file_path.length() > 0 => Some(sp.file_path)
              _ => None
            }
        }
        let line_opt : Int32? = match ed.call_site_line {
          Some(l) if l >= 0 => Some(l)
          _ =>
            match caller_span {
              Some(sp) if sp.start_line >= 0 => Some(sp.start_line)
              _ => None
            }
        }
        match (call_file, line_opt) {
          (Some(cf), Some(line)) => {
            let rel_path = normalize_rel_path(cf)
            let col : Int32 = match ed.call_site_col {
              Some(c) if c >= 0 => c
              _ =>
                match caller_span {
                  Some(sp) if sp.start_col >= 0 => sp.start_col
                  _ => 0
                }
            }
            let ident_len : Int32 = if target_name.length() > 0 {
              target_name.length()
            } else {
              1
            }
            let end_col = col + ident_len
            let dedup_key = "\{rel_path}|\{target_sym}|\{line}|\{col}|\{end_col}"
            if ref_seen.contains(dedup_key) {
              continue
            }
            ref_seen.set(dedup_key, true)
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
            doc.occurrences.push({
              symbol: target_sym,
              symbol_roles: scip_role_read_access,
              range: [line, col, end_col],
            })
          }
          _ => continue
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

///|
/// Resolved SCIP occurrence location returned by SCIP index consumer queries.
#derive(Debug, Eq)
pub(all) struct ScipLocation {
  relative_path : String
  range : Array[Int32]
  symbol : String
  symbol_roles : Int32
}

///|
/// Enriched symbol search / hover entry resolved from a SCIP index.
#derive(Debug, Eq)
pub(all) struct ScipSymbolMatch {
  relative_path : String
  symbol : String
  display_name : String
  kind : Int32
  signature : String?
  documentation : Array[String]
  definition_range : Array[Int32]?
}

///|
/// Aggregate statistics over a parsed SCIP index.
#derive(Debug, Eq)
pub(all) struct ScipIndexSummary {
  tool_name : String
  tool_version : String
  project_root : String
  document_count : Int
  symbol_count : Int
  occurrence_count : Int
  definition_count : Int
  reference_count : Int
}

///|
fn json_field_str(m : Map[String, Json], key : String, dflt : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => dflt
  }
}

///|
fn json_field_i32(m : Map[String, Json], key : String, dflt : Int32) -> Int32 {
  match m.get(key) {
    Some(Number(d, ..)) => d.to_int()
    _ => dflt
  }
}

///|
fn parse_scip_range_json(m : Map[String, Json]) -> Array[Int32] {
  let out : Array[Int32] = []
  match m.get("range") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Number(d, ..) => out.push(d.to_int())
          _ => ()
        }
      }
    _ => ()
  }
  if out.length() >= 3 {
    return out
  }
  match m.get("single_line_range") {
    Some(Object(slr)) =>
      return [
        json_field_i32(slr, "line", 0),
        json_field_i32(slr, "start_character", 0),
        json_field_i32(slr, "end_character", 0),
      ]
    _ => ()
  }
  match m.get("multi_line_range") {
    Some(Object(mlr)) =>
      return [
        json_field_i32(mlr, "start_line", 0),
        json_field_i32(mlr, "start_character", 0),
        json_field_i32(mlr, "end_line", 0),
        json_field_i32(mlr, "end_character", 0),
      ]
    _ => ()
  }
  out
}

///|
/// Parse a SCIP JSON value into a typed `ScipIndex`.
pub fn parse_scip_index_json(j : Json) -> ScipIndex raise @facts.FactError {
  let root = match j {
    Object(m) => m
    _ => raise @facts.FactError::ParseError("SCIP JSON root must be an object")
  }
  let meta_map : Map[String, Json] = match root.get("metadata") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let ti_map : Map[String, Json] = match meta_map.get("tool_info") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let ti_args : Array[String] = []
  match ti_map.get("arguments") {
    Some(Array(arr)) =>
      for a in arr {
        match a {
          String(s) => ti_args.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  let metadata : ScipMetadata = {
    version: json_field_i32(meta_map, "version", 0),
    tool_info: {
      name: json_field_str(ti_map, "name", ""),
      version: json_field_str(ti_map, "version", ""),
      arguments: ti_args,
    },
    project_root: json_field_str(meta_map, "project_root", ""),
    text_document_encoding: json_field_i32(meta_map, "text_document_encoding", 1),
  }

  let documents : Array[ScipDocument] = []
  match root.get("documents") {
    Some(Array(doc_arr)) =>
      for d_json in doc_arr {
        match d_json {
          Object(dm) => {
            let symbols : Array[ScipSymbolInfo] = []
            match dm.get("symbols") {
              Some(Array(sym_arr)) =>
                for s_json in sym_arr {
                  match s_json {
                    Object(sm) => {
                      let docs_list : Array[String] = []
                      match sm.get("documentation") {
                        Some(Array(da)) =>
                          for dl in da {
                            match dl {
                              String(s) => docs_list.push(s)
                              _ => ()
                            }
                          }
                        _ => ()
                      }
                      let sig_doc : ScipSignature? = match
                        sm.get("signature_documentation") {
                        Some(Object(sdm)) => {
                          let txt = json_field_str(sdm, "text", "")
                          let lang = json_field_str(sdm, "language", "moonbit")
                          if txt.length() > 0 {
                            Some({ language: lang, text: txt })
                          } else {
                            None
                          }
                        }
                        _ => None
                      }
                      symbols.push({
                        symbol: json_field_str(sm, "symbol", ""),
                        documentation: docs_list,
                        kind: json_field_i32(sm, "kind", 0),
                        display_name: json_field_str(sm, "display_name", ""),
                        signature_documentation: sig_doc,
                      })
                    }
                    _ => ()
                  }
                }
              _ => ()
            }

            let occurrences : Array[ScipOccurrence] = []
            match dm.get("occurrences") {
              Some(Array(occ_arr)) =>
                for o_json in occ_arr {
                  match o_json {
                    Object(om) => {
                      let rng = parse_scip_range_json(om)
                      occurrences.push({
                        symbol: json_field_str(om, "symbol", ""),
                        symbol_roles: json_field_i32(om, "symbol_roles", 0),
                        range: rng,
                      })
                    }
                    _ => ()
                  }
                }
              _ => ()
            }

            documents.push({
              language: json_field_str(dm, "language", "moonbit"),
              relative_path: normalize_rel_path(
                json_field_str(dm, "relative_path", ""),
              ),
              position_encoding: json_field_i32(dm, "position_encoding", 1),
              symbols,
              occurrences,
            })
          }
          _ => ()
        }
      }
    _ => ()
  }
  { metadata, documents }
}

///|
/// Parse a `.scip.json` string into a typed `ScipIndex`.
pub fn parse_scip_json(text : String) -> ScipIndex raise @facts.FactError {
  let j = @json.parse(text) catch {
    err => raise @facts.FactError::ParseError("Invalid SCIP JSON: \{err}")
  }
  parse_scip_index_json(j)
}

///|
fn decode_packed_varints_i32(buf : Bytes) -> Array[Int32] raise @facts.FactError {
  let out : Array[Int32] = []
  let n = buf.length()
  let mut i = 0
  while i < n {
    let mut shift = 0
    let mut val = 0L
    while true {
      if i >= n {
        raise @facts.FactError::ParseError(
          "Truncated packed varint in SCIP range",
        )
      }
      let b = buf[i].to_int()
      i = i + 1
      val = val | ((b & 0x7F).to_int64() << shift)
      if (b & 0x80) == 0 {
        out.push(val.to_int())
        break
      }
      shift = shift + 7
      if shift >= 64 {
        raise @facts.FactError::ParseError("Packed varint overflow in SCIP range")
      }
    }
  }
  out
}

///|
/// Decode a binary Proto3 `.scip` file into a typed queryable `ScipIndex`.
pub fn decode_scip_protobuf(buf : Bytes) -> ScipIndex raise @facts.FactError {
  let top = decode_scip_protobuf_fields(buf)
  let mut meta_version : Int32 = 0
  let mut tool_name = ""
  let mut tool_version = ""
  let tool_args : Array[String] = []
  let mut project_root = ""
  let mut text_enc : Int32 = 1
  let documents : Array[ScipDocument] = []

  for f in top {
    if f.field_num == 1 {
      match f.value {
        LengthDelimited(meta_bytes) => {
          let mfields = decode_scip_protobuf_fields(meta_bytes)
          for mf in mfields {
            if mf.field_num == 1 {
              match mf.value {
                Varint(v) => meta_version = v.to_int()
                _ => ()
              }
            } else if mf.field_num == 2 {
              match mf.value {
                LengthDelimited(ti_bytes) => {
                  let tfields = decode_scip_protobuf_fields(ti_bytes)
                  for tf in tfields {
                    match (tf.field_num, tf.value) {
                      (1, LengthDelimited(b)) => tool_name = @utf8.decode_lossy(b)
                      (2, LengthDelimited(b)) => tool_version = @utf8.decode_lossy(b)
                      (3, LengthDelimited(b)) => tool_args.push(@utf8.decode_lossy(b))
                      _ => ()
                    }
                  }
                }
                _ => ()
              }
            } else if mf.field_num == 3 {
              match mf.value {
                LengthDelimited(b) => project_root = @utf8.decode_lossy(b)
                _ => ()
              }
            } else if mf.field_num == 4 {
              match mf.value {
                Varint(v) => text_enc = v.to_int()
                _ => ()
              }
            }
          }
        }
        _ => ()
      }
    } else if f.field_num == 2 {
      match f.value {
        LengthDelimited(doc_bytes) => {
          let dfields = decode_scip_protobuf_fields(doc_bytes)
          let mut rel_path = ""
          let mut lang = "moonbit"
          let mut pos_enc : Int32 = 1
          let occurrences : Array[ScipOccurrence] = []
          let symbols : Array[ScipSymbolInfo] = []
          for df in dfields {
            if df.field_num == 1 {
              match df.value {
                LengthDelimited(b) => rel_path = normalize_rel_path(@utf8.decode_lossy(b))
                _ => ()
              }
            } else if df.field_num == 2 {
              match df.value {
                LengthDelimited(occ_bytes) => {
                  let ofields = decode_scip_protobuf_fields(occ_bytes)
                  let mut rng : Array[Int32] = []
                  let mut slr : Array[Int32] = []
                  let mut mlr : Array[Int32] = []
                  let mut sym = ""
                  let mut roles : Int32 = 0
                  for of in ofields {
                    match (of.field_num, of.value) {
                      (1, LengthDelimited(rb)) => {
                        let vals = decode_packed_varints_i32(rb)
                        for v in vals {
                          rng.push(v)
                        }
                      }
                      (1, Varint(v)) => rng.push(v.to_int())
                      (2, LengthDelimited(b)) => sym = @utf8.decode_lossy(b)
                      (3, Varint(v)) => roles = v.to_int()
                      (8, LengthDelimited(sb)) => {
                        let mut l : Int32 = 0
                        let mut sc : Int32 = 0
                        let mut ec : Int32 = 0
                        for sf in decode_scip_protobuf_fields(sb) {
                          match (sf.field_num, sf.value) {
                            (1, Varint(v)) => l = v.to_int()
                            (2, Varint(v)) => sc = v.to_int()
                            (3, Varint(v)) => ec = v.to_int()
                            _ => ()
                          }
                        }
                        slr = [l, sc, ec]
                      }
                      (9, LengthDelimited(mb)) => {
                        let mut sl : Int32 = 0
                        let mut sc : Int32 = 0
                        let mut el : Int32 = 0
                        let mut ec : Int32 = 0
                        for mf in decode_scip_protobuf_fields(mb) {
                          match (mf.field_num, mf.value) {
                            (1, Varint(v)) => sl = v.to_int()
                            (2, Varint(v)) => sc = v.to_int()
                            (3, Varint(v)) => el = v.to_int()
                            (4, Varint(v)) => ec = v.to_int()
                            _ => ()
                          }
                        }
                        mlr = [sl, sc, el, ec]
                      }
                      _ => ()
                    }
                  }
                  if rng.length() < 3 {
                    if slr.length() == 3 {
                      rng = slr
                    } else if mlr.length() == 4 {
                      rng = mlr
                    }
                  }
                  occurrences.push({ symbol: sym, symbol_roles: roles, range: rng })
                }
                _ => ()
              }
            } else if df.field_num == 3 {
              match df.value {
                LengthDelimited(sym_bytes) => {
                  let sfields = decode_scip_protobuf_fields(sym_bytes)
                  let mut sym = ""
                  let docs_list : Array[String] = []
                  let mut kind : Int32 = 0
                  let mut display_name = ""
                  let mut sig_doc : ScipSignature? = None
                  for sf in sfields {
                    match (sf.field_num, sf.value) {
                      (1, LengthDelimited(b)) => sym = @utf8.decode_lossy(b)
                      (3, LengthDelimited(b)) => docs_list.push(@utf8.decode_lossy(b))
                      (5, Varint(v)) => kind = v.to_int()
                      (6, LengthDelimited(b)) => display_name = @utf8.decode_lossy(b)
                      (7, LengthDelimited(sig_bytes)) => {
                        let mut slang = "moonbit"
                        let mut stext = ""
                        for sgf in decode_scip_protobuf_fields(sig_bytes) {
                          match (sgf.field_num, sgf.value) {
                            (4, LengthDelimited(b)) => slang = @utf8.decode_lossy(b)
                            (5, LengthDelimited(b)) => stext = @utf8.decode_lossy(b)
                            _ => ()
                          }
                        }
                        if stext.length() > 0 {
                          sig_doc = Some({ language: slang, text: stext })
                        }
                      }
                      _ => ()
                    }
                  }
                  symbols.push({
                    symbol: sym,
                    documentation: docs_list,
                    kind,
                    display_name,
                    signature_documentation: sig_doc,
                  })
                }
                _ => ()
              }
            } else if df.field_num == 4 {
              match df.value {
                LengthDelimited(b) => lang = @utf8.decode_lossy(b)
                _ => ()
              }
            } else if df.field_num == 6 {
              match df.value {
                Varint(v) => pos_enc = v.to_int()
                _ => ()
              }
            }
          }
          documents.push({
            language: lang,
            relative_path: rel_path,
            position_encoding: pos_enc,
            symbols,
            occurrences,
          })
        }
        _ => ()
      }
    }
  }

  {
    metadata: {
      version: meta_version,
      tool_info: {
        name: tool_name,
        version: tool_version,
        arguments: tool_args,
      },
      project_root,
      text_document_encoding: text_enc,
    },
    documents,
  }
}

///|
fn scip_range_bounds(range : Array[Int32]) -> (Int32, Int32, Int32, Int32)? {
  if range.length() == 3 {
    Some((range[0], range[1], range[0], range[2]))
  } else if range.length() >= 4 {
    Some((range[0], range[1], range[2], range[3]))
  } else {
    None
  }
}

///|
fn scip_range_match_score(
  range : Array[Int32],
  line : Int32,
  col : Int32,
) -> (Int, Int32, Int32)? {
  match scip_range_bounds(range) {
    None => None
    Some((sl, sc, el, ec)) => {
      if line < sl || line > el {
        return None
      }
      if line == sl && col < sc {
        return None
      }
      if line == el && col > ec {
        return None
      }
      // Prefer strict interior hits (col < ec) over right-edge boundary hits (col == ec),
      // and prefer narrower spans (so an inner call ref beats an enclosing function def).
      let boundary_penalty = if line == el && col == ec && !(sl == el && sc == ec) {
        1
      } else {
        0
      }
      let line_span = el - sl
      let col_span = if sl == el { ec - sc } else { 1000000 }
      Some((boundary_penalty, line_span, col_span))
    }
  }
}

///|
fn compare_scip_locations(a : ScipLocation, b : ScipLocation) -> Int {
  let pcmp = @facts.lex_compare(a.relative_path, b.relative_path)
  if pcmp != 0 {
    return pcmp
  }
  let al = if a.range.length() > 0 { a.range[0] } else { 0 }
  let bl = if b.range.length() > 0 { b.range[0] } else { 0 }
  if al != bl {
    return al.compare(bl)
  }
  let ac = if a.range.length() > 1 { a.range[1] } else { 0 }
  let bc = if b.range.length() > 1 { b.range[1] } else { 0 }
  if ac != bc {
    return ac.compare(bc)
  }
  @facts.lex_compare(a.symbol, b.symbol)
}

///|
/// Look up definition location(s) for an exact SCIP symbol or display name.
pub fn lookup_definition(
  index : ScipIndex,
  symbol_or_name : String,
) -> Array[ScipLocation] {
  let exact : Array[ScipLocation] = []
  let by_name : Array[ScipLocation] = []
  let matched_symbols : Map[String, Bool] = Map([])
  for doc in index.documents {
    for sym in doc.symbols {
      if sym.symbol == symbol_or_name || sym.display_name == symbol_or_name {
        matched_symbols.set(sym.symbol, true)
      }
    }
  }
  for doc in index.documents {
    for occ in doc.occurrences {
      if (occ.symbol_roles & scip_role_definition) != 0 {
        if occ.symbol == symbol_or_name {
          exact.push({
            relative_path: doc.relative_path,
            range: occ.range,
            symbol: occ.symbol,
            symbol_roles: occ.symbol_roles,
          })
        } else if matched_symbols.contains(occ.symbol) {
          by_name.push({
            relative_path: doc.relative_path,
            range: occ.range,
            symbol: occ.symbol,
            symbol_roles: occ.symbol_roles,
          })
        }
      }
    }
  }
  let out = if exact.length() > 0 { exact } else { by_name }
  out.sort_by(compare_scip_locations)
  out
}

///|
/// Resolve the symbol under `(relative_path, line, col)` to its symbol info and definition location.
pub fn lookup_definition_at(
  index : ScipIndex,
  relative_path : String,
  line : Int32,
  col : Int32,
) -> (ScipSymbolMatch, ScipLocation)? {
  let target_path = normalize_rel_path(relative_path)
  let mut best_occ : ScipOccurrence? = None
  let mut best_score : (Int, Int32, Int32)? = None
  for doc in index.documents {
    if normalize_rel_path(doc.relative_path) != target_path {
      continue
    }
    for occ in doc.occurrences {
      match scip_range_match_score(occ.range, line, col) {
        Some(sc) => {
          let better = match best_score {
            None => true
            Some(prev) =>
              sc.0 < prev.0 ||
              (sc.0 == prev.0 && sc.1 < prev.1) ||
              (sc.0 == prev.0 && sc.1 == prev.1 && sc.2 < prev.2)
          }
          if better {
            best_score = Some(sc)
            best_occ = Some(occ)
          }
        }
        None => ()
      }
    }
  }
  let occ = match best_occ {
    Some(o) => o
    None => return None
  }
  let defs = lookup_definition(index, occ.symbol)
  let def_loc = if defs.length() > 0 {
    defs[0]
  } else {
    {
      relative_path: target_path,
      range: occ.range,
      symbol: occ.symbol,
      symbol_roles: occ.symbol_roles,
    }
  }
  for doc in index.documents {
    for sym in doc.symbols {
      if sym.symbol == occ.symbol {
        let sig_text = match sym.signature_documentation {
          Some(sd) => Some(sd.text)
          None => None
        }
        let info : ScipSymbolMatch = {
          relative_path: def_loc.relative_path,
          symbol: sym.symbol,
          display_name: sym.display_name,
          kind: sym.kind,
          signature: sig_text,
          documentation: sym.documentation,
          definition_range: Some(def_loc.range),
        }
        return Some((info, def_loc))
      }
    }
  }
  let fallback : ScipSymbolMatch = {
    relative_path: def_loc.relative_path,
    symbol: occ.symbol,
    display_name: occ.symbol,
    kind: 0,
    signature: None,
    documentation: [],
    definition_range: Some(def_loc.range),
  }
  Some((fallback, def_loc))
}

///|
/// Find all reference occurrences (and optionally definitions) for a SCIP symbol or display name.
pub fn find_references(
  index : ScipIndex,
  symbol_or_name : String,
  include_declaration~ : Bool = false,
) -> Array[ScipLocation] {
  let target_syms : Map[String, Bool] = Map([])
  target_syms.set(symbol_or_name, true)
  for doc in index.documents {
    for sym in doc.symbols {
      if sym.display_name == symbol_or_name {
        target_syms.set(sym.symbol, true)
      }
    }
  }
  let refs : Array[ScipLocation] = []
  for doc in index.documents {
    for occ in doc.occurrences {
      if !target_syms.contains(occ.symbol) {
        continue
      }
      let is_def = (occ.symbol_roles & scip_role_definition) != 0
      if !is_def || include_declaration {
        refs.push({
          relative_path: doc.relative_path,
          range: occ.range,
          symbol: occ.symbol,
          symbol_roles: occ.symbol_roles,
        })
      }
    }
  }
  refs.sort_by(compare_scip_locations)
  refs
}

///|
/// Case-insensitive substring search across all symbols in a SCIP index.
pub fn search_symbols(
  index : ScipIndex,
  query : String,
) -> Array[ScipSymbolMatch] {
  let q = query.to_lower()
  let matches : Array[ScipSymbolMatch] = []
  for doc in index.documents {
    let def_ranges : Map[String, Array[Int32]] = Map([])
    for occ in doc.occurrences {
      if (occ.symbol_roles & scip_role_definition) != 0 &&
        !def_ranges.contains(occ.symbol) {
        def_ranges.set(occ.symbol, occ.range)
      }
    }
    for sym in doc.symbols {
      let sig_text = match sym.signature_documentation {
        Some(sd) => Some(sd.text)
        None => None
      }
      let sig_hit = match sig_text {
        Some(st) => st.to_lower().contains(q)
        None => false
      }
      let hit = if q.length() == 0 {
        true
      } else {
        sym.display_name.to_lower().contains(q) ||
        sym.symbol.to_lower().contains(q) ||
        sig_hit
      }
      if hit {
        matches.push({
          relative_path: doc.relative_path,
          symbol: sym.symbol,
          display_name: sym.display_name,
          kind: sym.kind,
          signature: sig_text,
          documentation: sym.documentation,
          definition_range: def_ranges.get(sym.symbol),
        })
      }
    }
  }
  matches.sort_by(fn(a, b) { @facts.lex_compare(a.symbol, b.symbol) })
  matches
}

///|
/// Summarize a SCIP index's metadata and document/symbol/occurrence counts.
pub fn summarize_scip_index(index : ScipIndex) -> ScipIndexSummary {
  let mut symbol_count = 0
  let mut occurrence_count = 0
  let mut definition_count = 0
  let mut reference_count = 0
  for doc in index.documents {
    symbol_count = symbol_count + doc.symbols.length()
    for occ in doc.occurrences {
      occurrence_count = occurrence_count + 1
      if (occ.symbol_roles & scip_role_definition) != 0 {
        definition_count = definition_count + 1
      } else {
        reference_count = reference_count + 1
      }
    }
  }
  {
    tool_name: index.metadata.tool_info.name,
    tool_version: index.metadata.tool_info.version,
    project_root: index.metadata.project_root,
    document_count: index.documents.length(),
    symbol_count,
    occurrence_count,
    definition_count,
    reference_count,
  }
}
