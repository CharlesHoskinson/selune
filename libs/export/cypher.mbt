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
