///|
/// Pure MoonBit OGS 1.1.0 Exporter (P0-19) with Indentation YAML Parser + Validator,
/// and SCIP Code-Intelligence JSON + Deterministic Proto3 Wire-Format Encoder.

///|
let ogs_schema_uri : String = "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json"

///|
fn strip_nulls_for_ogs(j : Json) -> Json {
  match j {
    Object(m) => {
      let out : Map[String, Json] = Map([])
      m.each((k, v) => {
        match v {
          Null => ()
          _ => out[k] = strip_nulls_for_ogs(v)
        }
      })
      Json::object(out)
    }
    Array(arr) => {
      let out : Array[Json] = []
      for item in arr {
        match item {
          Null => ()
          _ => out.push(strip_nulls_for_ogs(item))
        }
      }
      Json::array(out)
    }
    _ => j
  }
}

///|
fn check_ogs_no_nulls(j : Json, path : String, errors : Array[String]) -> Unit {
  match j {
    Null => errors.push("\{path}: null value forbidden inside OGS custom data")
    Object(m) =>
      m.each((k, v) => check_ogs_no_nulls(v, "\{path}.\{k}", errors))
    Array(arr) =>
      for i = 0; i < arr.length(); i = i + 1 {
        check_ogs_no_nulls(arr[i], "\{path}[\{i}]", errors)
      }
    _ => ()
  }
}

///|
pub fn validate_ogs_document(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let allowed_root = [
    "schema",
    "version",
    "id",
    "name",
    "description",
    "nodes",
    "relationships",
    "extensions",
  ]
  let root_m = match doc {
    Object(m) => m
    _ => return ["$: OGS document root must be a JSON object"]
  }
  for req in ["schema", "version", "id"] {
    match jget_str(doc, req) {
      Some(s) =>
        if s.trim().is_empty() {
          errors.push("$.\{req}: required non-empty string missing")
        }
      None => errors.push("$.\{req}: required non-empty string missing")
    }
  }
  root_m.each((k, _v) => {
    if !array_contains_str(allowed_root, k) {
      errors.push("$: additional root property forbidden by OGS 1.1.0: \{k}")
    }
  })
  let nodes_opt = match root_m.get("nodes") {
    Some(Object(nm)) => Some(nm)
    Some(_) => {
      errors.push("$.nodes: must be an object keyed by node id")
      None
    }
    None => None
  }
  match root_m.get("relationships") {
    Some(Object(rm)) =>
      rm.each((rid, rel) => {
        let rtype = ascii_lower(jget_str_or(rel, "type", ""))
        if rtype == "proves" || rtype == "verifies" {
          errors.push(
            "$.relationships.\{rid}: unqualified '\{rtype}' relationship forbidden",
          )
        }
        match nodes_opt {
          Some(nm) =>
            for ek in ["from", "to"] {
              match jget(rel, ek) {
                Some(eobj) =>
                  match jget_str(eobj, "node") {
                    Some(nn) =>
                      if nm.get(nn) is None {
                        errors.push(
                          "$.relationships.\{rid}.\{ek}.node: unknown node '\{nn}'",
                        )
                      }
                    None => ()
                  }
                None => ()
              }
            }
          None => ()
        }
      })
    Some(_) => errors.push("$.relationships: must be an object keyed by relationship id")
    None => ()
  }
  match root_m.get("extensions") {
    Some(ext) =>
      match jget(ext, "custom") {
        Some(cust) => check_ogs_no_nulls(cust, "$.extensions.custom", errors)
        None => ()
      }
    None => ()
  }
  errors
}

///|
/// Clean indentation-based YAML subset parser for `schemas/moonbit-agentic.ogs.yaml`.
/// Handles mappings, sequences (`- item`), folded multiline scalars, quotes, bools, ints.
fn parse_yaml_scalar(raw : String) -> Json {
  let s = raw.trim().to_owned()
  if s.is_empty() || s == "null" || s == "~" {
    return jnull()
  }
  if s == "true" {
    return jbool(true)
  }
  if s == "false" {
    return jbool(false)
  }
  if s == "[]" {
    return jarr([])
  }
  if s == "{}" {
    return jobj([])
  }
  if s.length() >= 2 && s.has_prefix("'") && s.has_suffix("'") {
    return jstr(str_replace_all(substr(s, 1, s.length() - 1), "''", "'"))
  }
  if s.length() >= 2 && s.has_prefix("\"") && s.has_suffix("\"") {
    match parse_json_str(s) {
      Ok(j) => return j
      Err(_) => return jstr(substr(s, 1, s.length() - 1))
    }
  }
  match parse_int_opt(s) {
    Some(n) => return jint(n)
    None => ()
  }
  jstr(s)
}

///|
fn count_leading_spaces(s : String) -> Int {
  let mut i = 0
  while i < s.length() && s[i] == ' ' {
    i = i + 1
  }
  i
}

///|
fn find_yaml_colon(trimmed : String) -> Int {
  let mut in_sq = false
  let mut in_dq = false
  let n = trimmed.length()
  for i = 0; i < n; i = i + 1 {
    let ch = trimmed[i]
    if in_sq {
      if ch == '\'' { in_sq = false }
    } else if in_dq {
      if ch == '\\' && i + 1 < n {
        continue
      }
      if ch == '"' { in_dq = false }
    } else if ch == '\'' {
      in_sq = true
    } else if ch == '"' {
      in_dq = true
    } else if ch == ':' && (i + 1 == n || trimmed[i + 1] == ' ') {
      return i
    }
  }
  -1
}

///|
pub fn parse_simple_yaml(text : String) -> Result[Json, String] {
  let raw_lines = split_lines(text)
  let lines : Array[(Int, String)] = []
  for rl in raw_lines {
    let ind = count_leading_spaces(rl)
    let tr = substr(rl, ind, rl.length()).trim_end().to_owned()
    if tr.is_empty() || tr.has_prefix("#") {
      continue
    }
    lines.push((ind, tr))
  }
  let pos : Ref[Int] = { val: 0 }

  fn parse_node(min_indent : Int) -> Json {
    if pos.val >= lines.length() {
      return jnull()
    }
    let (ind, content) = lines[pos.val]
    if ind < min_indent {
      return jnull()
    }
    if content.has_prefix("- ") || content == "-" {
      let arr : Array[Json] = []
      while pos.val < lines.length() {
        let (li, lc) = lines[pos.val]
        if li != ind || !(lc.has_prefix("- ") || lc == "-") {
          break
        }
        let rest = if lc.length() > 2 {
          substr(lc, 2, lc.length()).trim().to_owned()
        } else {
          ""
        }
        pos.val = pos.val + 1
        if rest.is_empty() {
          arr.push(parse_node(ind + 1))
        } else {
          // Check if rest is a `key: val` mapping inside a sequence item
          let cidx = find_yaml_colon(rest)
          if cidx > 0 {
            let item_m : Map[String, Json] = Map([])
            let k0 = substr(rest, 0, cidx).trim().to_owned()
            let v0 = substr(rest, cidx + 1, rest.length()).trim().to_owned()
            if v0.is_empty() {
              item_m[k0] = parse_node(ind + 2)
            } else {
              item_m[k0] = parse_yaml_scalar(v0)
            }
            while pos.val < lines.length() && lines[pos.val].0 >= ind + 2 {
              let (si, sc) = lines[pos.val]
              let sc_c = find_yaml_colon(sc)
              if sc_c <= 0 {
                break
              }
              let sk = substr(sc, 0, sc_c).trim().to_owned()
              let sv = substr(sc, sc_c + 1, sc.length()).trim().to_owned()
              pos.val = pos.val + 1
              if sv.is_empty() {
                item_m[sk] = parse_node(si + 1)
              } else {
                item_m[sk] = parse_yaml_scalar(sv)
              }
            }
            arr.push(Json::object(item_m))
          } else {
            // Collect folded continuation lines indented deeper than `- `
            let parts : Array[String] = [rest]
            while pos.val < lines.length() &&
              lines[pos.val].0 > ind &&
              !lines[pos.val].1.has_prefix("- ") &&
              find_yaml_colon(lines[pos.val].1) < 0 {
              parts.push(lines[pos.val].1)
              pos.val = pos.val + 1
            }
            arr.push(parse_yaml_scalar(join_strings(parts, " ")))
          }
        }
      }
      return Json::array(arr)
    }

    // Mapping at `ind`
    let m : Map[String, Json] = Map([])
    while pos.val < lines.length() {
      let (li, lc) = lines[pos.val]
      if li != ind {
        break
      }
      if lc.has_prefix("- ") || lc == "-" {
        break
      }
      let cidx = find_yaml_colon(lc)
      if cidx <= 0 {
        pos.val = pos.val + 1
        continue
      }
      let mut key = substr(lc, 0, cidx).trim().to_owned()
      if key.length() >= 2 &&
        ((key.has_prefix("\"") && key.has_suffix("\"")) ||
        (key.has_prefix("'") && key.has_suffix("'"))) {
        key = substr(key, 1, key.length() - 1)
      }
      let val_raw = substr(lc, cidx + 1, lc.length()).trim().to_owned()
      pos.val = pos.val + 1
      if val_raw.is_empty() {
        if pos.val < lines.length() && lines[pos.val].0 > ind {
          m[key] = parse_node(lines[pos.val].0)
        } else if pos.val < lines.length() &&
          lines[pos.val].0 == ind &&
          (lines[pos.val].1.has_prefix("- ") || lines[pos.val].1 == "-") {
          // PyYAML emits sequence items at same indent as parent mapping key!
          m[key] = parse_node(ind)
        } else {
          m[key] = jnull()
        }
      } else if val_raw == ">" || val_raw == "|" || val_raw == ">-" || val_raw == "|-" {
        let block_parts : Array[String] = []
        while pos.val < lines.length() && lines[pos.val].0 > ind {
          block_parts.push(lines[pos.val].1)
          pos.val = pos.val + 1
        }
        let sep = if val_raw.has_prefix("|") { "\n" } else { " " }
        m[key] = jstr(join_strings(block_parts, sep))
      } else {
        // Folded plain scalar continuation lines (e.g. `description: Generated Neo4j...\n  moonbit-source-facts/1...`)
        let parts : Array[String] = [val_raw]
        while pos.val < lines.length() &&
          lines[pos.val].0 > ind &&
          !lines[pos.val].1.has_prefix("- ") &&
          find_yaml_colon(lines[pos.val].1) < 0 {
          parts.push(lines[pos.val].1)
          pos.val = pos.val + 1
        }
        if parts.length() == 1 {
          m[key] = parse_yaml_scalar(val_raw)
        } else {
          m[key] = parse_yaml_scalar(join_strings(parts, " "))
        }
      }
    }
    Json::object(m)
  }

  Ok(parse_node(0))
}

///|
pub fn cmd_export_ogs(
  repo : String,
  revision : String?,
  out_path : String?,
  module_filter? : String? = None,
) -> Result[Json, String] {
  let snap_meta = match load_or_publish_snapshot(repo, revision~, module_filter~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rev = jget_str_or(snap_meta, "revision", "")
  let tc_digest = jget_str_or(snap_meta, "toolchain_digest", "")
  let manifest_digest = match jget(snap_meta, "manifest") {
    Some(m) => jget_str_or(m, "manifest_digest", "")
    None => ""
  }
  let store_snap = match load_revision_store_snapshot(repo, snap_meta) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let model_path = path_join(discover_platform_root(), "schemas/moonbit-agentic.ogs.yaml")
  let base_model = match read_file_str(model_path) {
    Ok(y) =>
      match parse_simple_yaml(y) {
        Ok(j) => j
        Err(e) => return Err("Failed to parse OGS base model: \{e}")
      }
    Err(e) => return Err("Canonical OGS 1.1.0 model not found: \{model_path} (\{e})")
  }

  let entities = jget_arr(store_snap, "entities")
  let edges = jget_arr(store_snap, "edges")
  for edge in edges {
    let rt = ascii_lower(jget_str_or(edge, "rel_type", ""))
    if rt == "proves" || rt == "verifies" {
      return Err("Forbidden unqualified relationship in OGS export: \{rt}")
    }
  }

  let doc_m : Map[String, Json] = Map([])
  match base_model {
    Object(m) => m.each((k, v) => doc_m[k] = v)
    _ => return Err("Invalid OGS 1.1.0 base model")
  }
  doc_m["schema"] = jstr(ogs_schema_uri)
  if jget_str(Json::object(doc_m), "version") is None {
    doc_m["version"] = jstr("1.1.0")
  }
  if jget_str(Json::object(doc_m), "id") is None {
    doc_m["id"] = jstr("moonbit-agentic-source-facts")
  }
  let exts_m : Map[String, Json] = Map([])
  match doc_m.get("extensions") {
    Some(Object(em)) => em.each((k, v) => exts_m[k] = v)
    _ => ()
  }
  let cust_m : Map[String, Json] = Map([])
  match exts_m.get("custom") {
    Some(Object(cm)) => cm.each((k, v) => cust_m[k] = v)
    _ => ()
  }
  cust_m["moonbit-agentic-snapshot"] = strip_nulls_for_ogs(
    jobj([
      ("source_schema", jstr("moonbit-source-facts/1")),
      ("revision", jstr(rev)),
      ("toolchain_digest", jstr(tc_digest)),
      ("manifest_digest", jstr(manifest_digest)),
      ("entity_count", jint(entities.length())),
      ("edge_count", jint(edges.length())),
      ("entities", jarr(entities)),
      ("edges", jarr(edges)),
    ]),
  )
  exts_m["custom"] = Json::object(cust_m)
  doc_m["extensions"] = Json::object(exts_m)
  let ogs_doc = Json::object(doc_m)

  let val_errs = validate_ogs_document(ogs_doc)
  if !val_errs.is_empty() {
    return Err("OGS 1.1.0 export failed validation: \{val_errs[0]}")
  }

  match out_path {
    Some(op) => {
      let out_text = pretty_json(ogs_doc)
      match write_file_str_atomic(op, out_text) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let node_count = match doc_m.get("nodes") {
        Some(Object(nm)) => nm.length()
        _ => 0
      }
      let rel_count = match doc_m.get("relationships") {
        Some(Object(rm)) => rm.length()
        _ => 0
      }
      Ok(
        jobj([
          ("ogs_version", jstr("1.1.0")),
          ("schema", jstr(ogs_schema_uri)),
          ("id", jstr(jget_str_or(ogs_doc, "id", "moonbit-agentic-source-facts"))),
          ("revision", jstr(rev)),
          ("output", jstr(op)),
          ("node_count", jint(node_count)),
          ("relationship_count", jint(rel_count)),
          ("entity_count", jint(entities.length())),
          ("edge_count", jint(edges.length())),
          ("ogs_schema_valid", jbool(true)),
          ("digest", jstr("sha256:" + sha256_str_hex(out_text))),
        ]),
      )
    }
    None => Ok(ogs_doc)
  }
}

///|
/// SCIP Export (JSON + Proto3 Wire-Format matching official `scip.proto`)
fn scip_kind_code(kind : String) -> Int {
  if kind == "const" {
    8
  } else if kind == "enum" {
    11
  } else if kind == "error" {
    63
  } else if kind == "fn" || kind == "test" {
    17
  } else if kind == "let" {
    60
  } else if kind == "method" {
    26
  } else if kind == "package" {
    35
  } else if kind == "struct" {
    49
  } else if kind == "trait" {
    53
  } else if kind == "trait_impl" {
    20
  } else if kind == "type" {
    54
  } else if kind == "typealias" {
    55
  } else {
    0
  }
}

///|
fn scip_suffix(kind : String) -> String {
  if kind == "fn" || kind == "method" || kind == "test" {
    "()."
  } else if kind == "package" {
    "/"
  } else if kind == "enum" ||
    kind == "error" ||
    kind == "struct" ||
    kind == "trait" ||
    kind == "trait_impl" ||
    kind == "type" ||
    kind == "typealias" {
    "#"
  } else {
    "."
  }
}

///|
fn scip_escape_ident(ident : String) -> String {
  if !ident.is_empty() {
    let mut ok = true
    for i = 0; i < ident.length(); i = i + 1 {
      let c = ident[i].to_int()
      if !(is_ascii_alnum(c) || c == 95 || c == 43 || c == 45 || c == 36) {
        ok = false
        break
      }
    }
    if ok {
      return ident
    }
  }
  "`" + str_replace_all(ident, "`", "``") + "`"
}

///|
fn format_scip_symbol(
  pkg : String,
  kind : String,
  name : String,
  module_name : String,
  version : String,
) -> String {
  let pkg_esc = str_replace_all(module_name, " ", "  ")
  let ver_esc = str_replace_all(version, " ", "  ")
  let ns = StringBuilder()
  for seg in split_char(pkg, '/') {
    if !seg.is_empty() {
      ns.write_string(scip_escape_ident(seg))
      ns.write_char('/')
    }
  }
  "moonbit moon \{pkg_esc} \{ver_esc} \{ns.to_string()}\{scip_escape_ident(name)}\{scip_suffix(kind)}"
}

///|
pub fn build_scip_index(
  store_snap : Json,
  project_root : String,
  module_name : String,
  version : String,
) -> Json {
  let logical_by_id : Map[String, Json] = Map([])
  let defver_by_id : Map[String, Json] = Map([])
  let doc_entities : Map[String, Json] = Map([])
  for ent in jget_arr(store_snap, "entities") {
    let et = jget_str_or(ent, "entity_type", "")
    let eid = jget_str_or(ent, "entity_id", "")
    if et == "LogicalDefinition" {
      logical_by_id[eid] = ent
    } else if et == "DefinitionVersion" {
      defver_by_id[eid] = ent
    } else if et == "Document" {
      doc_entities[eid] = ent
    }
  }
  let docs_by_logical : Map[String, Array[String]] = Map([])
  for edge in jget_arr(store_snap, "edges") {
    if jget_str_or(edge, "rel_type", "") == "DESCRIBES" {
      match doc_entities.get(jget_str_or(edge, "from_id", "")) {
        Some(de) => {
          let props = jget(de, "properties").unwrap_or(jobj([]))
          let to_id = jget_str_or(edge, "to_id", "")
          let arr = match docs_by_logical.get(to_id) {
            Some(a) => a
            None => {
              let a : Array[String] = []
              docs_by_logical[to_id] = a
              a
            }
          }
          let doc_path = jget_str_or(props, "path", "")
          let edge_prov = jget_str_or(edge, "provenance", "")
          arr.push("See `\{doc_path}` (\{edge_prov})")
        }
        None => ()
      }
    }
  }

  let defver_to_symbol : Map[String, String] = Map([])
  let doc_symbols : Map[String, Array[(String, Json)]] = Map([])
  let doc_occs : Map[String, Array[(Int, Int, String, Json)]] = Map([])
  let doc_paths_set : Map[String, Bool] = Map([])

  fn ensure_doc_path(raw_rel : String) -> String {
    let mut rel = raw_rel
    while rel.has_prefix("/") {
      rel = substr(rel, 1, rel.length())
    }
    doc_paths_set[rel] = true
    if doc_symbols.get(rel) is None {
      doc_symbols[rel] = []
    }
    if doc_occs.get(rel) is None {
      doc_occs[rel] = []
    }
    rel
  }

  let ver_keys : Array[String] = []
  defver_by_id.each((k, _v) => ver_keys.push(k))
  sort_strings_lex(ver_keys)

  for ver_id in ver_keys {
    let ver_ent = match defver_by_id.get(ver_id) {
      Some(v) => v
      None => continue
    }
    let vprops = jget(ver_ent, "properties").unwrap_or(jobj([]))
    let lid = jget_str_or(vprops, "logical_id", "")
    let lprops = match logical_by_id.get(lid) {
      Some(le) => jget(le, "properties").unwrap_or(jobj([]))
      None => jobj([])
    }
    let pkg = jget_str_or(vprops, "package", "")
    let kind = jget_str_or(lprops, "kind", "fn")
    let lid_parts = split_char(lid, '/')
    let name = jget_str_or(
      lprops,
      "name",
      if lid_parts.is_empty() { lid } else { lid_parts[lid_parts.length() - 1] },
    )
    let scip_sym = format_scip_symbol(pkg, kind, name, module_name, version)
    defver_to_symbol[ver_id] = scip_sym

    let span = match jget(vprops, "span") {
      Some(s) => s
      None =>
        match jget(lprops, "span") {
          Some(s) => s
          None =>
            jobj([
              ("file_path", jstr("packages/\{path_basename(pkg)}/\{path_basename(pkg)}.mbt")),
              ("start_line", jint(0)),
              ("start_col", jint(0)),
              ("end_line", jint(0)),
              ("end_col", jint(name.length())),
            ])
        }
    }
    let rel_path = ensure_doc_path(jget_str_or(span, "file_path", ""))
    let doc_strs : Array[String] = []
    let dc = jget_str_or(vprops, "doc_comment", "")
    if !dc.is_empty() {
      doc_strs.push(dc)
    }
    let extra_docs = docs_by_logical.get(lid).unwrap_or([]).copy()
    sort_strings_lex(extra_docs)
    for ed in extra_docs {
      doc_strs.push(ed)
    }
    let sym_info = jobj([
      ("symbol", jstr(scip_sym)),
      ("documentation", jstr_arr(doc_strs)),
      ("relationships", jarr([])),
      ("kind", jint(scip_kind_code(kind))),
      ("display_name", jstr(name)),
      (
        "signature_documentation",
        jobj([
          ("language", jstr("moonbit")),
          ("text", jstr(jget_str_or(vprops, "signature", ""))),
        ]),
      ),
    ])
    match doc_symbols.get(rel_path) {
      Some(arr) => arr.push((scip_sym, sym_info))
      None => ()
    }
    let roles = 1 | (if kind == "test" { 0x20 } else { 0 })
    let sl = jget_int(span, "start_line").unwrap_or(0)
    let sc = jget_int(span, "start_col").unwrap_or(0)
    let el = jget_int(span, "end_line").unwrap_or(sl)
    let ec = jget_int(span, "end_col").unwrap_or(sc + 1)
    let occ = if sl == el {
      jobj([
        ("symbol", jstr(scip_sym)),
        ("symbol_roles", jint(roles)),
        ("range", jarr([jint(sl), jint(sc), jint(ec)])),
        (
          "single_line_range",
          jobj([
            ("line", jint(sl)),
            ("start_character", jint(sc)),
            ("end_character", jint(ec)),
          ]),
        ),
      ])
    } else {
      jobj([
        ("symbol", jstr(scip_sym)),
        ("symbol_roles", jint(roles)),
        ("range", jarr([jint(sl), jint(sc), jint(el), jint(ec)])),
        (
          "multi_line_range",
          jobj([
            ("start_line", jint(sl)),
            ("start_character", jint(sc)),
            ("end_line", jint(el)),
            ("end_character", jint(ec)),
          ]),
        ),
      ])
    }
    match doc_occs.get(rel_path) {
      Some(arr) => arr.push((sl, sc, scip_sym, occ))
      None => ()
    }
  }

  let doc_paths : Array[String] = []
  doc_paths_set.each((k, _v) => doc_paths.push(k))
  sort_strings_lex(doc_paths)
  let documents : Array[Json] = []
  for dp in doc_paths {
    let syms = doc_symbols.get(dp).unwrap_or([])
    syms.sort_by((a, b) => lex_compare(a.0, b.0))
    let sym_arr : Array[Json] = []
    for s in syms {
      sym_arr.push(s.1)
    }
    let occs = doc_occs.get(dp).unwrap_or([])
    occs.sort_by((a, b) => {
      if a.0 != b.0 {
        a.0.compare(b.0)
      } else if a.1 != b.1 {
        a.1.compare(b.1)
      } else {
        lex_compare(a.2, b.2)
      }
    })
    let occ_arr : Array[Json] = []
    for o in occs {
      occ_arr.push(o.3)
    }
    documents.push(
      jobj([
        ("language", jstr("moonbit")),
        ("relative_path", jstr(dp)),
        ("position_encoding", jint(1)),
        ("symbols", jarr(sym_arr)),
        ("occurrences", jarr(occ_arr)),
      ]),
    )
  }

  let snap_rev = jget_str_or(store_snap, "revision", "")
  jobj([
    (
      "metadata",
      jobj([
        ("version", jint(0)),
        (
          "tool_info",
          jobj([
            ("name", jstr("moonbit-agentic-export")),
            ("version", jstr("1.0.0")),
            (
              "arguments",
              jstr_arr(["export-scip", "--revision=\{snap_rev}"]),
            ),
          ]),
        ),
        ("project_root", jstr(project_root)),
        ("text_document_encoding", jint(1)),
      ]),
    ),
    ("documents", jarr(documents)),
    ("external_symbols", jarr([])),
  ])
}

///|
fn pb_push_varint(out : Array[Byte], val_in : Int) -> Unit {
  let mut v : UInt64 = val_in.to_int64().reinterpret_as_uint64()
  while true {
    let b = (v & 0x7FUL).to_byte()
    v = v >> 7
    if v != 0UL {
      out.push((b.to_int() | 0x80).to_byte())
    } else {
      out.push(b)
      break
    }
  }
}

///|
fn pb_push_tag(out : Array[Byte], field_num : Int, wire_type : Int) -> Unit {
  pb_push_varint(out, (field_num << 3) | wire_type)
}

///|
fn pb_push_int(out : Array[Byte], field_num : Int, val : Int) -> Unit {
  if val != 0 {
    pb_push_tag(out, field_num, 0)
    pb_push_varint(out, val)
  }
}

///|
fn pb_push_bytes(out : Array[Byte], field_num : Int, data : Array[Byte]) -> Unit {
  if !data.is_empty() {
    pb_push_tag(out, field_num, 2)
    pb_push_varint(out, data.length())
    for b in data {
      out.push(b)
    }
  }
}

///|
fn pb_push_str(out : Array[Byte], field_num : Int, s : String) -> Unit {
  if !s.is_empty() {
    let encoded = @utf8.encode(s)
    pb_push_tag(out, field_num, 2)
    pb_push_varint(out, encoded.length())
    for b in encoded {
      out.push(b)
    }
  }
}

///|
fn pb_push_packed_int32(out : Array[Byte], field_num : Int, vals : Array[Int]) -> Unit {
  if vals.is_empty() {
    return
  }
  let payload : Array[Byte] = []
  for v in vals {
    pb_push_varint(payload, v)
  }
  pb_push_bytes(out, field_num, payload)
}

///|
pub fn encode_scip_protobuf(index : Json) -> Bytes {
  let out : Array[Byte] = []
  let meta = jget(index, "metadata").unwrap_or(jobj([]))
  let ti = jget(meta, "tool_info").unwrap_or(jobj([]))
  let ti_buf : Array[Byte] = []
  pb_push_str(ti_buf, 1, jget_str_or(ti, "name", ""))
  pb_push_str(ti_buf, 2, jget_str_or(ti, "version", ""))
  for arg in jget_str_arr(ti, "arguments") {
    pb_push_str(ti_buf, 3, arg)
  }
  let meta_buf : Array[Byte] = []
  pb_push_int(meta_buf, 1, jget_int(meta, "version").unwrap_or(0))
  pb_push_bytes(meta_buf, 2, ti_buf)
  pb_push_str(meta_buf, 3, jget_str_or(meta, "project_root", ""))
  pb_push_int(meta_buf, 4, jget_int(meta, "text_document_encoding").unwrap_or(1))
  pb_push_bytes(out, 1, meta_buf)

  for doc in jget_arr(index, "documents") {
    let doc_buf : Array[Byte] = []
    pb_push_str(doc_buf, 1, jget_str_or(doc, "relative_path", ""))
    for occ in jget_arr(doc, "occurrences") {
      let occ_buf : Array[Byte] = []
      let rng : Array[Int] = []
      for item in jget_arr(occ, "range") {
        match item {
          Number(d, ..) => rng.push(d.to_int())
          _ => ()
        }
      }
      pb_push_packed_int32(occ_buf, 1, rng)
      pb_push_str(occ_buf, 2, jget_str_or(occ, "symbol", ""))
      pb_push_int(occ_buf, 3, jget_int(occ, "symbol_roles").unwrap_or(0))
      match jget(occ, "single_line_range") {
        Some(slr) => {
          let sb : Array[Byte] = []
          pb_push_int(sb, 1, jget_int(slr, "line").unwrap_or(0))
          pb_push_int(sb, 2, jget_int(slr, "start_character").unwrap_or(0))
          pb_push_int(sb, 3, jget_int(slr, "end_character").unwrap_or(0))
          pb_push_bytes(occ_buf, 8, sb)
        }
        None =>
          match jget(occ, "multi_line_range") {
            Some(mlr) => {
              let mb : Array[Byte] = []
              pb_push_int(mb, 1, jget_int(mlr, "start_line").unwrap_or(0))
              pb_push_int(mb, 2, jget_int(mlr, "start_character").unwrap_or(0))
              pb_push_int(mb, 3, jget_int(mlr, "end_line").unwrap_or(0))
              pb_push_int(mb, 4, jget_int(mlr, "end_character").unwrap_or(0))
              pb_push_bytes(occ_buf, 9, mb)
            }
            None => ()
          }
      }
      pb_push_bytes(doc_buf, 2, occ_buf)
    }
    for sym in jget_arr(doc, "symbols") {
      let sym_buf : Array[Byte] = []
      pb_push_str(sym_buf, 1, jget_str_or(sym, "symbol", ""))
      for dl in jget_str_arr(sym, "documentation") {
        pb_push_str(sym_buf, 3, dl)
      }
      pb_push_int(sym_buf, 5, jget_int(sym, "kind").unwrap_or(0))
      pb_push_str(sym_buf, 6, jget_str_or(sym, "display_name", ""))
      match jget(sym, "signature_documentation") {
        Some(sig) => {
          let sb : Array[Byte] = []
          pb_push_str(sb, 4, jget_str_or(sig, "language", ""))
          pb_push_str(sb, 5, jget_str_or(sig, "text", ""))
          pb_push_bytes(sym_buf, 7, sb)
        }
        None => ()
      }
      pb_push_bytes(doc_buf, 3, sym_buf)
    }
    pb_push_str(doc_buf, 4, jget_str_or(doc, "language", "moonbit"))
    pb_push_int(doc_buf, 6, jget_int(doc, "position_encoding").unwrap_or(1))
    pb_push_bytes(out, 2, doc_buf)
  }
  Bytes::from_array(out)
}

///|
pub fn cmd_export_scip(
  repo : String,
  revision : String?,
  out_path : String?,
  out_pb_path : String?,
  module_filter? : String? = None,
) -> Result[Json, String] {
  let snap_meta = match load_or_publish_snapshot(repo, revision~, module_filter~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rev = jget_str_or(snap_meta, "revision", "")
  let store_snap = match load_revision_store_snapshot(repo, snap_meta) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let mod_full = parse_moon_mod_name(repo)
  let mod_parts = split_char(mod_full, '/')
  let mod_name = if mod_parts.is_empty() {
    mod_full
  } else {
    mod_parts[mod_parts.length() - 1]
  }
  let scip_idx = build_scip_index(
    store_snap,
    "file://" + realpath_or(repo),
    mod_name,
    "0.1.0",
  )
  match out_path {
    Some(op) => {
      let out_text = pretty_json(scip_idx)
      match write_file_str_atomic(op, out_text) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let entries : Array[(String, Json)] = [
        ("revision", jstr(rev)),
        ("output", jstr(op)),
        ("document_count", jint(jget_arr(scip_idx, "documents").length())),
        ("digest", jstr("sha256:" + sha256_str_hex(out_text))),
      ]
      match out_pb_path {
        Some(pbp) => {
          let pb_bytes = encode_scip_protobuf(scip_idx)
          match write_file_bytes_atomic(pbp, pb_bytes) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          entries.push(("output_pb", jstr(pbp)))
          entries.push(("pb_bytes", jint(pb_bytes.length())))
        }
        None => ()
      }
      Ok(jobj(entries))
    }
    None => {
      match out_pb_path {
        Some(pbp) => {
          let pb_bytes = encode_scip_protobuf(scip_idx)
          match write_file_bytes_atomic(pbp, pb_bytes) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          return Ok(
            jobj([
              ("revision", jstr(rev)),
              ("output_pb", jstr(pbp)),
              ("pb_bytes", jint(pb_bytes.length())),
              ("document_count", jint(jget_arr(scip_idx, "documents").length())),
            ]),
          )
        }
        None => Ok(scip_idx)
      }
    }
  }
}
