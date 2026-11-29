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
    "CREATE CONSTRAINT evidence_rev_key IF NOT EXISTS FOR (n:Evidence) REQUIRE (n.revision, n.entity_id) IS NODE KEY;\n\n",
  )

  let sorted_ents = entities.copy()
  sorted_ents.sort_by(fn(a, b) {
    let cmp = a.entity_id.compare(b.entity_id)
    if cmp != 0 {
      cmp
    } else {
      a.provenance.to_wire().compare(b.provenance.to_wire())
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
    let cmp = a.edge_id.compare(b.edge_id)
    if cmp != 0 {
      cmp
    } else {
      a.provenance.to_wire().compare(b.provenance.to_wire())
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
    sb.write_string("}]->(b);\n")
  }
  sb.to_string()
}
