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
fn ogs_char_len(s : String) -> Int {
  let mut n = 0
  for _ch in s {
    n = n + 1
  }
  n
}

///|
fn is_valid_ogs_neo4j_type(t : String) -> Bool {
  array_contains_str(
    [
      "ANY", "LIST<ANY>", "BOOLEAN", "LIST<BOOLEAN>", "DATE", "LIST<DATE>",
      "DURATION", "LIST<DURATION>", "FLOAT32", "LIST<FLOAT32>", "FLOAT",
      "LIST<FLOAT>", "INTEGER8", "LIST<INTEGER8>", "INTEGER16",
      "LIST<INTEGER16>", "INTEGER32", "LIST<INTEGER32>", "INTEGER",
      "LIST<INTEGER>", "LOCAL DATETIME", "LIST<LOCAL DATETIME>", "LOCAL TIME",
      "LIST<LOCAL TIME>", "POINT", "LIST<POINT>", "STRING", "LIST<STRING>",
      "VECTOR<FLOAT>", "VECTOR<FLOAT32>", "VECTOR<INTEGER>", "VECTOR<INTEGER32>",
      "VECTOR<INTEGER16>", "VECTOR<INTEGER8>", "ZONED DATETIME",
      "LIST<ZONED DATETIME>", "ZONED TIME", "LIST<ZONED TIME>", "UUID",
    ],
    t,
  )
}

///|
fn check_ogs_unique_strs(
  arr : Array[Json],
  path : String,
  errors : Array[String],
) -> Unit {
  let seen : Map[String, Bool] = Map([])
  for item in arr {
    match item {
      String(s) => {
        if seen.get(s) is Some(_) {
          errors.push("\{path}: duplicate entry '\{s}'")
        }
        seen[s] = true
      }
      _ => errors.push("\{path}: expected string element")
    }
  }
}

///|
fn check_ogs_prop_obj(
  prop : Json,
  base_path : String,
  errors : Array[String],
) -> Unit {
  let pm = match prop {
    Object(m) => m
    _ => {
      errors.push("\{base_path}: property definition must be an object")
      return
    }
  }
  match pm.get("type") {
    Some(String(pt)) =>
      if !is_valid_ogs_neo4j_type(pt) {
        errors.push("\{base_path}.type: invalid OGS 1.1.0 Neo4jType '\{pt}'")
      }
    _ => errors.push("\{base_path}.type: required Neo4jType string missing")
  }
  match pm.get("description") {
    Some(String(d)) =>
      if ogs_char_len(d) > 1024 {
        errors.push("\{base_path}.description exceeds 1024 chars")
      }
    Some(_) => errors.push("\{base_path}.description: must be a string")
    None => ()
  }
  match pm.get("name") {
    Some(String(n)) =>
      if ogs_char_len(n) > 256 {
        errors.push("\{base_path}.name exceeds 256 chars")
      }
    Some(_) => errors.push("\{base_path}.name: must be a string")
    None => ()
  }
  match pm.get("must_exist") {
    Some(True) | Some(False) | None => ()
    Some(_) => errors.push("\{base_path}.must_exist: must be a boolean")
  }
  match pm.get("aliases") {
    Some(Array(al)) => check_ogs_unique_strs(al, "\{base_path}.aliases", errors)
    Some(_) => errors.push("\{base_path}.aliases: must be an array")
    None => ()
  }
  if pm.get("pattern") is Some(_) && pm.get("one_of") is Some(_) {
    errors.push("\{base_path}: cannot set both pattern and one_of")
  }
  match pm.get("one_of") {
    Some(Array(items)) => {
      if items.is_empty() {
        errors.push("\{base_path}.one_of: must not be empty")
      }
      let seen : Map[String, Bool] = Map([])
      for item in items {
        let key = canonical_json(item)
        if seen.get(key) is Some(_) {
          errors.push("\{base_path}.one_of: duplicate value \{key}")
        }
        seen[key] = true
      }
    }
    Some(_) => errors.push("\{base_path}.one_of: must be an array")
    None => ()
  }
  match pm.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(c) => check_ogs_no_nulls(c, "\{base_path}.extensions.custom", errors)
        None => ()
      }
    Some(_) => errors.push("\{base_path}.extensions: must be an object")
    None => ()
  }
}

///|
fn check_ogs_constraint_obj(
  con : Json,
  owner_props : Map[String, Json],
  seen_constraint_names : Map[String, Bool],
  base_path : String,
  errors : Array[String],
) -> Unit {
  let cm = match con {
    Object(m) => m
    _ => {
      errors.push("\{base_path}: constraint must be an object")
      return
    }
  }
  match cm.get("name") {
    Some(String(n)) => {
      if ogs_char_len(n) > 800 {
        errors.push("\{base_path}.name exceeds 800 chars")
      }
      if seen_constraint_names.get(n) is Some(_) {
        errors.push("\{base_path}.name: duplicate constraint name '\{n}'")
      }
      seen_constraint_names[n] = true
    }
    Some(_) => errors.push("\{base_path}.name: must be a string")
    None => ()
  }
  let ctype = match cm.get("type") {
    Some(String(t)) => {
      if t != "EXISTS" && t != "KEY" && t != "PROPERTY_TYPE" && t != "UNIQUE" {
        errors.push("\{base_path}.type: invalid constraint type '\{t}'")
      }
      t
    }
    _ => {
      errors.push("\{base_path}.type: required constraint type missing")
      ""
    }
  }
  let cprops = match cm.get("properties") {
    Some(Array(arr)) => arr
    _ => {
      errors.push("\{base_path}.properties: required array missing")
      []
    }
  }
  if cprops.is_empty() {
    errors.push("\{base_path}.properties: must cover at least 1 property")
  }
  check_ogs_unique_strs(cprops, "\{base_path}.properties", errors)
  for p in cprops {
    match p {
      String(ps) =>
        if owner_props.get(ps) is None {
          errors.push("\{base_path}: unknown property '\{ps}'")
        }
      _ => ()
    }
  }
  if (ctype == "EXISTS" || ctype == "PROPERTY_TYPE") && cprops.length() != 1 {
    errors.push("\{base_path}: \{ctype} must cover exactly 1 property")
  }
  match cm.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(c) => check_ogs_no_nulls(c, "\{base_path}.extensions.custom", errors)
        None => ()
      }
    Some(_) => errors.push("\{base_path}.extensions: must be an object")
    None => ()
  }
}

///|
fn check_ogs_indexes_map(
  imap : Map[String, Json],
  owner_props : Map[String, Json],
  seen_index_names : Map[String, Bool],
  prefix : String,
  allow_labels : Bool,
  errors : Array[String],
) -> Unit {
  imap.each((idx_id, idx_json) => {
    let ipath = "\{prefix}.extensions.indexes.\{idx_id}"
    match idx_json {
      Object(idx) => {
        let itype = match idx.get("type") {
          Some(String(t)) => {
            if !array_contains_str(
                ["FULLTEXT", "POINT", "RANGE", "TEXT", "VECTOR", "LOOKUP"],
                t,
              ) {
              errors.push("\{ipath}.type: invalid index type '\{t}'")
            }
            Some(t)
          }
          _ => {
            errors.push("\{ipath}.type: required index type missing")
            None
          }
        }
        match idx.get("name") {
          Some(String(n)) => {
            if ogs_char_len(n) > 800 {
              errors.push("\{ipath}.name exceeds 800 chars")
            }
            if seen_index_names.get(n) is Some(_) {
              errors.push("\{ipath}.name: duplicate index name '\{n}'")
            }
            seen_index_names[n] = true
          }
          Some(_) => errors.push("\{ipath}.name: must be a string")
          None => ()
        }
        if allow_labels {
          match idx.get("labels") {
            Some(Array(lbls)) => check_ogs_unique_strs(lbls, "\{ipath}.labels", errors)
            Some(_) => errors.push("\{ipath}.labels: must be an array")
            None => ()
          }
        }
        match idx.get("properties") {
          Some(Array(iprops)) => {
            check_ogs_unique_strs(iprops, "\{ipath}.properties", errors)
            for p in iprops {
              match p {
                String(ps) =>
                  if owner_props.get(ps) is None {
                    errors.push("\{ipath}: unknown property '\{ps}'")
                  }
                _ => ()
              }
            }
          }
          Some(_) => errors.push("\{ipath}.properties: must be an array")
          None => ()
        }
        match idx.get("options") {
          Some(Object(opts)) =>
            match (opts.get("type"), itype) {
              (Some(String(ot)), Some(it)) =>
                if ot != it {
                  errors.push("\{ipath}: options.type != index.type")
                }
              _ => errors.push("\{ipath}: options.type != index.type")
            }
          Some(_) => errors.push("\{ipath}.options: must be an object")
          None => ()
        }
        match idx.get("custom") {
          Some(c) => check_ogs_no_nulls(c, "\{ipath}.custom", errors)
          None => ()
        }
      }
      _ => errors.push("\{ipath}: index entry must be an object")
    }
  })
}

///|
pub fn validate_ogs_document(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let allowed_root = [
    "schema", "version", "id", "name", "description", "nodes", "relationships",
    "extensions",
  ]
  let allowed_node = [
    "label", "labels", "properties", "constraints", "extensions", "description",
    "aliases", "reference",
  ]
  let allowed_rel = [
    "type", "from", "to", "properties", "constraints", "extensions",
    "description", "aliases", "reference",
  ]
  let seen_constraint_names : Map[String, Bool] = Map([])
  let seen_index_names : Map[String, Bool] = Map([])
  let seen_node_labels : Map[String, String] = Map([])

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
  match root_m.get("name") {
    Some(String(n)) =>
      if ogs_char_len(n) > 256 {
        errors.push("$.name: exceeds 256 chars")
      }
    Some(_) => errors.push("$.name: must be a string")
    None => ()
  }
  match root_m.get("description") {
    Some(String(d)) =>
      if ogs_char_len(d) > 65536 {
        errors.push("$.description: exceeds 65,536 chars")
      }
    Some(_) => errors.push("$.description: must be a string")
    None => ()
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
  match nodes_opt {
    Some(nm) =>
      nm.each((nid, nval) => {
        let nprefix = "$.nodes.\{nid}"
        match nval {
          Object(node) => {
            node.each((nk, _nv) => {
              if !array_contains_str(allowed_node, nk) {
                errors.push("\{nprefix}: additional node property forbidden: \{nk}")
              }
            })
            let mut primary_label : String? = None
            match node.get("label") {
              Some(String(l)) =>
                if l.trim().is_empty() {
                  errors.push("\{nprefix}.label: must be non-empty")
                } else {
                  primary_label = Some(l)
                }
              Some(_) => errors.push("\{nprefix}.label: must be a string")
              None => ()
            }
            match node.get("labels") {
              Some(Object(lmap)) => {
                match lmap.get("identifier") {
                  Some(String(id_l)) =>
                    if id_l.trim().is_empty() {
                      errors.push("\{nprefix}.labels.identifier: must be non-empty")
                    } else if primary_label is None {
                      primary_label = Some(id_l)
                    }
                  Some(_) => errors.push("\{nprefix}.labels.identifier: must be a string")
                  None => ()
                }
                match lmap.get("implied") {
                  Some(Array(imp)) =>
                    check_ogs_unique_strs(imp, "\{nprefix}.labels.implied", errors)
                  Some(_) => errors.push("\{nprefix}.labels.implied: must be an array")
                  None => ()
                }
                match lmap.get("optional") {
                  Some(Array(opt)) =>
                    check_ogs_unique_strs(opt, "\{nprefix}.labels.optional", errors)
                  Some(_) => errors.push("\{nprefix}.labels.optional: must be an array")
                  None => ()
                }
                match lmap.get("extensions") {
                  Some(Object(lext)) =>
                    match lext.get("custom") {
                      Some(c) =>
                        check_ogs_no_nulls(c, "\{nprefix}.labels.extensions.custom", errors)
                      None => ()
                    }
                  Some(_) => errors.push("\{nprefix}.labels.extensions: must be an object")
                  None => ()
                }
              }
              Some(_) => errors.push("\{nprefix}.labels: must be an object")
              None => ()
            }
            match primary_label {
              None =>
                if node.get("labels") is None {
                  errors.push("\{nprefix}: node kind must declare 'label' or 'labels'")
                }
              Some(lbl) =>
                match seen_node_labels.get(lbl) {
                  Some(other_id) =>
                    errors.push(
                      "\{nprefix}: duplicate node label '\{lbl}' (already declared by '\{other_id}')",
                    )
                  None => seen_node_labels[lbl] = nid
                }
            }
            match node.get("description") {
              Some(String(d)) =>
                if ogs_char_len(d) > 1024 {
                  errors.push("\{nprefix}.description exceeds 1024 chars")
                }
              Some(_) => errors.push("\{nprefix}.description: must be a string")
              None => ()
            }
            match node.get("aliases") {
              Some(Array(al)) => check_ogs_unique_strs(al, "\{nprefix}.aliases", errors)
              Some(_) => errors.push("\{nprefix}.aliases: must be an array")
              None => ()
            }
            let nprops : Map[String, Json] = match node.get("properties") {
              Some(Object(pm)) => {
                pm.each((pid, pval) =>
                  check_ogs_prop_obj(pval, "\{nprefix}.properties.\{pid}", errors),
                )
                pm
              }
              Some(_) => {
                errors.push("\{nprefix}.properties: must be an object")
                Map([])
              }
              None => Map([])
            }
            match node.get("constraints") {
              Some(Object(cmap)) =>
                cmap.each((cid, cval) =>
                  check_ogs_constraint_obj(
                    cval,
                    nprops,
                    seen_constraint_names,
                    "\{nprefix}.constraints.\{cid}",
                    errors,
                  ),
                )
              Some(_) => errors.push("\{nprefix}.constraints: must be an object")
              None => ()
            }
            match node.get("extensions") {
              Some(Object(nex)) => {
                match nex.get("custom") {
                  Some(c) => check_ogs_no_nulls(c, "\{nprefix}.extensions.custom", errors)
                  None => ()
                }
                match nex.get("display") {
                  Some(Object(dmap)) =>
                    match dmap.get("custom") {
                      Some(c) =>
                        check_ogs_no_nulls(c, "\{nprefix}.extensions.display.custom", errors)
                      None => ()
                    }
                  Some(_) => errors.push("\{nprefix}.extensions.display: must be an object")
                  None => ()
                }
                match nex.get("indexes") {
                  Some(Object(imap)) =>
                    check_ogs_indexes_map(
                      imap,
                      nprops,
                      seen_index_names,
                      nprefix,
                      true,
                      errors,
                    )
                  Some(_) => errors.push("\{nprefix}.extensions.indexes: must be an object")
                  None => ()
                }
              }
              Some(_) => errors.push("\{nprefix}.extensions: must be an object")
              None => ()
            }
          }
          _ => errors.push("\{nprefix}: node entry must be an object")
        }
      })
    None => ()
  }
  match root_m.get("relationships") {
    Some(Object(rm)) =>
      rm.each((rid, rel) => {
        let rprefix = "$.relationships.\{rid}"
        match rel {
          Object(rel_m) => {
            rel_m.each((rk, _rv) => {
              if !array_contains_str(allowed_rel, rk) {
                errors.push(
                  "\{rprefix}: additional relationship property forbidden: \{rk}",
                )
              }
            })
            let raw_rt = match rel_m.get("type") {
              Some(String(s)) => {
                if s.trim().is_empty() {
                  errors.push("\{rprefix}.type: required non-empty string missing")
                }
                s
              }
              _ => {
                errors.push("\{rprefix}.type: required non-empty string missing")
                ""
              }
            }
            let rtype = ascii_lower(raw_rt)
            if rtype == "proves" || rtype == "verifies" {
              errors.push(
                "\{rprefix}: unqualified '\{raw_rt}' relationship forbidden",
              )
            }
            match rel_m.get("description") {
              Some(String(d)) =>
                if ogs_char_len(d) > 1024 {
                  errors.push("\{rprefix}.description exceeds 1024 chars")
                }
              Some(_) => errors.push("\{rprefix}.description: must be a string")
              None => ()
            }
            match rel_m.get("aliases") {
              Some(Array(al)) => check_ogs_unique_strs(al, "\{rprefix}.aliases", errors)
              Some(_) => errors.push("\{rprefix}.aliases: must be an array")
              None => ()
            }
            for ek in ["from", "to"] {
              let epath = "\{rprefix}.\{ek}"
              match rel_m.get(ek) {
                Some(Object(em)) => {
                  match em.get("node") {
                    Some(String(nn)) =>
                      if nn.trim().is_empty() {
                        errors.push("\{epath}.node: must be non-empty")
                      } else {
                        match nodes_opt {
                          Some(nm) =>
                            if nm.get(nn) is None {
                              errors.push("\{epath}.node: unknown node '\{nn}'")
                            }
                          None =>
                            errors.push(
                              "\{epath}.node: unknown node '\{nn}' (no nodes declared)",
                            )
                        }
                      }
                    _ => errors.push("\{epath}.node: required node reference missing")
                  }
                  let cnt : Double? = match em.get("count") {
                    Some(Number(v, ..)) => Some(v)
                    _ => None
                  }
                  let mn : Double? = match em.get("min_count") {
                    Some(Number(v, ..)) => Some(v)
                    _ => None
                  }
                  let mx : Double? = match em.get("max_count") {
                    Some(Number(v, ..)) => Some(v)
                    _ => None
                  }
                  match cnt {
                    Some(c) => {
                      if mn is Some(_) || mx is Some(_) {
                        errors.push(
                          "\{epath}: cannot set count with min_count/max_count",
                        )
                      }
                      if c < 0.0 {
                        errors.push("\{epath}.count must not be negative")
                      }
                    }
                    None => ()
                  }
                  match mn {
                    Some(v) if v < 0.0 =>
                      errors.push("\{epath}.min_count must not be negative")
                    _ => ()
                  }
                  match mx {
                    Some(v) if v < 0.0 =>
                      errors.push("\{epath}.max_count must not be negative")
                    _ => ()
                  }
                  match (mn, mx) {
                    (Some(lo), Some(hi)) if lo > hi =>
                      errors.push("\{epath}: min_count > max_count")
                    _ => ()
                  }
                }
                _ => errors.push("\{epath}: required endpoint object missing")
              }
            }
            let rprops : Map[String, Json] = match rel_m.get("properties") {
              Some(Object(pm)) => {
                pm.each((pid, pval) =>
                  check_ogs_prop_obj(pval, "\{rprefix}.properties.\{pid}", errors),
                )
                pm
              }
              Some(_) => {
                errors.push("\{rprefix}.properties: must be an object")
                Map([])
              }
              None => Map([])
            }
            match rel_m.get("constraints") {
              Some(Object(cmap)) =>
                cmap.each((cid, cval) =>
                  check_ogs_constraint_obj(
                    cval,
                    rprops,
                    seen_constraint_names,
                    "\{rprefix}.constraints.\{cid}",
                    errors,
                  ),
                )
              Some(_) => errors.push("\{rprefix}.constraints: must be an object")
              None => ()
            }
            match rel_m.get("extensions") {
              Some(Object(rex)) => {
                match rex.get("custom") {
                  Some(c) => check_ogs_no_nulls(c, "\{rprefix}.extensions.custom", errors)
                  None => ()
                }
                match rex.get("indexes") {
                  Some(Object(imap)) =>
                    check_ogs_indexes_map(
                      imap,
                      rprops,
                      seen_index_names,
                      rprefix,
                      false,
                      errors,
                    )
                  Some(_) => errors.push("\{rprefix}.extensions.indexes: must be an object")
                  None => ()
                }
              }
              Some(_) => errors.push("\{rprefix}.extensions: must be an object")
              None => ()
            }
          }
          _ => errors.push("\{rprefix}: relationship entry must be an object")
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
fn split_yaml_flow_list(inner : String) -> Array[String] {
  let out : Array[String] = []
  let mut sb = StringBuilder()
  let mut in_sq = false
  let mut in_dq = false
  let mut depth = 0
  let n = inner.length()
  let mut i = 0
  while i < n {
    let ch = inner[i]
    if in_sq {
      sb.write_char(ch.to_int().unsafe_to_char())
      if ch == '\'' {
        in_sq = false
      }
    } else if in_dq {
      sb.write_char(ch.to_int().unsafe_to_char())
      if ch == '\\' && i + 1 < n {
        i = i + 1
        sb.write_char(inner[i].to_int().unsafe_to_char())
      } else if ch == '"' {
        in_dq = false
      }
    } else if ch == '\'' {
      in_sq = true
      sb.write_char('\'')
    } else if ch == '"' {
      in_dq = true
      sb.write_char('"')
    } else if ch == '[' || ch == '{' {
      depth = depth + 1
      sb.write_char(ch.to_int().unsafe_to_char())
    } else if ch == ']' || ch == '}' {
      if depth > 0 {
        depth = depth - 1
      }
      sb.write_char(ch.to_int().unsafe_to_char())
    } else if ch == ',' && depth == 0 {
      let part = sb.to_string().trim().to_owned()
      if !part.is_empty() {
        out.push(part)
      }
      sb = StringBuilder()
    } else {
      sb.write_char(ch.to_int().unsafe_to_char())
    }
    i = i + 1
  }
  let tail = sb.to_string().trim().to_owned()
  if !tail.is_empty() {
    out.push(tail)
  }
  out
}

///|
/// Clean indentation-based YAML subset parser for `schemas/moonbit-agentic.ogs.yaml`.
/// Handles mappings, sequences (`- item`), inline flow lists (`[...]`), folded multiline scalars, quotes, bools, ints.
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
  if s.length() >= 2 && s.has_prefix("[") && s.has_suffix("]") {
    let inner = substr(s, 1, s.length() - 1)
    let arr : Array[Json] = []
    for item in split_yaml_flow_list(inner) {
      arr.push(parse_yaml_scalar(item))
    }
    return jarr(arr)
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
  cmd_export_ogs_mode(
    repo,
    revision,
    out_path,
    module_filter~,
    read_only=false,
  )
}

///|
fn cmd_export_ogs_mode(
  repo : String,
  revision : String?,
  out_path : String?,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  if read_only && out_path is Some(_) {
    return Err("read_only_mode_mutation_forbidden")
  }
  let snap_meta = match
    load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only~) {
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
fn is_authoritative_code_prov(prov : String) -> Bool {
  prov == "compiler_resolved" ||
  prov == "parser_extracted" ||
  prov == "build_metadata" ||
  prov == "ffi_manifest"
}

///|
fn normalize_scip_rel_path(raw_rel : String) -> String {
  let mut rel = raw_rel
  while rel.has_prefix("./") {
    rel = substr(rel, 2, rel.length())
  }
  while rel.has_prefix("/") {
    rel = substr(rel, 1, rel.length())
  }
  rel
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

  let defver_to_symbol : Map[String, (String, String)] = Map([])
  let logical_to_symbol : Map[String, (String, String)] = Map([])
  let span_by_id : Map[String, Json] = Map([])
  let doc_symbols : Map[String, Array[(String, Json)]] = Map([])
  let doc_occs : Map[String, Array[(Int, Int, String, Json)]] = Map([])
  let doc_paths_set : Map[String, Bool] = Map([])

  fn ensure_doc_path(raw_rel : String) -> String {
    let rel = normalize_scip_rel_path(raw_rel)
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
    defver_to_symbol[ver_id] = (scip_sym, name)
    if !lid.is_empty() {
      logical_to_symbol[lid] = (scip_sym, name)
    }

    let min_len = if name.length() > 0 { name.length() } else { 1 }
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
              ("end_col", jint(min_len)),
            ])
        }
    }
    span_by_id[ver_id] = span
    if !lid.is_empty() {
      span_by_id[lid] = span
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
    let raw_sl = jget_int(span, "start_line").unwrap_or(0)
    let sl = if raw_sl < 0 { 0 } else { raw_sl }
    let raw_sc = jget_int(span, "start_col").unwrap_or(0)
    let sc = if raw_sc < 0 { 0 } else { raw_sc }
    let raw_el = jget_int(span, "end_line").unwrap_or(sl)
    let el = if raw_el < sl { sl } else { raw_el }
    let raw_ec = jget_int(span, "end_col").unwrap_or(sc + min_len)
    let ec = if sl == el {
      if raw_ec <= sc { sc + min_len } else { raw_ec }
    } else if raw_ec < 0 {
      0
    } else {
      raw_ec
    }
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

  // Emit authoritative reference occurrences from CALLS & DEPENDS_ON edges
  // (llm_inferred / human_asserted guesses are strictly excluded from SCIP code refs).
  let ref_seen : Map[String, Bool] = Map([])
  let edge_items : Array[(String, Json)] = []
  for edge in jget_arr(store_snap, "edges") {
    edge_items.push((jget_str_or(edge, "edge_id", ""), edge))
  }
  edge_items.sort_by((a, b) => lex_compare(a.0, b.0))

  for pair in edge_items {
    let edge = pair.1
    let rt = jget_str_or(edge, "rel_type", "")
    if rt != "CALLS" && rt != "DEPENDS_ON" {
      continue
    }
    let prov = jget_str_or(edge, "provenance", "")
    if !is_authoritative_code_prov(prov) {
      continue
    }
    let to_id = jget_str_or(edge, "to_id", "")
    let target_opt = match defver_to_symbol.get(to_id) {
      Some(t) => Some(t)
      None => logical_to_symbol.get(to_id)
    }
    let (target_sym, target_name) = match target_opt {
      Some(t) => t
      None => continue
    }
    let from_id = jget_str_or(edge, "from_id", "")
    let caller_span = span_by_id.get(from_id)
    let eprops = jget(edge, "properties").unwrap_or(jobj([]))
    let call_file_opt : String? = match jget_str(eprops, "call_site_file") {
      Some(f) if !f.is_empty() => Some(f)
      _ =>
        match caller_span {
          Some(sp) =>
            match jget_str(sp, "file_path") {
              Some(f) if !f.is_empty() => Some(f)
              _ => None
            }
          None => None
        }
    }
    // Gap M3: Require authoritative recorded `call_site_line` AND `call_site_col`
    // (zero fallback to caller `start_line` / `start_col` or `0`!). Edges lacking
    // exact call-site coordinates are skipped rather than emitting bogus col-0 spans.
    let call_line_opt : Int? = match jget_int(eprops, "call_site_line") {
      Some(l) if l >= 0 => Some(l)
      _ => None
    }
    let call_col_opt : Int? = match jget_int(eprops, "call_site_col") {
      Some(c) if c >= 0 => Some(c)
      _ => None
    }
    match (call_file_opt, call_line_opt, call_col_opt) {
      (Some(cf), Some(line), Some(col)) => {
        let rel_path = ensure_doc_path(cf)
        let ident_len = if target_name.length() > 0 { target_name.length() } else { 1 }
        let end_col = col + ident_len
        let dedup_key = "\{rel_path}|\{target_sym}|\{line}|\{col}|\{end_col}"
        if ref_seen.get(dedup_key) is Some(_) {
          continue
        }
        ref_seen[dedup_key] = true
        let ref_occ = jobj([
          ("symbol", jstr(target_sym)),
          ("symbol_roles", jint(8)),
          ("range", jarr([jint(line), jint(col), jint(end_col)])),
          (
            "single_line_range",
            jobj([
              ("line", jint(line)),
              ("start_character", jint(col)),
              ("end_character", jint(end_col)),
            ]),
          ),
        ])
        match doc_occs.get(rel_path) {
          Some(arr) => arr.push((line, col, target_sym, ref_occ))
          None => ()
        }
      }
      _ => ()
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
  cmd_export_scip_mode(
    repo,
    revision,
    out_path,
    out_pb_path,
    module_filter~,
    read_only=false,
  )
}

///|
fn cmd_export_scip_mode(
  repo : String,
  revision : String?,
  out_path : String?,
  out_pb_path : String?,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  if read_only && (out_path is Some(_) || out_pb_path is Some(_)) {
    return Err("read_only_mode_mutation_forbidden")
  }
  let snap_meta = match
    load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only~) {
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
  let (def_count, ref_count) = count_scip_occ_roles(scip_idx)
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
        ("definition_count", jint(def_count)),
        ("reference_count", jint(ref_count)),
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
              ("definition_count", jint(def_count)),
              ("reference_count", jint(ref_count)),
            ]),
          )
        }
        None => Ok(scip_idx)
      }
    }
  }
}

///|
fn count_scip_occ_roles(scip_idx : Json) -> (Int, Int) {
  let mut defs = 0
  let mut refs = 0
  for doc in jget_arr(scip_idx, "documents") {
    for occ in jget_arr(doc, "occurrences") {
      let roles = jget_int(occ, "symbol_roles").unwrap_or(0)
      if (roles & 1) != 0 {
        defs = defs + 1
      } else {
        refs = refs + 1
      }
    }
  }
  (defs, refs)
}

///|
enum CliPbVal {
  Varint(Int64)
  Chunk(Bytes)
}

///|
fn cli_decode_pb_fields(buf : Bytes) -> Result[Array[(Int, CliPbVal)], String] {
  let fields : Array[(Int, CliPbVal)] = []
  let n = buf.length()
  let mut i = 0
  fn read_varint() -> Result[Int64, String] {
    let mut shift = 0
    let mut val = 0L
    while true {
      if i >= n {
        return Err("Truncated varint in SCIP protobuf stream")
      }
      let b = buf[i].to_int()
      i = i + 1
      val = val | ((b & 0x7F).to_int64() << shift)
      if (b & 0x80) == 0 {
        return Ok(val)
      }
      shift = shift + 7
      if shift >= 64 {
        return Err("Varint overflow in SCIP protobuf stream")
      }
    }
    Ok(val)
  }
  while i < n {
    let tag = match read_varint() {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let fnum = (tag >> 3).to_int()
    let wtype = (tag & 7L).to_int()
    if wtype == 0 {
      let v = match read_varint() {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      fields.push((fnum, CliPbVal::Varint(v)))
    } else if wtype == 2 {
      let len = match read_varint() {
        Ok(x) => x.to_int()
        Err(e) => return Err(e)
      }
      if len < 0 || i + len > n {
        return Err("Truncated length-delimited field in SCIP protobuf stream")
      }
      let start = i
      let slice = Bytes::makei(len, k => buf[start + k])
      i = i + len
      fields.push((fnum, CliPbVal::Chunk(slice)))
    } else {
      return Err("Unsupported protobuf wire type \{wtype} at offset \{i}")
    }
  }
  Ok(fields)
}

///|
fn cli_decode_packed_ints(buf : Bytes) -> Result[Array[Int], String] {
  let out : Array[Int] = []
  let n = buf.length()
  let mut i = 0
  while i < n {
    let mut shift = 0
    let mut val = 0L
    while true {
      if i >= n {
        return Err("Truncated packed varint in SCIP range")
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
        return Err("Packed varint overflow in SCIP range")
      }
    }
  }
  Ok(out)
}

///|
/// Decode a Proto3 `.scip` binary index into the same SCIP JSON structure used by `build_scip_index`.
pub fn decode_scip_protobuf_to_json(buf : Bytes) -> Result[Json, String] {
  let top = match cli_decode_pb_fields(buf) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let mut meta_ver = 0
  let mut tool_name = ""
  let mut tool_ver = ""
  let tool_args : Array[String] = []
  let mut proj_root = ""
  let mut text_enc = 1
  let docs : Array[Json] = []

  for item in top {
    let (fnum, fval) = item
    if fnum == 1 {
      match fval {
        Chunk(mb) => {
          let mfields = match cli_decode_pb_fields(mb) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
          for mf in mfields {
            match mf {
              (1, Varint(v)) => meta_ver = v.to_int()
              (2, Chunk(tb)) => {
                let tfields = match cli_decode_pb_fields(tb) {
                  Ok(x) => x
                  Err(e) => return Err(e)
                }
                for tf in tfields {
                  match tf {
                    (1, Chunk(b)) => tool_name = @utf8.decode_lossy(b)
                    (2, Chunk(b)) => tool_ver = @utf8.decode_lossy(b)
                    (3, Chunk(b)) => tool_args.push(@utf8.decode_lossy(b))
                    _ => ()
                  }
                }
              }
              (3, Chunk(b)) => proj_root = @utf8.decode_lossy(b)
              (4, Varint(v)) => text_enc = v.to_int()
              _ => ()
            }
          }
        }
        _ => ()
      }
    } else if fnum == 2 {
      match fval {
        Chunk(db) => {
          let dfields = match cli_decode_pb_fields(db) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
          let mut rel_path = ""
          let mut lang = "moonbit"
          let mut pos_enc = 1
          let occs : Array[Json] = []
          let syms : Array[Json] = []
          for df in dfields {
            match df {
              (1, Chunk(b)) => rel_path = normalize_scip_rel_path(@utf8.decode_lossy(b))
              (2, Chunk(ob)) => {
                let ofields = match cli_decode_pb_fields(ob) {
                  Ok(x) => x
                  Err(e) => return Err(e)
                }
                let mut rng : Array[Int] = []
                let mut slr : Array[Int] = []
                let mut mlr : Array[Int] = []
                let mut sym = ""
                let mut roles = 0
                for of in ofields {
                  match of {
                    (1, Chunk(rb)) => {
                      let vals = match cli_decode_packed_ints(rb) {
                        Ok(vs) => vs
                        Err(e) => return Err(e)
                      }
                      for v in vals {
                        rng.push(v)
                      }
                    }
                    (1, Varint(v)) => rng.push(v.to_int())
                    (2, Chunk(b)) => sym = @utf8.decode_lossy(b)
                    (3, Varint(v)) => roles = v.to_int()
                    (8, Chunk(sb)) => {
                      let sfs = match cli_decode_pb_fields(sb) {
                        Ok(x) => x
                        Err(e) => return Err(e)
                      }
                      let mut l = 0
                      let mut sc = 0
                      let mut ec = 0
                      for sf in sfs {
                        match sf {
                          (1, Varint(v)) => l = v.to_int()
                          (2, Varint(v)) => sc = v.to_int()
                          (3, Varint(v)) => ec = v.to_int()
                          _ => ()
                        }
                      }
                      slr = [l, sc, ec]
                    }
                    (9, Chunk(mb)) => {
                      let mfs = match cli_decode_pb_fields(mb) {
                        Ok(x) => x
                        Err(e) => return Err(e)
                      }
                      let mut sl = 0
                      let mut sc = 0
                      let mut el = 0
                      let mut ec = 0
                      for mf in mfs {
                        match mf {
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
                let r_json : Array[Json] = []
                for rv in rng {
                  r_json.push(jint(rv))
                }
                occs.push(
                  jobj([
                    ("symbol", jstr(sym)),
                    ("symbol_roles", jint(roles)),
                    ("range", jarr(r_json)),
                  ]),
                )
              }
              (3, Chunk(sb)) => {
                let sfields = match cli_decode_pb_fields(sb) {
                  Ok(x) => x
                  Err(e) => return Err(e)
                }
                let mut sym = ""
                let dlines : Array[String] = []
                let mut kind = 0
                let mut dname = ""
                let mut sig_lang = "moonbit"
                let mut sig_text = ""
                for sf in sfields {
                  match sf {
                    (1, Chunk(b)) => sym = @utf8.decode_lossy(b)
                    (3, Chunk(b)) => dlines.push(@utf8.decode_lossy(b))
                    (5, Varint(v)) => kind = v.to_int()
                    (6, Chunk(b)) => dname = @utf8.decode_lossy(b)
                    (7, Chunk(sgb)) => {
                      let sgfs = match cli_decode_pb_fields(sgb) {
                        Ok(x) => x
                        Err(e) => return Err(e)
                      }
                      for sgf in sgfs {
                        match sgf {
                          (4, Chunk(b)) => sig_lang = @utf8.decode_lossy(b)
                          (5, Chunk(b)) => sig_text = @utf8.decode_lossy(b)
                          _ => ()
                        }
                      }
                    }
                    _ => ()
                  }
                }
                syms.push(
                  jobj([
                    ("symbol", jstr(sym)),
                    ("documentation", jstr_arr(dlines)),
                    ("relationships", jarr([])),
                    ("kind", jint(kind)),
                    ("display_name", jstr(dname)),
                    (
                      "signature_documentation",
                      jobj([("language", jstr(sig_lang)), ("text", jstr(sig_text))]),
                    ),
                  ]),
                )
              }
              (4, Chunk(b)) => lang = @utf8.decode_lossy(b)
              (6, Varint(v)) => pos_enc = v.to_int()
              _ => ()
            }
          }
          docs.push(
            jobj([
              ("language", jstr(lang)),
              ("relative_path", jstr(rel_path)),
              ("position_encoding", jint(pos_enc)),
              ("symbols", jarr(syms)),
              ("occurrences", jarr(occs)),
            ]),
          )
        }
        _ => ()
      }
    }
  }
  Ok(
    jobj([
      (
        "metadata",
        jobj([
          ("version", jint(meta_ver)),
          (
            "tool_info",
            jobj([
              ("name", jstr(tool_name)),
              ("version", jstr(tool_ver)),
              ("arguments", jstr_arr(tool_args)),
            ]),
          ),
          ("project_root", jstr(proj_root)),
          ("text_document_encoding", jint(text_enc)),
        ]),
      ),
      ("documents", jarr(docs)),
      ("external_symbols", jarr([])),
    ]),
  )
}

///|
fn extract_scip_occ_range(occ : Json) -> Array[Int] {
  let out : Array[Int] = []
  for item in jget_arr(occ, "range") {
    match item {
      Number(d, ..) => out.push(d.to_int())
      _ => ()
    }
  }
  if out.length() >= 3 {
    return out
  }
  match jget(occ, "single_line_range") {
    Some(slr) =>
      return [
        jget_int(slr, "line").unwrap_or(0),
        jget_int(slr, "start_character").unwrap_or(0),
        jget_int(slr, "end_character").unwrap_or(0),
      ]
    None => ()
  }
  match jget(occ, "multi_line_range") {
    Some(mlr) =>
      return [
        jget_int(mlr, "start_line").unwrap_or(0),
        jget_int(mlr, "start_character").unwrap_or(0),
        jget_int(mlr, "end_line").unwrap_or(0),
        jget_int(mlr, "end_character").unwrap_or(0),
      ]
    None => ()
  }
  out
}

///|
fn scip_range_to_json(rng : Array[Int]) -> Json {
  let arr : Array[Json] = []
  for v in rng {
    arr.push(jint(v))
  }
  jarr(arr)
}

///|
fn scip_range_hit_score(rng : Array[Int], line : Int, col_opt : Int?) -> (Int, Int, Int)? {
  let (sl, sc, el, ec) = if rng.length() == 3 {
    (rng[0], rng[1], rng[0], rng[2])
  } else if rng.length() >= 4 {
    (rng[0], rng[1], rng[2], rng[3])
  } else {
    return None
  }
  if line < sl || line > el {
    return None
  }
  let line_span = el - sl
  let col_span = if sl == el { ec - sc } else { 1000000 }
  match col_opt {
    Some(col) => {
      if line == sl && col < sc {
        return None
      }
      if line == el && col > ec {
        return None
      }
      let boundary = if line == el && col == ec && !(sl == el && sc == ec) { 1 } else { 0 }
      Some((boundary, line_span, col_span))
    }
    None => Some((0, line_span, col_span))
  }
}

///|
fn load_scip_index_file(index_path : String) -> Result[(Json, String), String] {
  let bytes = match read_file_bytes(index_path) {
    Ok(b) => b
    Err(e) => return Err("Cannot read SCIP index '\{index_path}': \{e}")
  }
  let mut first_non_ws : Int = -1
  let probe_len = if bytes.length() < 64 { bytes.length() } else { 64 }
  for i = 0; i < probe_len; i = i + 1 {
    let b = bytes[i].to_int()
    if b != 32 && b != 9 && b != 10 && b != 13 {
      first_non_ws = b
      break
    }
  }
  if first_non_ws == 123 {
    // '{' -> SCIP JSON
    let text = @utf8.decode_lossy(bytes)
    match parse_json_str(text) {
      Ok(j) => Ok((j, "scip-json"))
      Err(e) => Err("Invalid SCIP JSON in '\{index_path}': \{e}")
    }
  } else {
    match decode_scip_protobuf_to_json(bytes) {
      Ok(j) => Ok((j, "scip-protobuf"))
      Err(e) => Err("Invalid SCIP protobuf in '\{index_path}': \{e}")
    }
  }
}

///|
fn collect_symbol_locations(
  scip_idx : Json,
  target_sym : String,
) -> (Array[Json], Array[Json], Json?) {
  let defs : Array[Json] = []
  let refs : Array[Json] = []
  let mut sym_info : Json? = None
  for doc in jget_arr(scip_idx, "documents") {
    let rel = normalize_scip_rel_path(jget_str_or(doc, "relative_path", ""))
    if sym_info is None {
      for s in jget_arr(doc, "symbols") {
        if jget_str_or(s, "symbol", "") == target_sym {
          sym_info = Some(s)
          break
        }
      }
    }
    for occ in jget_arr(doc, "occurrences") {
      if jget_str_or(occ, "symbol", "") != target_sym {
        continue
      }
      let roles = jget_int(occ, "symbol_roles").unwrap_or(0)
      let rng = extract_scip_occ_range(occ)
      let loc = jobj([
        ("relative_path", jstr(rel)),
        ("symbol", jstr(target_sym)),
        ("symbol_roles", jint(roles)),
        ("range", scip_range_to_json(rng)),
      ])
      if (roles & 1) != 0 {
        defs.push(loc)
      } else {
        refs.push(loc)
      }
    }
  }
  (defs, refs, sym_info)
}

///|
/// Live CLI consumer for `.scip` binary and `.scip.json` exports:
/// supports symbol lookup (`--symbol`), position go-to-definition (`--file --line [--col]`),
/// workspace symbol search (`--query`), and index summaries.
pub fn cmd_scip_query(
  index_path : String,
  symbol : String?,
  file : String?,
  line : Int?,
  col : Int?,
  query : String?,
) -> Result[Json, String] {
  let (scip_idx, fmt) = match load_scip_index_file(index_path) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  match symbol {
    Some(sym_arg) => {
      let mut resolved_sym = sym_arg
      let mut found_exact = false
      for doc in jget_arr(scip_idx, "documents") {
        for s in jget_arr(doc, "symbols") {
          if jget_str_or(s, "symbol", "") == sym_arg {
            found_exact = true
            break
          }
        }
      }
      if !found_exact {
        for doc in jget_arr(scip_idx, "documents") {
          for s in jget_arr(doc, "symbols") {
            if jget_str_or(s, "display_name", "") == sym_arg {
              resolved_sym = jget_str_or(s, "symbol", sym_arg)
              found_exact = true
              break
            }
          }
          if found_exact {
            break
          }
        }
      }
      let (defs, refs, sym_info) = collect_symbol_locations(scip_idx, resolved_sym)
      return Ok(
        jobj([
          ("ok", jbool(true)),
          ("mode", jstr("symbol")),
          ("index", jstr(index_path)),
          ("format", jstr(fmt)),
          ("symbol", jstr(resolved_sym)),
          ("symbol_info", sym_info.unwrap_or(jnull())),
          ("definitions", jarr(defs)),
          ("references", jarr(refs)),
          ("definition_count", jint(defs.length())),
          ("reference_count", jint(refs.length())),
        ]),
      )
    }
    None => ()
  }

  match (file, line) {
    (Some(f_raw), Some(ln)) => {
      let target_file = normalize_scip_rel_path(f_raw)
      let hits : Array[((Int, Int, Int), String, Int, Array[Int])] = []
      for doc in jget_arr(scip_idx, "documents") {
        let rel = normalize_scip_rel_path(jget_str_or(doc, "relative_path", ""))
        if rel != target_file {
          continue
        }
        for occ in jget_arr(doc, "occurrences") {
          let rng = extract_scip_occ_range(occ)
          match scip_range_hit_score(rng, ln, col) {
            Some(score) =>
              hits.push((
                score,
                jget_str_or(occ, "symbol", ""),
                jget_int(occ, "symbol_roles").unwrap_or(0),
                rng,
              ))
            None => ()
          }
        }
      }
      hits.sort_by((a, b) => {
        if a.0.0 != b.0.0 {
          a.0.0.compare(b.0.0)
        } else if a.0.1 != b.0.1 {
          a.0.1.compare(b.0.1)
        } else if a.0.2 != b.0.2 {
          a.0.2.compare(b.0.2)
        } else {
          lex_compare(a.1, b.1)
        }
      })
      let match_entries : Array[Json] = []
      for h in hits {
        let (_, sym_s, roles, rng) = h
        let (defs, refs, sym_info) = collect_symbol_locations(scip_idx, sym_s)
        match_entries.push(
          jobj([
            ("symbol", jstr(sym_s)),
            ("symbol_roles", jint(roles)),
            ("occurrence_range", scip_range_to_json(rng)),
            ("symbol_info", sym_info.unwrap_or(jnull())),
            ("definitions", jarr(defs)),
            ("references", jarr(refs)),
          ]),
        )
      }
      let primary = if match_entries.is_empty() { jnull() } else { match_entries[0] }
      return Ok(
        jobj([
          ("ok", jbool(true)),
          ("mode", jstr("position")),
          ("index", jstr(index_path)),
          ("format", jstr(fmt)),
          ("file", jstr(target_file)),
          ("line", jint(ln)),
          ("match_count", jint(match_entries.length())),
          ("primary", primary),
          ("matches", jarr(match_entries)),
        ]),
      )
    }
    (Some(_), None) => return Err("scip-query --file requires --line <n>")
    _ => ()
  }

  match query {
    Some(q_raw) => {
      let q = ascii_lower(q_raw)
      let matches : Array[(String, Json)] = []
      for doc in jget_arr(scip_idx, "documents") {
        let rel = normalize_scip_rel_path(jget_str_or(doc, "relative_path", ""))
        for s in jget_arr(doc, "symbols") {
          let sym = jget_str_or(s, "symbol", "")
          let dname = jget_str_or(s, "display_name", "")
          let sig_text = match jget(s, "signature_documentation") {
            Some(sd) => jget_str_or(sd, "text", "")
            None => ""
          }
          let hit = q.is_empty() ||
            ascii_lower(dname).contains(q) ||
            ascii_lower(sym).contains(q) ||
            ascii_lower(sig_text).contains(q)
          if hit {
            let (defs, refs, _) = collect_symbol_locations(scip_idx, sym)
            matches.push((
              sym,
              jobj([
                ("symbol", jstr(sym)),
                ("display_name", jstr(dname)),
                ("kind", jint(jget_int(s, "kind").unwrap_or(0))),
                ("relative_path", jstr(rel)),
                ("signature", jstr(sig_text)),
                ("documentation", jstr_arr(jget_str_arr(s, "documentation"))),
                ("definitions", jarr(defs)),
                ("reference_count", jint(refs.length())),
              ]),
            ))
          }
        }
      }
      matches.sort_by((a, b) => lex_compare(a.0, b.0))
      let out_matches : Array[Json] = []
      for m in matches {
        out_matches.push(m.1)
      }
      return Ok(
        jobj([
          ("ok", jbool(true)),
          ("mode", jstr("search")),
          ("index", jstr(index_path)),
          ("format", jstr(fmt)),
          ("query", jstr(q_raw)),
          ("count", jint(out_matches.length())),
          ("matches", jarr(out_matches)),
        ]),
      )
    }
    None => ()
  }

  let docs = jget_arr(scip_idx, "documents")
  let mut sym_count = 0
  for d in docs {
    sym_count = sym_count + jget_arr(d, "symbols").length()
  }
  let (def_count, ref_count) = count_scip_occ_roles(scip_idx)
  let meta = jget(scip_idx, "metadata").unwrap_or(jobj([]))
  Ok(
    jobj([
      ("ok", jbool(true)),
      ("mode", jstr("summary")),
      ("index", jstr(index_path)),
      ("format", jstr(fmt)),
      ("project_root", jstr(jget_str_or(meta, "project_root", ""))),
      ("tool_info", jget(meta, "tool_info").unwrap_or(jobj([]))),
      ("document_count", jint(docs.length())),
      ("symbol_count", jint(sym_count)),
      ("occurrence_count", jint(def_count + ref_count)),
      ("definition_count", jint(def_count)),
      ("reference_count", jint(ref_count)),
    ]),
  )
}

///|
/// Live CLI consumer validating an OGS 1.1.0 YAML or JSON model against all upstream rules.
pub fn cmd_ogs_check(file_path : String) -> Result[Json, String] {
  let raw = match read_file_str(file_path) {
    Ok(s) => s
    Err(e) => return Err("Cannot read OGS file '\{file_path}': \{e}")
  }
  let trimmed = raw.trim().to_owned()
  let (doc, fmt) = if file_path.has_suffix(".json") || trimmed.has_prefix("{") {
    match parse_json_str(raw) {
      Ok(j) => (j, "ogs-json")
      Err(e) => return Err("Failed parsing OGS JSON '\{file_path}': \{e}")
    }
  } else {
    match parse_simple_yaml(raw) {
      Ok(j) => (j, "ogs-yaml")
      Err(e) => return Err("Failed parsing OGS YAML '\{file_path}': \{e}")
    }
  }
  let errs = validate_ogs_document(doc)
  if !errs.is_empty() {
    return Err(
      "OGS 1.1.0 validation failed for '\{file_path}' (\{errs.length()} errors): " +
      join_strings(errs, "; "),
    )
  }
  let node_count = match jget_obj(doc, "nodes") {
    Some(nm) => nm.length()
    None => 0
  }
  let rel_count = match jget_obj(doc, "relationships") {
    Some(rm) => rm.length()
    None => 0
  }
  Ok(
    jobj([
      ("ok", jbool(true)),
      ("valid", jbool(true)),
      ("file", jstr(file_path)),
      ("format", jstr(fmt)),
      ("schema", jstr(jget_str_or(doc, "schema", ""))),
      ("version", jstr(jget_str_or(doc, "version", ""))),
      ("id", jstr(jget_str_or(doc, "id", ""))),
      ("node_count", jint(node_count)),
      ("relationship_count", jint(rel_count)),
      ("error_count", jint(0)),
      ("errors", jarr([])),
    ]),
  )
}

///|
struct CliCypherNode {
  revision : String
  entity_id : String
  label : String
  properties : Map[String, String]
}

///|
struct CliCypherEdge {
  edge_id : String
  rel_type : String
  revision : String
  provenance : String
  from_label : String
  from_id : String
  to_label : String
  to_id : String
  properties : Map[String, String]
}

///|
struct CliCypherGraph {
  revision : String?
  constraint_count : Int
  index_count : Int
  nodes : Map[String, CliCypherNode]
  edges : Array[CliCypherEdge]
}

///|
fn cli_cy_skip_ws(s : String, start : Int) -> Int {
  let mut i = start
  while i < s.length() && is_ws(s[i].to_int()) {
    i = i + 1
  }
  i
}

///|
fn cli_cy_read_ident(s : String, start : Int) -> (String, Int) {
  let i = cli_cy_skip_ws(s, start)
  if i >= s.length() {
    return ("", i)
  }
  if s[i] == '`' {
    let sb = StringBuilder()
    let mut j = i + 1
    while j < s.length() {
      if s[j] == '`' {
        if j + 1 < s.length() && s[j + 1] == '`' {
          sb.write_char('`')
          j = j + 2
        } else {
          return (sb.to_string(), j + 1)
        }
      } else {
        sb.write_char(s[j].to_int().unsafe_to_char())
        j = j + 1
      }
    }
    return (sb.to_string(), j)
  }
  let mut j = i
  while j < s.length() {
    let c = s[j].to_int()
    if !(is_ascii_alnum(c) || c == 95 || c == 45) {
      break
    }
    j = j + 1
  }
  (substr(s, i, j), j)
}

///|
fn cli_cy_read_val(s : String, start : Int) -> Result[(String, Int), String] {
  let i = cli_cy_skip_ws(s, start)
  if i >= s.length() {
    return Err("Unexpected end of Cypher value")
  }
  if s[i] == '\'' {
    let sb = StringBuilder()
    let mut j = i + 1
    while j < s.length() {
      let ch = s[j]
      if ch == '\\' && j + 1 < s.length() {
        let nxt = s[j + 1]
        if nxt == '\'' {
          sb.write_char('\'')
        } else if nxt == '\\' {
          sb.write_char('\\')
        } else if nxt == 'n' {
          sb.write_char('\n')
        } else if nxt == 'r' {
          sb.write_char('\r')
        } else if nxt == 't' {
          sb.write_char('\t')
        } else {
          sb.write_char(nxt.to_int().unsafe_to_char())
        }
        j = j + 2
      } else if ch == '\'' {
        return Ok((sb.to_string(), j + 1))
      } else {
        sb.write_char(ch.to_int().unsafe_to_char())
        j = j + 1
      }
    }
    return Err("Unterminated Cypher string literal")
  }
  let mut j = i
  while j < s.length() {
    let ch = s[j]
    if ch == ',' || ch == '}' || ch == ')' || ch == ']' || ch == ';' || is_ws(ch.to_int()) {
      break
    }
    j = j + 1
  }
  Ok((substr(s, i, j), j))
}

///|
fn cli_cy_parse_map(s : String, start : Int) -> Result[(Map[String, String], Int), String] {
  let props : Map[String, String] = Map([])
  let mut i = cli_cy_skip_ws(s, start)
  if i >= s.length() || s[i] != '{' {
    return Ok((props, i))
  }
  i = i + 1
  while i < s.length() {
    i = cli_cy_skip_ws(s, i)
    if i < s.length() && s[i] == '}' {
      return Ok((props, i + 1))
    }
    let (k, next_i) = cli_cy_read_ident(s, i)
    if k.is_empty() {
      return Err("Expected key in Cypher property map")
    }
    i = cli_cy_skip_ws(s, next_i)
    if i >= s.length() || s[i] != ':' {
      return Err("Expected ':' after Cypher property '\{k}'")
    }
    let (v, after_v) = match cli_cy_read_val(s, i + 1) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    props[k] = v
    i = cli_cy_skip_ws(s, after_v)
    if i < s.length() && s[i] == ',' {
      i = i + 1
    } else if i < s.length() && s[i] == '}' {
      return Ok((props, i + 1))
    } else {
      return Err("Expected ',' or '}' in Cypher property map")
    }
  }
  Err("Unterminated Cypher property map")
}

///|
fn cli_cy_parse_node_pat(
  s : String,
  start : Int,
) -> Result[(String, Map[String, String], Int), String] {
  let mut i = cli_cy_skip_ws(s, start)
  if i >= s.length() || s[i] != '(' {
    return Err("Expected '(' in Cypher node pattern")
  }
  let (_, after_var) = cli_cy_read_ident(s, i + 1)
  i = cli_cy_skip_ws(s, after_var)
  let mut label = "Entity"
  if i < s.length() && s[i] == ':' {
    let (lbl, after_lbl) = cli_cy_read_ident(s, i + 1)
    label = lbl
    i = cli_cy_skip_ws(s, after_lbl)
  }
  let (props, after_props) = match cli_cy_parse_map(s, i) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  i = cli_cy_skip_ws(s, after_props)
  if i >= s.length() || s[i] != ')' {
    return Err("Expected ')' closing Cypher node pattern")
  }
  Ok((label, props, i + 1))
}

///|
fn cli_cy_parse_set(
  s : String,
  start : Int,
  target : Map[String, String],
) -> Result[Int, String] {
  let mut i = cli_cy_skip_ws(s, start)
  if i + 3 > s.length() || ascii_lower(substr(s, i, i + 3)) != "set" {
    return Ok(i)
  }
  if i + 3 < s.length() && !is_ws(s[i + 3].to_int()) {
    return Ok(i)
  }
  i = i + 3
  while i < s.length() {
    i = cli_cy_skip_ws(s, i)
    if i >= s.length() {
      break
    }
    let (_, after_var) = cli_cy_read_ident(s, i)
    i = cli_cy_skip_ws(s, after_var)
    if i >= s.length() || s[i] != '.' {
      return Err("Expected '.' in Cypher SET clause")
    }
    let (prop_name, after_prop) = cli_cy_read_ident(s, i + 1)
    i = cli_cy_skip_ws(s, after_prop)
    if i >= s.length() || s[i] != '=' {
      return Err("Expected '=' in Cypher SET clause for '\{prop_name}'")
    }
    let (val, after_val) = match cli_cy_read_val(s, i + 1) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    target[prop_name] = val
    i = cli_cy_skip_ws(s, after_val)
    if i < s.length() && s[i] == ',' {
      i = i + 1
    } else {
      break
    }
  }
  Ok(i)
}

///|
/// Parse exported Neo4j Cypher statements into an offline queryable graph projection.
pub fn parse_and_project_cypher_cli(script : String) -> Result[CliCypherGraph, String] {
  let mut revision : String? = None
  let cleaned = StringBuilder()
  for line in split_lines(script) {
    let tr = line.trim().to_owned()
    if tr.has_prefix("// Revision:") {
      let r = substr(tr, 12, tr.length()).trim().to_owned()
      if !r.is_empty() {
        revision = Some(r)
      }
      continue
    }
    if tr.has_prefix("//") {
      continue
    }
    cleaned.write_string(line)
    cleaned.write_char('\n')
  }
  let body = cleaned.to_string()
  let stmts : Array[String] = []
  let mut cur = StringBuilder()
  let mut in_sq = false
  let mut in_bt = false
  let mut idx = 0
  while idx < body.length() {
    let ch = body[idx]
    if in_sq {
      cur.write_char(ch.to_int().unsafe_to_char())
      if ch == '\\' && idx + 1 < body.length() {
        idx = idx + 1
        cur.write_char(body[idx].to_int().unsafe_to_char())
      } else if ch == '\'' {
        in_sq = false
      }
    } else if in_bt {
      cur.write_char(ch.to_int().unsafe_to_char())
      if ch == '`' {
        in_bt = false
      }
    } else if ch == '\'' {
      in_sq = true
      cur.write_char('\'')
    } else if ch == '`' {
      in_bt = true
      cur.write_char('`')
    } else if ch == ';' {
      let st = cur.to_string().trim().to_owned()
      if !st.is_empty() {
        stmts.push(st)
      }
      cur = StringBuilder()
    } else {
      cur.write_char(ch.to_int().unsafe_to_char())
    }
    idx = idx + 1
  }
  let tail = cur.to_string().trim().to_owned()
  if !tail.is_empty() {
    stmts.push(tail)
  }

  let mut constraint_count = 0
  let mut index_count = 0
  let nodes : Map[String, CliCypherNode] = Map([])
  let edges : Array[CliCypherEdge] = []
  let edge_idx : Map[String, Int] = Map([])

  for stmt in stmts {
    let low = ascii_lower(stmt)
    if low.has_prefix("create constraint ") {
      constraint_count = constraint_count + 1
      continue
    }
    if low.has_prefix("create index ") {
      index_count = index_count + 1
      continue
    }
    if low.has_prefix("merge ") {
      let (label, props, after_pat) = match cli_cy_parse_node_pat(stmt, 5) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      match cli_cy_parse_set(stmt, after_pat, props) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let rev = match props.get("revision") {
        Some(r) => r
        None => return Err("Cypher node MERGE missing 'revision'")
      }
      let eid = match props.get("entity_id") {
        Some(id) => id
        None => return Err("Cypher node MERGE missing 'entity_id'")
      }
      match revision {
        Some(expected) =>
          if expected != rev {
            return Err("Cross-revision Cypher node '\{eid}': '\{rev}' != '\{expected}'")
          }
        None => revision = Some(rev)
      }
      match nodes.get(eid) {
        Some(existing) => props.each((k, v) => existing.properties[k] = v)
        None =>
          nodes[eid] = { revision: rev, entity_id: eid, label, properties: props }
      }
    } else if low.has_prefix("match ") {
      let (from_label, from_props, after_a) = match cli_cy_parse_node_pat(stmt, 5) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let comma_pos = cli_cy_skip_ws(stmt, after_a)
      if comma_pos >= stmt.length() || stmt[comma_pos] != ',' {
        return Err("Expected ',' between MATCH endpoints")
      }
      let (to_label, to_props, after_b) = match cli_cy_parse_node_pat(stmt, comma_pos + 1) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let merge_pos = cli_cy_skip_ws(stmt, after_b)
      if merge_pos + 5 > stmt.length() ||
        ascii_lower(substr(stmt, merge_pos, merge_pos + 5)) != "merge" {
        return Err("Expected MERGE after MATCH endpoints")
      }
      let lb = str_find(stmt, "-[", start=merge_pos + 5)
      if lb < 0 {
        return Err("Expected '-[' starting Cypher relationship pattern")
      }
      let (_, after_rvar) = cli_cy_read_ident(stmt, lb + 2)
      let colon_pos = cli_cy_skip_ws(stmt, after_rvar)
      if colon_pos >= stmt.length() || stmt[colon_pos] != ':' {
        return Err("Expected ':' before Cypher relationship type")
      }
      let (rel_type, after_rtype) = cli_cy_read_ident(stmt, colon_pos + 1)
      let low_rt = ascii_lower(rel_type)
      if low_rt == "proves" || low_rt == "verifies" {
        return Err("Forbidden unqualified Cypher relationship '\{rel_type}'")
      }
      let (rel_props, after_rprops) = match cli_cy_parse_map(stmt, after_rtype) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let arrow_end = str_find(stmt, "]->(", start=after_rprops)
      if arrow_end < 0 {
        return Err("Expected ']->(' in Cypher relationship pattern")
      }
      let close_t = str_find(stmt, ")", start=arrow_end + 4)
      if close_t < 0 {
        return Err("Expected ')' closing Cypher relationship target")
      }
      match cli_cy_parse_set(stmt, close_t + 1, rel_props) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let from_rev = from_props.get("revision").unwrap_or("")
      let to_rev = to_props.get("revision").unwrap_or("")
      let rel_rev = rel_props.get("revision").unwrap_or(from_rev)
      if from_rev != to_rev || from_rev != rel_rev || rel_rev.is_empty() {
        return Err("Cross-revision Cypher edge rejected")
      }
      match revision {
        Some(expected) =>
          if expected != rel_rev {
            return Err("Cypher edge revision '\{rel_rev}' != '\{expected}'")
          }
        None => revision = Some(rel_rev)
      }
      let from_id = from_props.get("entity_id").unwrap_or("")
      let to_id = to_props.get("entity_id").unwrap_or("")
      let edge_id = rel_props.get("edge_id").unwrap_or("")
      let provenance = rel_props.get("provenance").unwrap_or("")
      let dedup_key = "\{edge_id}|\{rel_type}|\{provenance}|\{from_id}|\{to_id}"
      match edge_idx.get(dedup_key) {
        Some(ei) => rel_props.each((k, v) => edges[ei].properties[k] = v)
        None => {
          edge_idx[dedup_key] = edges.length()
          edges.push({
            edge_id,
            rel_type,
            revision: rel_rev,
            provenance,
            from_label,
            from_id,
            to_label,
            to_id,
            properties: rel_props,
          })
        }
      }
    } else {
      return Err("Unsupported Cypher statement: \{stmt}")
    }
  }
  Ok({ revision, constraint_count, index_count, nodes, edges })
}

///|
fn cli_cypher_node_to_json(n : CliCypherNode) -> Json {
  let pm : Map[String, Json] = Map([])
  n.properties.each((k, v) => pm[k] = jstr(v))
  jobj([
    ("entity_id", jstr(n.entity_id)),
    ("label", jstr(n.label)),
    ("revision", jstr(n.revision)),
    ("properties", Json::object(pm)),
  ])
}

///|
fn cli_cypher_edge_to_json(e : CliCypherEdge) -> Json {
  let pm : Map[String, Json] = Map([])
  e.properties.each((k, v) => pm[k] = jstr(v))
  jobj([
    ("edge_id", jstr(e.edge_id)),
    ("rel_type", jstr(e.rel_type)),
    ("revision", jstr(e.revision)),
    ("provenance", jstr(e.provenance)),
    ("from_id", jstr(e.from_id)),
    ("from_label", jstr(e.from_label)),
    ("to_id", jstr(e.to_id)),
    ("to_label", jstr(e.to_label)),
    ("properties", Json::object(pm)),
  ])
}

///|
fn cli_cypher_consistency(g : CliCypherGraph) -> Array[String] {
  let errs : Array[String] = []
  for e in g.edges {
    if g.nodes.get(e.from_id) is None {
      errs.push("Edge '\{e.edge_id}' dangling source node '\{e.from_id}'")
    }
    if g.nodes.get(e.to_id) is None {
      errs.push("Edge '\{e.edge_id}' dangling target node '\{e.to_id}'")
    }
    if e.provenance.is_empty() {
      errs.push("Edge '\{e.edge_id}' missing provenance")
    }
  }
  errs
}

///|
/// Live CLI consumer loading exported Cypher statements into an offline queryable graph.
pub fn cmd_cypher_query(
  file_path : String,
  node_id : String?,
  _stats : Bool,
) -> Result[Json, String] {
  let raw = match read_file_str(file_path) {
    Ok(s) => s
    Err(e) => return Err("Cannot read Cypher file '\{file_path}': \{e}")
  }
  let g = match parse_and_project_cypher_cli(raw) {
    Ok(graph) => graph
    Err(e) => return Err("Failed projecting Cypher file '\{file_path}': \{e}")
  }
  let consistency = cli_cypher_consistency(g)

  match node_id {
    Some(nid) => {
      let node = match g.nodes.get(nid) {
        Some(n) => n
        None => return Err("Node not found in Cypher projection: '\{nid}'")
      }
      let out_edges : Array[Json] = []
      let in_edges : Array[Json] = []
      let neighbor_ids : Array[String] = []
      let seen_nb : Map[String, Bool] = Map([])
      for e in g.edges {
        if e.from_id == nid {
          out_edges.push(cli_cypher_edge_to_json(e))
          if seen_nb.get(e.to_id) is None {
            seen_nb[e.to_id] = true
            neighbor_ids.push(e.to_id)
          }
        }
        if e.to_id == nid {
          in_edges.push(cli_cypher_edge_to_json(e))
          if seen_nb.get(e.from_id) is None {
            seen_nb[e.from_id] = true
            neighbor_ids.push(e.from_id)
          }
        }
      }
      sort_strings_lex(neighbor_ids)
      let neighbors : Array[Json] = []
      for nbid in neighbor_ids {
        match g.nodes.get(nbid) {
          Some(nb) => neighbors.push(cli_cypher_node_to_json(nb))
          None => ()
        }
      }
      Ok(
        jobj([
          ("ok", jbool(true)),
          ("mode", jstr("node")),
          ("file", jstr(file_path)),
          ("revision", jstr(g.revision.unwrap_or(""))),
          ("node", cli_cypher_node_to_json(node)),
          ("outgoing_edges", jarr(out_edges)),
          ("incoming_edges", jarr(in_edges)),
          ("neighbors", jarr(neighbors)),
          ("consistency_errors", jstr_arr(consistency)),
        ]),
      )
    }
    None => {
      let label_counts : Map[String, Int] = Map([])
      g.nodes.each((_k, n) => label_counts[n.label] = label_counts.get(n.label).unwrap_or(0) + 1)
      let rel_counts : Map[String, Int] = Map([])
      let prov_counts : Map[String, Int] = Map([])
      for e in g.edges {
        rel_counts[e.rel_type] = rel_counts.get(e.rel_type).unwrap_or(0) + 1
        prov_counts[e.provenance] = prov_counts.get(e.provenance).unwrap_or(0) + 1
      }
      let lc_m : Map[String, Json] = Map([])
      label_counts.each((k, v) => lc_m[k] = jint(v))
      let rc_m : Map[String, Json] = Map([])
      rel_counts.each((k, v) => rc_m[k] = jint(v))
      let pc_m : Map[String, Json] = Map([])
      prov_counts.each((k, v) => pc_m[k] = jint(v))
      Ok(
        jobj([
          ("ok", jbool(true)),
          ("mode", jstr("stats")),
          ("file", jstr(file_path)),
          ("revision", jstr(g.revision.unwrap_or(""))),
          ("node_count", jint(g.nodes.length())),
          ("edge_count", jint(g.edges.length())),
          ("constraint_count", jint(g.constraint_count)),
          ("index_count", jint(g.index_count)),
          ("label_counts", Json::object(lc_m)),
          ("rel_type_counts", Json::object(rc_m)),
          ("provenance_counts", Json::object(pc_m)),
          ("consistency_errors", jstr_arr(consistency)),
        ]),
      )
    }
  }
}
