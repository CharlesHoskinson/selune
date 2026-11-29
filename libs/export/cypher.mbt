///|
fn cypher_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('\'')
  for ch in s {
    match ch {
      '\'' => sb.write_string("\\'")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('\'')
  sb.to_string()
}

///|
/// Generate a disposable, idempotent Neo4j Cypher projection script for one revision.
/// NEVER part of the commit path; preserves single-revision scope and distinct provenance classes.
pub fn export_neo4j_cypher(
  revision : String,
  entities : Array[@facts.EntityRecord],
  edges : Array[@facts.EdgeRecord],
) -> String raise @facts.FactError {
  @facts.validate_revision_id(revision)
  let sb = StringBuilder()
  sb.write_string(
    "// GENERATED DISPOSABLE NEO4J PROJECTION — DO NOT TREAT AS AUTHORITATIVE\n",
  )
  sb.write_string(
    "// Source of truth: Git + moonbit-source-facts/1 shards. Never in the commit path.\n",
  )
  sb.write_string("// Revision: \{revision}\n\n")
  sb.write_string(
    "CREATE CONSTRAINT def_ver_rev_key IF NOT EXISTS FOR (n:DefinitionVersion) REQUIRE (n.revision, n.entity_id) IS NODE KEY;\n",
  )
  sb.write_string(
    "CREATE CONSTRAINT logical_def_rev_key IF NOT EXISTS FOR (n:LogicalDefinition) REQUIRE (n.revision, n.entity_id) IS NODE KEY;\n",
  )
  sb.write_string(
    "CREATE CONSTRAINT evidence_rev_key IF NOT EXISTS FOR (n:Evidence) REQUIRE (n.revision, n.entity_id) IS NODE KEY;\n",
  )
  sb.write_string(
    "CREATE INDEX entity_provenance_idx IF NOT EXISTS FOR (n:DefinitionVersion) ON (n.revision, n.provenance);\n\n",
  )

  let sorted_ents = entities.copy()
  sorted_ents.sort_by(fn(a, b) {
    let cmp = @facts.lex_compare(a.entity_id, b.entity_id)
    if cmp != 0 {
      cmp
    } else {
      @facts.lex_compare(a.provenance.to_wire(), b.provenance.to_wire())
    }
  })

  let label_by_id : Map[String, String] = Map([])
  for e in sorted_ents {
    if e.revision != revision {
      raise @facts.FactError::CrossRevisionEdge(
        "Entity '\{e.entity_id}' revision '\{e.revision}' != '\{revision}' in Neo4j export",
      )
    }
    let lbl = e.entity_type.to_label()
    label_by_id.set(e.entity_id, lbl)
    sb.write_string("MERGE (n:`\{lbl}` {revision: ")
    sb.write_string(cypher_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(cypher_escape(e.entity_id))
    sb.write_string("}) SET n.provenance = ")
    sb.write_string(cypher_escape(e.provenance.to_wire()))
    sb.write_string(", n.package = ")
    sb.write_string(cypher_escape(e.package_name))
    match e.logical_id {
      Some(v) => {
        sb.write_string(", n.logical_id = ")
        sb.write_string(cypher_escape(v))
      }
      None => ()
    }
    match e.interface_digest {
      Some(v) => {
        sb.write_string(", n.interface_digest = ")
        sb.write_string(cypher_escape(v))
      }
      None => ()
    }
    match e.body_digest {
      Some(v) => {
        sb.write_string(", n.body_digest = ")
        sb.write_string(cypher_escape(v))
      }
      None => ()
    }
    match e.signature {
      Some(v) => {
        sb.write_string(", n.signature = ")
        sb.write_string(cypher_escape(v))
      }
      None => ()
    }
    sb.write_string(";\n")
  }

  sb.write_char('\n')
  let sorted_edges = edges.copy()
  sorted_edges.sort_by(fn(a, b) {
    let cmp = @facts.lex_compare(a.edge_id, b.edge_id)
    if cmp != 0 {
      cmp
    } else {
      let c2 = @facts.lex_compare(a.rel_type.to_wire(), b.rel_type.to_wire())
      if c2 != 0 {
        c2
      } else {
        @facts.lex_compare(a.provenance.to_wire(), b.provenance.to_wire())
      }
    }
  })

  for ed in sorted_edges {
    if ed.revision != revision ||
      ed.from_revision != revision ||
      ed.to_revision != revision {
      raise @facts.FactError::CrossRevisionEdge(
        "Cross-revision edge '\{ed.edge_id}' rejected in Neo4j export",
      )
    }
    let from_lbl = label_by_id.get(ed.from_id).unwrap_or("Entity")
    let to_lbl = label_by_id.get(ed.to_id).unwrap_or("Entity")
    let rel = ed.rel_type.to_wire()
    sb.write_string("MATCH (a:`\{from_lbl}` {revision: ")
    sb.write_string(cypher_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(cypher_escape(ed.from_id))
    sb.write_string("}), (b:`\{to_lbl}` {revision: ")
    sb.write_string(cypher_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(cypher_escape(ed.to_id))
    sb.write_string("}) MERGE (a)-[r:`\{rel}` {edge_id: ")
    sb.write_string(cypher_escape(ed.edge_id))
    sb.write_string(", revision: ")
    sb.write_string(cypher_escape(revision))
    sb.write_string(", provenance: ")
    sb.write_string(cypher_escape(ed.provenance.to_wire()))
    sb.write_string("}]->(b)")
    let edge_sets : Array[String] = []
    match ed.call_site_file {
      Some(f) => edge_sets.push("r.`call_site_file` = " + cypher_escape(f))
      None => ()
    }
    match ed.call_site_line {
      Some(l) => edge_sets.push("r.`call_site_line` = " + l.to_string())
      None => ()
    }
    match ed.call_site_col {
      Some(c) => edge_sets.push("r.`call_site_col` = " + c.to_string())
      None => ()
    }
    for kv in ed.extra_props {
      edge_sets.push("r.`" + kv.0 + "` = " + cypher_escape(kv.1))
    }
    if edge_sets.length() > 0 {
      sb.write_string(" SET ")
      for i = 0; i < edge_sets.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        sb.write_string(edge_sets[i])
      }
    }
    sb.write_string(";\n")
  }
  sb.to_string()
}

///|
/// Parse a revision snapshot JSON (`{revision, entities, edges}`) into typed records
/// (enforcing no unqualified `PROVES`/`verifies` and valid provenances) and emit Cypher.
pub fn export_neo4j_cypher_from_snapshot(
  snapshot : Json,
) -> String raise @facts.FactError {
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
      export_neo4j_cypher(rev, ents, edges)
    }
    _ => raise @facts.FactError::ParseError("Snapshot must be a JSON object")
  }
}

///|
/// Parsed Cypher schema declaration (`CREATE CONSTRAINT` or `CREATE INDEX`).
#derive(Debug, Eq)
pub(all) struct CypherConstraint {
  kind : String
  name : String
  label : String
  properties : Array[String]
}

///|
/// Projected in-memory node materialized from Cypher `MERGE` statements.
#derive(Debug, Eq)
pub(all) struct CypherNode {
  revision : String
  entity_id : String
  label : String
  properties : Map[String, String]
}

///|
/// Projected in-memory relationship materialized from Cypher `MATCH ... MERGE` statements.
#derive(Debug, Eq)
pub(all) struct CypherEdge {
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
/// Offline queryable graph projection materialized from exported Cypher scripts.
#derive(Debug, Eq)
pub(all) struct CypherGraph {
  revision : String?
  constraints : Array[CypherConstraint]
  nodes : Map[String, CypherNode]
  edges : Array[CypherEdge]
}

///|
fn cy_is_ws(ch : UInt16) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

///|
fn cy_skip_ws(s : String, start : Int) -> Int {
  let mut i = start
  while i < s.length() && cy_is_ws(s[i]) {
    i = i + 1
  }
  i
}

///|
fn cy_read_ident(s : String, start : Int) -> (String, Int) {
  let i = cy_skip_ws(s, start)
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
    let ok = (c >= 97 && c <= 122) ||
      (c >= 65 && c <= 90) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c == 45
    if !ok {
      break
    }
    j = j + 1
  }
  (s[i:j].to_owned(), j)
}

///|
fn cy_read_value(s : String, start : Int) -> (String, Int) raise @facts.FactError {
  let i = cy_skip_ws(s, start)
  if i >= s.length() {
    raise @facts.FactError::ParseError("Unexpected end of Cypher value")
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
        return (sb.to_string(), j + 1)
      } else {
        sb.write_char(ch.to_int().unsafe_to_char())
        j = j + 1
      }
    }
    raise @facts.FactError::ParseError("Unterminated Cypher string literal")
  }
  let mut j = i
  while j < s.length() {
    let ch = s[j]
    if ch == ',' || ch == '}' || ch == ')' || ch == ']' || ch == ';' || cy_is_ws(ch) {
      break
    }
    j = j + 1
  }
  (s[i:j].to_owned(), j)
}

///|
fn cy_parse_prop_map(
  s : String,
  start : Int,
) -> (Map[String, String], Int) raise @facts.FactError {
  let props : Map[String, String] = Map([])
  let mut i = cy_skip_ws(s, start)
  if i >= s.length() || s[i] != '{' {
    return (props, i)
  }
  i = i + 1
  while i < s.length() {
    i = cy_skip_ws(s, i)
    if i < s.length() && s[i] == '}' {
      return (props, i + 1)
    }
    let (k, next_i) = cy_read_ident(s, i)
    if k.length() == 0 {
      raise @facts.FactError::ParseError("Expected property key in Cypher map")
    }
    i = cy_skip_ws(s, next_i)
    if i >= s.length() || s[i] != ':' {
      raise @facts.FactError::ParseError("Expected ':' after Cypher property '\{k}'")
    }
    let (v, after_v) = cy_read_value(s, i + 1)
    props.set(k, v)
    i = cy_skip_ws(s, after_v)
    if i < s.length() && s[i] == ',' {
      i = i + 1
    } else if i < s.length() && s[i] == '}' {
      return (props, i + 1)
    } else {
      raise @facts.FactError::ParseError("Expected ',' or '}' in Cypher property map")
    }
  }
  raise @facts.FactError::ParseError("Unterminated Cypher property map")
}

///|
fn cy_parse_node_pattern(
  s : String,
  start : Int,
) -> (String, String, Map[String, String], Int) raise @facts.FactError {
  let mut i = cy_skip_ws(s, start)
  if i >= s.length() || s[i] != '(' {
    raise @facts.FactError::ParseError("Expected '(' starting Cypher node pattern")
  }
  let (var_name, after_var) = cy_read_ident(s, i + 1)
  i = cy_skip_ws(s, after_var)
  let mut label = "Entity"
  if i < s.length() && s[i] == ':' {
    let (lbl, after_lbl) = cy_read_ident(s, i + 1)
    label = lbl
    i = cy_skip_ws(s, after_lbl)
  }
  let (props, after_props) = cy_parse_prop_map(s, i)
  i = cy_skip_ws(s, after_props)
  if i >= s.length() || s[i] != ')' {
    raise @facts.FactError::ParseError("Expected ')' closing Cypher node pattern")
  }
  (var_name, label, props, i + 1)
}

///|
fn cy_parse_set_clauses(
  s : String,
  start : Int,
  target : Map[String, String],
) -> Int raise @facts.FactError {
  let mut i = cy_skip_ws(s, start)
  if i + 3 > s.length() || s[i:i + 3].to_owned().to_upper() != "SET" {
    return i
  }
  if i + 3 < s.length() && !cy_is_ws(s[i + 3]) {
    return i
  }
  i = i + 3
  while i < s.length() {
    i = cy_skip_ws(s, i)
    if i >= s.length() {
      break
    }
    let (_var, after_var) = cy_read_ident(s, i)
    i = cy_skip_ws(s, after_var)
    if i >= s.length() || s[i] != '.' {
      raise @facts.FactError::ParseError("Expected '.' in Cypher SET clause")
    }
    let (prop_name, after_prop) = cy_read_ident(s, i + 1)
    i = cy_skip_ws(s, after_prop)
    if i >= s.length() || s[i] != '=' {
      raise @facts.FactError::ParseError(
        "Expected '=' in Cypher SET clause for '\{prop_name}'",
      )
    }
    let (val, after_val) = cy_read_value(s, i + 1)
    target.set(prop_name, val)
    i = cy_skip_ws(s, after_val)
    if i < s.length() && s[i] == ',' {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
fn cy_split_statements(script : String) -> (String?, Array[String]) {
  let mut header_rev : String? = None
  let cleaned = StringBuilder()
  for raw_line in script.split("\n") {
    let line = raw_line.to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("// Revision:") {
      let r = trimmed[12:].to_owned().trim().to_owned()
      if r.length() > 0 {
        header_rev = Some(r)
      }
      continue
    }
    if trimmed.has_prefix("//") {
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
  let mut i = 0
  while i < body.length() {
    let ch = body[i]
    if in_sq {
      cur.write_char(ch.to_int().unsafe_to_char())
      if ch == '\\' && i + 1 < body.length() {
        i = i + 1
        cur.write_char(body[i].to_int().unsafe_to_char())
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
      if st.length() > 0 {
        stmts.push(st)
      }
      cur = StringBuilder()
    } else {
      cur.write_char(ch.to_int().unsafe_to_char())
    }
    i = i + 1
  }
  let tail = cur.to_string().trim().to_owned()
  if tail.length() > 0 {
    stmts.push(tail)
  }
  (header_rev, stmts)
}

///|
fn cy_find_sub(haystack : String, needle : String, start : Int) -> Int {
  let n = haystack.length()
  let m = needle.length()
  if m == 0 {
    return start
  }
  if m > n {
    return -1
  }
  for i = start; i <= n - m; i = i + 1 {
    if haystack[i:i + m].to_owned() == needle {
      return i
    }
  }
  -1
}

///|
fn cy_parse_schema_decl(stmt : String) -> CypherConstraint? {
  let up = stmt.to_upper()
  let kind = if up.has_prefix("CREATE CONSTRAINT ") {
    "CONSTRAINT"
  } else if up.has_prefix("CREATE INDEX ") {
    "INDEX"
  } else {
    return None
  }
  let after_kw = if kind == "CONSTRAINT" { 18 } else { 13 }
  let (name, _) = cy_read_ident(stmt, after_kw)
  let for_idx = cy_find_sub(up, "FOR (", 0)
  let mut label = ""
  if for_idx >= 0 {
    let colon_idx = cy_find_sub(stmt, ":", for_idx + 5)
    if colon_idx >= 0 {
      let (lbl, _) = cy_read_ident(stmt, colon_idx + 1)
      label = lbl
    }
  }
  let prop_kw = if kind == "CONSTRAINT" { "REQUIRE (" } else { "ON (" }
  let p_idx = cy_find_sub(up, prop_kw, 0)
  let props : Array[String] = []
  if p_idx >= 0 {
    let open_p = p_idx + prop_kw.length()
    let close_p = cy_find_sub(stmt, ")", open_p)
    if close_p > open_p {
      let inner = stmt[open_p:close_p].to_owned()
      for part in inner.split(",") {
        let p = part.to_owned().trim().to_owned()
        let dot = cy_find_sub(p, ".", 0)
        if dot >= 0 && dot + 1 < p.length() {
          props.push(p[dot + 1:].to_owned().trim().to_owned())
        } else if p.length() > 0 {
          props.push(p)
        }
      }
    }
  }
  Some({ kind, name, label, properties: props })
}

///|
/// Parse an exported Neo4j Cypher projection script and materialize an offline
/// queryable `CypherGraph`, enforcing single-revision isolation, idempotent `MERGE`
/// semantics, non-merged provenance classes, and the prohibition on `PROVES`/`verifies`.
pub fn parse_and_project_cypher(
  script : String,
) -> CypherGraph raise @facts.FactError {
  let (header_rev, stmts) = cy_split_statements(script)
  let mut revision : String? = header_rev
  let constraints : Array[CypherConstraint] = []
  let nodes : Map[String, CypherNode] = Map([])
  let edges : Array[CypherEdge] = []
  let edge_idx : Map[String, Int] = Map([])

  for stmt in stmts {
    let up = stmt.to_upper()
    match cy_parse_schema_decl(stmt) {
      Some(c) => {
        constraints.push(c)
        continue
      }
      None => ()
    }
    if up.has_prefix("MERGE ") {
      let (_, label, props, after_pat) = cy_parse_node_pattern(stmt, 5)
      let _ = cy_parse_set_clauses(stmt, after_pat, props)
      let rev = match props.get("revision") {
        Some(r) => r
        None =>
          raise @facts.FactError::ParseError(
            "Cypher node MERGE missing 'revision' property",
          )
      }
      let eid = match props.get("entity_id") {
        Some(id) => id
        None =>
          raise @facts.FactError::ParseError(
            "Cypher node MERGE missing 'entity_id' property",
          )
      }
      match revision {
        Some(expected) =>
          if expected != rev {
            raise @facts.FactError::CrossRevisionEdge(
              "Cypher node '\{eid}' revision '\{rev}' != graph revision '\{expected}'",
            )
          }
        None => revision = Some(rev)
      }
      match nodes.get(eid) {
        Some(existing) => {
          for k, v in props {
            existing.properties.set(k, v)
          }
        }
        None =>
          nodes.set(eid, {
            revision: rev,
            entity_id: eid,
            label,
            properties: props,
          })
      }
    } else if up.has_prefix("MATCH ") {
      let (_, from_label, from_props, after_a) = cy_parse_node_pattern(stmt, 5)
      let comma_pos = cy_skip_ws(stmt, after_a)
      if comma_pos >= stmt.length() || stmt[comma_pos] != ',' {
        raise @facts.FactError::ParseError(
          "Expected ',' between MATCH endpoints in Cypher edge statement",
        )
      }
      let (_, to_label, to_props, after_b) = cy_parse_node_pattern(
        stmt,
        comma_pos + 1,
      )
      let merge_pos = cy_skip_ws(stmt, after_b)
      if merge_pos + 5 > stmt.length() ||
        stmt[merge_pos:merge_pos + 5].to_owned().to_upper() != "MERGE" {
        raise @facts.FactError::ParseError(
          "Expected MERGE after MATCH endpoints in Cypher edge statement",
        )
      }
      let lb = cy_find_sub(stmt, "-[", merge_pos + 5)
      if lb < 0 {
        raise @facts.FactError::ParseError(
          "Expected relationship pattern '-[' in Cypher MERGE",
        )
      }
      let (_rvar, after_rvar) = cy_read_ident(stmt, lb + 2)
      let colon_pos = cy_skip_ws(stmt, after_rvar)
      if colon_pos >= stmt.length() || stmt[colon_pos] != ':' {
        raise @facts.FactError::ParseError(
          "Expected ':' before Cypher relationship type",
        )
      }
      let (rel_type, after_rtype) = cy_read_ident(stmt, colon_pos + 1)
      let lower_rt = rel_type.to_lower()
      if lower_rt == "proves" || lower_rt == "verifies" {
        raise @facts.FactError::UnqualifiedProvesForbidden(
          "Unqualified Cypher relationship '\{rel_type}' is forbidden",
        )
      }
      let (rel_props, after_rprops) = cy_parse_prop_map(stmt, after_rtype)
      let arrow_end = cy_find_sub(stmt, "]->(", after_rprops)
      if arrow_end < 0 {
        raise @facts.FactError::ParseError(
          "Expected ']->(' closing Cypher relationship pattern",
        )
      }
      let close_target = cy_find_sub(stmt, ")", arrow_end + 4)
      if close_target < 0 {
        raise @facts.FactError::ParseError(
          "Expected ')' closing target node in Cypher relationship MERGE",
        )
      }
      let _ = cy_parse_set_clauses(stmt, close_target + 1, rel_props)

      let from_rev = from_props.get("revision").unwrap_or("")
      let to_rev = to_props.get("revision").unwrap_or("")
      let rel_rev = rel_props.get("revision").unwrap_or(from_rev)
      if from_rev != to_rev || from_rev != rel_rev || rel_rev.length() == 0 {
        raise @facts.FactError::CrossRevisionEdge(
          "Cross-revision Cypher edge rejected: from='\{from_rev}', to='\{to_rev}', rel='\{rel_rev}'",
        )
      }
      match revision {
        Some(expected) =>
          if expected != rel_rev {
            raise @facts.FactError::CrossRevisionEdge(
              "Cypher edge revision '\{rel_rev}' != graph revision '\{expected}'",
            )
          }
        None => revision = Some(rel_rev)
      }
      let from_id = from_props.get("entity_id").unwrap_or("")
      let to_id = to_props.get("entity_id").unwrap_or("")
      let edge_id = rel_props.get("edge_id").unwrap_or("")
      let provenance = rel_props.get("provenance").unwrap_or("")
      let dedup_key = "\{edge_id}|\{rel_type}|\{provenance}|\{from_id}|\{to_id}"
      match edge_idx.get(dedup_key) {
        Some(existing_i) => {
          for k, v in rel_props {
            edges[existing_i].properties.set(k, v)
          }
        }
        None => {
          edge_idx.set(dedup_key, edges.length())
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
      raise @facts.FactError::ParseError(
        "Unsupported Cypher statement in projection loader: \{stmt}",
      )
    }
  }

  { revision, constraints, nodes, edges }
}

///|
/// Look up a projected node by `entity_id`.
pub fn CypherGraph::get_node(self : CypherGraph, entity_id : String) -> CypherNode? {
  self.nodes.get(entity_id)
}

///|
/// Return all projected nodes matching a given label, sorted by `entity_id`.
pub fn CypherGraph::nodes_by_label(
  self : CypherGraph,
  label : String,
) -> Array[CypherNode] {
  let out : Array[CypherNode] = []
  for _, n in self.nodes {
    if n.label == label {
      out.push(n)
    }
  }
  out.sort_by(fn(a, b) { @facts.lex_compare(a.entity_id, b.entity_id) })
  out
}

///|
/// Return outgoing edges from `entity_id`, optionally filtered by `rel_type` and `provenance`.
pub fn CypherGraph::outgoing_edges(
  self : CypherGraph,
  entity_id : String,
  rel_type~ : String? = None,
  provenance~ : String? = None,
) -> Array[CypherEdge] {
  let out : Array[CypherEdge] = []
  for e in self.edges {
    if e.from_id != entity_id {
      continue
    }
    match rel_type {
      Some(rt) if e.rel_type != rt => continue
      _ => ()
    }
    match provenance {
      Some(pv) if e.provenance != pv => continue
      _ => ()
    }
    out.push(e)
  }
  out
}

///|
/// Return incoming edges to `entity_id`, optionally filtered by `rel_type` and `provenance`.
pub fn CypherGraph::incoming_edges(
  self : CypherGraph,
  entity_id : String,
  rel_type~ : String? = None,
  provenance~ : String? = None,
) -> Array[CypherEdge] {
  let out : Array[CypherEdge] = []
  for e in self.edges {
    if e.to_id != entity_id {
      continue
    }
    match rel_type {
      Some(rt) if e.rel_type != rt => continue
      _ => ()
    }
    match provenance {
      Some(pv) if e.provenance != pv => continue
      _ => ()
    }
    out.push(e)
  }
  out
}

///|
/// Return deduplicated adjacent neighbor nodes (incoming + outgoing) of `entity_id`, sorted by `entity_id`.
pub fn CypherGraph::neighbors(
  self : CypherGraph,
  entity_id : String,
) -> Array[CypherNode] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[CypherNode] = []
  for e in self.edges {
    let other_opt : String? = if e.from_id == entity_id {
      Some(e.to_id)
    } else if e.to_id == entity_id {
      Some(e.from_id)
    } else {
      None
    }
    match other_opt {
      Some(other_id) =>
        if !seen.contains(other_id) {
          seen.set(other_id, true)
          match self.nodes.get(other_id) {
            Some(n) => out.push(n)
            None => ()
          }
        }
      None => ()
    }
  }
  out.sort_by(fn(a, b) { @facts.lex_compare(a.entity_id, b.entity_id) })
  out
}

///|
/// Run structural and semantic consistency checks across the materialized Cypher graph.
pub fn CypherGraph::check_consistency(self : CypherGraph) -> Array[String] {
  let errors : Array[String] = []
  for eid, node in self.nodes {
    if node.entity_id != eid || node.entity_id.length() == 0 {
      errors.push("Node key mismatch for '\{eid}'")
    }
    match self.revision {
      Some(r) =>
        if node.revision != r {
          errors.push("Node '\{eid}' revision '\{node.revision}' != '\{r}'")
        }
      None => ()
    }
  }
  for e in self.edges {
    let low = e.rel_type.to_lower()
    if low == "proves" || low == "verifies" {
      errors.push("Forbidden unqualified relationship '\{e.rel_type}' on edge '\{e.edge_id}'")
    }
    if e.provenance.length() == 0 {
      errors.push("Edge '\{e.edge_id}' missing provenance class")
    }
    match self.revision {
      Some(r) =>
        if e.revision != r {
          errors.push("Edge '\{e.edge_id}' revision '\{e.revision}' != '\{r}'")
        }
      None => ()
    }
    match self.nodes.get(e.from_id) {
      None =>
        errors.push("Edge '\{e.edge_id}' dangling source node '\{e.from_id}'")
      Some(n) =>
        if e.from_label != "Entity" && n.label != e.from_label {
          errors.push(
            "Edge '\{e.edge_id}' source label '\{e.from_label}' != node label '\{n.label}'",
          )
        }
    }
    match self.nodes.get(e.to_id) {
      None =>
        errors.push("Edge '\{e.edge_id}' dangling target node '\{e.to_id}'")
      Some(n) =>
        if e.to_label != "Entity" && n.label != e.to_label {
          errors.push(
            "Edge '\{e.edge_id}' target label '\{e.to_label}' != node label '\{n.label}'",
          )
        }
    }
  }
  errors
}

///|
/// Build a canonical JSON summary of the projected Cypher graph.
pub fn CypherGraph::to_summary_json(self : CypherGraph) -> Json {
  let label_counts : Map[String, Int] = Map([])
  for _, n in self.nodes {
    label_counts.set(n.label, label_counts.get(n.label).unwrap_or(0) + 1)
  }
  let rel_counts : Map[String, Int] = Map([])
  let prov_counts : Map[String, Int] = Map([])
  for e in self.edges {
    rel_counts.set(e.rel_type, rel_counts.get(e.rel_type).unwrap_or(0) + 1)
    prov_counts.set(e.provenance, prov_counts.get(e.provenance).unwrap_or(0) + 1)
  }
  let lc_json : Map[String, Json] = Map([])
  for k, v in label_counts {
    lc_json.set(k, Json::number(v.to_double()))
  }
  let rc_json : Map[String, Json] = Map([])
  for k, v in rel_counts {
    rc_json.set(k, Json::number(v.to_double()))
  }
  let pc_json : Map[String, Json] = Map([])
  for k, v in prov_counts {
    pc_json.set(k, Json::number(v.to_double()))
  }
  let errs_json : Array[Json] = []
  for err in self.check_consistency() {
    errs_json.push(Json::string(err))
  }
  let out : Map[String, Json] = Map([])
  out.set("revision", Json::string(self.revision.unwrap_or("")))
  out.set("node_count", Json::number(self.nodes.length().to_double()))
  out.set("edge_count", Json::number(self.edges.length().to_double()))
  out.set("constraint_count", Json::number(self.constraints.length().to_double()))
  out.set("label_counts", Json::object(lc_json))
  out.set("rel_type_counts", Json::object(rc_json))
  out.set("provenance_counts", Json::object(pc_json))
  out.set("consistency_errors", Json::array(errs_json))
  Json::object(out)
}

///|
fn sql_quote(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('\'')
  for ch in s {
    if ch == '\'' {
      sb.write_string("''")
    } else if ch != '\u0000' {
      sb.write_char(ch)
    }
  }
  sb.write_char('\'')
  sb.to_string()
}

///|
fn props_map_to_canonical_json(props : Map[String, String]) -> String {
  let keys : Array[String] = []
  for k, _ in props {
    keys.push(k)
  }
  keys.sort()
  let jm : Map[String, Json] = Map([])
  for k in keys {
    match props.get(k) {
      Some(v) => jm.set(k, Json::string(v))
      None => ()
    }
  }
  @facts.canonical_json_string(Json::object(jm))
}

///|
/// Emit deterministic transactional SQLite `INSERT OR REPLACE` statements loading
/// a `CypherGraph` directly into the SQLite Graph Adapter tables (`ogs_graph_nodes`
/// and `ogs_graph_edges`) with zero external Neo4j server dependency.
/// Strictly excludes any unqualified `PROVES` / `proves` relationship.
pub fn export_sqlite_graph_sql(
  graph : CypherGraph,
  revision : String,
) -> String {
  let eff_rev = if revision.is_empty() {
    graph.revision.unwrap_or("rev:unknown")
  } else {
    revision
  }
  let sb = StringBuilder()
  sb.write_string("-- SQLite Graph Adapter transactional load for revision ")
  sb.write_string(eff_rev)
  sb.write_string("\nBEGIN IMMEDIATE;\n")

  let node_ids : Array[String] = []
  for nid, _ in graph.nodes {
    node_ids.push(nid)
  }
  node_ids.sort()
  for nid in node_ids {
    match graph.nodes.get(nid) {
      Some(n) => {
        let prov = n.properties.get("provenance").unwrap_or("compiler_resolved")
        let props_json = props_map_to_canonical_json(n.properties)
        sb.write_string(
          "INSERT OR REPLACE INTO ogs_graph_nodes(revision, entity_id, label, provenance, props_json) VALUES (",
        )
        sb.write_string(sql_quote(eff_rev))
        sb.write_string(", ")
        sb.write_string(sql_quote(n.entity_id))
        sb.write_string(", ")
        sb.write_string(sql_quote(n.label))
        sb.write_string(", ")
        sb.write_string(sql_quote(prov))
        sb.write_string(", ")
        sb.write_string(sql_quote(props_json))
        sb.write_string(");\n")
      }
      None => ()
    }
  }

  let sorted_edges : Array[CypherEdge] = []
  for e in graph.edges {
    let low = e.rel_type.to_lower()
    if low != "proves" && low != "verifies" {
      sorted_edges.push(e)
    }
  }
  sorted_edges.sort_by(fn(a, b) {
    let c1 = a.from_id.compare(b.from_id)
    if c1 != 0 {
      return c1
    }
    let c2 = a.rel_type.compare(b.rel_type)
    if c2 != 0 {
      return c2
    }
    let c3 = a.to_id.compare(b.to_id)
    if c3 != 0 {
      return c3
    }
    a.provenance.compare(b.provenance)
  })
  for e in sorted_edges {
    let prov = if e.provenance.is_empty() {
      "compiler_resolved"
    } else {
      e.provenance
    }
    let props_json = props_map_to_canonical_json(e.properties)
    sb.write_string(
      "INSERT OR REPLACE INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) VALUES (",
    )
    sb.write_string(sql_quote(eff_rev))
    sb.write_string(", ")
    sb.write_string(sql_quote(e.from_id))
    sb.write_string(", ")
    sb.write_string(sql_quote(e.rel_type))
    sb.write_string(", ")
    sb.write_string(sql_quote(e.to_id))
    sb.write_string(", ")
    sb.write_string(sql_quote(prov))
    sb.write_string(", ")
    sb.write_string(sql_quote(props_json))
    sb.write_string(");\n")
  }

  sb.write_string("COMMIT;\n")
  sb.to_string()
}

///|
/// Emit transactional SQLite Graph Adapter SQL including both `ogs_ontology_meta`
/// (from OGS 1.1.0 JSON) and the projected `CypherGraph` nodes and edges.
pub fn export_ogs_sqlite_adapter_sql(
  graph : CypherGraph,
  revision : String,
  ontology_id : String,
  schema_uri : String,
  version : String,
  ogs_json : String,
  updated_at_unix_s? : Int64 = 0L,
) -> String raise @facts.FactError {
  for e in graph.edges {
    let low = e.rel_type.to_lower()
    if low == "proves" || low == "verifies" {
      raise @facts.FactError::UnqualifiedProvesForbidden(
        "Unqualified '\{e.rel_type}' edge forbidden in SQLite OGS adapter export",
      )
    }
  }
  let digest = "sha256:" + @facts.sha256_utf8_hex(ogs_json)
  let body = export_sqlite_graph_sql(graph, revision)
  let meta_stmt =
    "INSERT OR REPLACE INTO ogs_ontology_meta(ontology_id, schema_uri, version, ogs_json, ogs_digest, updated_at_unix_s) VALUES (" +
    sql_quote(ontology_id) +
    ", " +
    sql_quote(schema_uri) +
    ", " +
    sql_quote(version) +
    ", " +
    sql_quote(ogs_json) +
    ", " +
    sql_quote(digest) +
    ", " +
    updated_at_unix_s.to_string() +
    ");\n"
  body.replace(old="BEGIN IMMEDIATE;\n", new="BEGIN IMMEDIATE;\n" + meta_stmt)
}
