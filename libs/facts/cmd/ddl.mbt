///|
/// Authoritative `schemas/fact_store.sql` DDL loader with embedded byte-exact fallback
/// so the native CLI works from any working directory while also honoring explicit `--ddl`.
fn embedded_fact_store_ddl() -> String {
  let sb = StringBuilder()
  sb.write_string("PRAGMA foreign_keys = ON;\n")
  sb.write_string("PRAGMA journal_mode = WAL;\n")
  sb.write_string("PRAGMA synchronous = NORMAL;\n\n")
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS schema_meta (\n    key TEXT PRIMARY KEY,\n    value TEXT NOT NULL\n);\n\n",
  )
  sb.write_string(
    "INSERT OR IGNORE INTO schema_meta(key, value) VALUES\n    ('fact_schema', 'moonbit-source-facts/1'),\n    ('manifest_schema', 'moonbit-graph-manifest/1'),\n    ('evidence_schema', 'moonbit-evidence/1'),\n    ('context_pack_schema', 'moonbit-context-pack/1'),\n    ('graph_adapter_schema', 'selune-sqlite-graph-adapter/1'),\n    ('storage_prereqs_schema', 'selune-sqlite-d1-d5/1'),\n    ('ddl_version', '1');\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS shards (\n    shard_digest TEXT PRIMARY KEY CHECK (shard_digest GLOB 'sha256:*' AND length(shard_digest) = 71),\n    package TEXT NOT NULL CHECK (length(package) > 0),\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    fact_schema TEXT NOT NULL CHECK (fact_schema = 'moonbit-source-facts/1'),\n    shard_key_digest TEXT NOT NULL CHECK (shard_key_digest GLOB 'sha256:*' AND length(shard_key_digest) = 71),\n    blob_path TEXT NOT NULL CHECK (length(blob_path) > 0),\n    byte_size INTEGER NOT NULL CHECK (byte_size >= 0),\n    entity_count INTEGER NOT NULL CHECK (entity_count >= 0),\n    edge_count INTEGER NOT NULL CHECK (edge_count >= 0),\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_shards_pkg_tc\n    ON shards(package, toolchain_digest, shard_key_digest);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS manifests (\n    manifest_digest TEXT PRIMARY KEY CHECK (manifest_digest GLOB 'man:sha256:*' AND length(manifest_digest) = 75),\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    fact_schema TEXT NOT NULL CHECK (fact_schema = 'moonbit-source-facts/1'),\n    knowledge_layer_digest TEXT CHECK (knowledge_layer_digest IS NULL OR (knowledge_layer_digest GLOB 'sha256:*' AND length(knowledge_layer_digest) = 71)),\n    parent_revision TEXT CHECK (parent_revision IS NULL OR parent_revision GLOB 'rev:*'),\n    signature_alg TEXT CHECK (signature_alg IS NULL OR signature_alg IN ('hmac-sha256', 'ed25519')),\n    signature_key_id TEXT,\n    signature_hex TEXT,\n    blob_path TEXT NOT NULL CHECK (length(blob_path) > 0),\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0),\n    UNIQUE (revision, toolchain_digest)\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS revision_index (\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    manifest_digest TEXT NOT NULL REFERENCES manifests(manifest_digest) ON DELETE RESTRICT,\n    accepted INTEGER NOT NULL DEFAULT 1 CHECK (accepted IN (0, 1)),\n    PRIMARY KEY (revision, toolchain_digest)\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS manifest_shards (\n    manifest_digest TEXT NOT NULL REFERENCES manifests(manifest_digest) ON DELETE CASCADE,\n    package TEXT NOT NULL CHECK (length(package) > 0),\n    shard_digest TEXT NOT NULL REFERENCES shards(shard_digest) ON DELETE RESTRICT,\n    PRIMARY KEY (manifest_digest, package)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_manifest_shards_shard\n    ON manifest_shards(shard_digest);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS candidate_overlays (\n    candidate_id TEXT PRIMARY KEY CHECK (candidate_id GLOB 'cand:*'),\n    base_manifest_digest TEXT REFERENCES manifests(manifest_digest) ON DELETE RESTRICT,\n    base_revision TEXT NOT NULL CHECK (base_revision GLOB 'rev:*'),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'committed', 'abandoned', 'expired', 'cancelled')),\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0),\n    expires_at_unix_s INTEGER NOT NULL CHECK (expires_at_unix_s >= created_at_unix_s),\n    plan_json TEXT,\n    ops_json TEXT,\n    read_set_json TEXT,\n    candidate_json TEXT,\n    cancelled_at_unix_s INTEGER CHECK (cancelled_at_unix_s IS NULL OR cancelled_at_unix_s >= 0),\n    cancel_reason TEXT\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS candidate_overlay_shards (\n    candidate_id TEXT NOT NULL REFERENCES candidate_overlays(candidate_id) ON DELETE CASCADE,\n    package TEXT NOT NULL CHECK (length(package) > 0),\n    shard_digest TEXT NOT NULL REFERENCES shards(shard_digest) ON DELETE RESTRICT,\n    PRIMARY KEY (candidate_id, package)\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS entities (\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    entity_id TEXT NOT NULL CHECK (length(entity_id) > 0),\n    entity_type TEXT NOT NULL CHECK (entity_type IN ('Repository','Snapshot','LogicalDefinition','DefinitionVersion','Service','Specification','ProofObligation','Evidence','EditCandidate','ContextPack','ForeignSymbol','BuildArtifact','Document')),\n    package TEXT NOT NULL DEFAULT '*',\n    provenance TEXT NOT NULL CHECK (provenance IN ('compiler_resolved','parser_extracted','build_metadata','ffi_manifest','runtime_observed','formal_evidence','human_asserted','llm_inferred')),\n    logical_id TEXT,\n    interface_digest TEXT CHECK (interface_digest IS NULL OR interface_digest GLOB 'if:sha256:*'),\n    body_digest TEXT CHECK (body_digest IS NULL OR body_digest GLOB 'body:sha256:*'),\n    closure_digest TEXT CHECK (closure_digest IS NULL OR closure_digest GLOB 'cl:sha256:*'),\n    provenance_meta_json TEXT,\n    properties_json TEXT NOT NULL,\n    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,\n    PRIMARY KEY (revision, entity_id, provenance)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_entities_rev_id ON entities(revision, entity_id);\nCREATE INDEX IF NOT EXISTS idx_entities_type ON entities(revision, entity_type);\nCREATE INDEX IF NOT EXISTS idx_entities_logical ON entities(revision, logical_id);\nCREATE INDEX IF NOT EXISTS idx_entities_pkg ON entities(revision, package);\nCREATE INDEX IF NOT EXISTS idx_entities_if_body ON entities(revision, interface_digest, body_digest);\nCREATE INDEX IF NOT EXISTS idx_entities_provenance ON entities(revision, provenance);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS edges (\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    edge_id TEXT NOT NULL CHECK (length(edge_id) > 0),\n    rel_type TEXT NOT NULL CHECK (rel_type IN ('CONTAINS','VERSION_OF','DEPENDS_ON','CALLS','REQUIRES_SERVICE','SPECIFIED_BY','CREATES_OBLIGATION','CHECKED_BY','DERIVED_FROM','CONTEXT_FOR','BINDS_FOREIGN_SYMBOL','DESCRIBES')),\n    from_revision TEXT NOT NULL CHECK (from_revision = revision),\n    from_id TEXT NOT NULL CHECK (length(from_id) > 0),\n    to_revision TEXT NOT NULL CHECK (to_revision = revision),\n    to_id TEXT NOT NULL CHECK (length(to_id) > 0),\n    provenance TEXT NOT NULL CHECK (provenance IN ('compiler_resolved','parser_extracted','build_metadata','ffi_manifest','runtime_observed','formal_evidence','human_asserted','llm_inferred')),\n    provenance_meta_json TEXT,\n    properties_json TEXT NOT NULL DEFAULT '{}',\n    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,\n    PRIMARY KEY (revision, edge_id),\n    UNIQUE (revision, rel_type, from_id, to_id, provenance)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_edges_from ON edges(revision, from_id, rel_type);\nCREATE INDEX IF NOT EXISTS idx_edges_to ON edges(revision, to_id, rel_type);\nCREATE INDEX IF NOT EXISTS idx_edges_rel_prov ON edges(revision, rel_type, provenance);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS evidence_records (\n    evidence_id TEXT PRIMARY KEY CHECK (evidence_id GLOB 'ev:sha256:*' AND length(evidence_id) = 74),\n    candidate_id TEXT NOT NULL CHECK (candidate_id GLOB 'cand:*'),\n    closure_digest TEXT NOT NULL CHECK (closure_digest GLOB 'cl:sha256:*' AND length(closure_digest) = 74),\n    obligation TEXT NOT NULL CHECK (length(obligation) > 0),\n    specification_digest TEXT NOT NULL CHECK (specification_digest GLOB '*sha256:*'),\n    method TEXT NOT NULL CHECK (length(method) > 0),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    result TEXT NOT NULL CHECK (result IN ('proved','passed','failed','disproved','counterexample','timeout','unknown','unsupported','cancelled','tool-error')),\n    receipt_digest TEXT NOT NULL CHECK (receipt_digest GLOB 'sha256:*' AND length(receipt_digest) = 71),\n    cache_key TEXT CHECK (cache_key IS NULL OR (cache_key GLOB 'sha256:*' AND length(cache_key) = 71)),\n    cacheable INTEGER NOT NULL DEFAULT 1 CHECK (cacheable IN (0, 1) AND NOT (result IN ('timeout', 'tool-error', 'cancelled') AND cacheable = 1)),\n    superseded INTEGER NOT NULL DEFAULT 0 CHECK (superseded IN (0, 1)),\n    superseded_by TEXT,\n    record_json TEXT NOT NULL,\n    hmac_key_id TEXT,\n    hmac_sha256_hex TEXT\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_evidence_subject ON evidence_records(candidate_id, closure_digest);\nCREATE INDEX IF NOT EXISTS idx_evidence_cache ON evidence_records(cache_key, cacheable, superseded);\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_edges_no_cross_revision_insert BEFORE INSERT ON edges BEGIN SELECT CASE WHEN NEW.from_revision != NEW.revision OR NEW.to_revision != NEW.revision THEN RAISE(ABORT, 'INVARIANT VIOLATION: cross-revision edge rejected') END; SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM entities WHERE revision = NEW.from_revision AND entity_id = NEW.from_id) THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge from_id missing in same revision') END; SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM entities WHERE revision = NEW.to_revision AND entity_id = NEW.to_id) THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge to_id missing in same revision') END; SELECT CASE WHEN lower(NEW.rel_type) IN ('proves', 'verifies') THEN RAISE(ABORT, 'INVARIANT VIOLATION: unqualified proves edge forbidden') END; SELECT CASE WHEN NEW.properties_json LIKE '%\"confidence\"%' OR NEW.properties_json LIKE '%\"merged_confidence\"%' OR NEW.properties_json LIKE '%\"combined_score\"%' OR NEW.properties_json LIKE '%\"merged_provenance\"%' THEN RAISE(ABORT, 'INVARIANT VIOLATION: merged provenance confidence score forbidden') END; END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_edges_no_cross_revision_update BEFORE UPDATE ON edges BEGIN SELECT CASE WHEN NEW.from_revision != NEW.revision OR NEW.to_revision != NEW.revision THEN RAISE(ABORT, 'INVARIANT VIOLATION: cross-revision edge update rejected') END; SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM entities WHERE revision = NEW.from_revision AND entity_id = NEW.from_id) THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge from_id missing in same revision') END; SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM entities WHERE revision = NEW.to_revision AND entity_id = NEW.to_id) THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge to_id missing in same revision') END; SELECT CASE WHEN NEW.provenance != OLD.provenance THEN RAISE(ABORT, 'INVARIANT VIOLATION: provenance class mutation/merging rejected') END; END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_entities_no_provenance_merge_update BEFORE UPDATE ON entities BEGIN SELECT CASE WHEN NEW.provenance != OLD.provenance THEN RAISE(ABORT, 'INVARIANT VIOLATION: entity provenance class mutation/merging rejected') END; END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_entities_cascade_delete_edges AFTER DELETE ON entities BEGIN DELETE FROM edges WHERE (from_revision = OLD.revision AND from_id = OLD.entity_id AND NOT EXISTS (SELECT 1 FROM entities WHERE revision = OLD.revision AND entity_id = OLD.entity_id)) OR (to_revision = OLD.revision AND to_id = OLD.entity_id AND NOT EXISTS (SELECT 1 FROM entities WHERE revision = OLD.revision AND entity_id = OLD.entity_id)); END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_evidence_no_status_upgrade BEFORE UPDATE ON evidence_records BEGIN SELECT CASE WHEN NEW.result != OLD.result THEN RAISE(ABORT, 'INVARIANT VIOLATION: evidence status is immutable and cannot be upgraded') END; SELECT CASE WHEN OLD.superseded = 1 AND NEW.superseded = 0 THEN RAISE(ABORT, 'INVARIANT VIOLATION: superseded evidence cannot be un-superseded') END; END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_evidence_no_delete BEFORE DELETE ON evidence_records BEGIN SELECT RAISE(ABORT, 'INVARIANT VIOLATION: evidence records are never deleted; mark superseded instead'); END;\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS ogs_ontology_meta (\n    ontology_id TEXT PRIMARY KEY,\n    schema_uri TEXT NOT NULL,\n    version TEXT NOT NULL,\n    ogs_json TEXT NOT NULL,\n    ogs_digest TEXT NOT NULL,\n    updated_at_unix_s INTEGER NOT NULL\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS ogs_graph_nodes (\n    revision TEXT NOT NULL,\n    entity_id TEXT NOT NULL,\n    label TEXT NOT NULL,\n    provenance TEXT NOT NULL,\n    props_json TEXT NOT NULL,\n    PRIMARY KEY (revision, entity_id, label)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_label ON ogs_graph_nodes(revision, label);\nCREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_entity ON ogs_graph_nodes(revision, entity_id);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS ogs_graph_edges (\n    revision TEXT NOT NULL,\n    from_id TEXT NOT NULL,\n    rel_type TEXT NOT NULL CHECK (rel_type != 'PROVES' AND rel_type != 'proves' AND lower(rel_type) != 'proves'),\n    to_id TEXT NOT NULL,\n    provenance TEXT NOT NULL,\n    props_json TEXT NOT NULL,\n    PRIMARY KEY (revision, from_id, rel_type, to_id, provenance)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_from ON ogs_graph_edges(revision, from_id, rel_type);\nCREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_to ON ogs_graph_edges(revision, to_id, rel_type);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS knowledge_graph_snapshots (\n    snapshot_id TEXT PRIMARY KEY,\n    revision TEXT NOT NULL,\n    manifest_digest TEXT NOT NULL,\n    knowledge_digest TEXT NOT NULL,\n    created_at_unix_s INTEGER NOT NULL\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS knowledge_graph_nodes (\n    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,\n    node_id TEXT NOT NULL,\n    kind TEXT NOT NULL,\n    title TEXT NOT NULL,\n    provenance TEXT NOT NULL,\n    body_json TEXT NOT NULL,\n    PRIMARY KEY (snapshot_id, node_id)\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS knowledge_graph_edges (\n    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,\n    src_id TEXT NOT NULL,\n    rel TEXT NOT NULL CHECK (rel != 'PROVES' AND rel != 'proves' AND lower(rel) != 'proves'),\n    dst_id TEXT NOT NULL,\n    provenance TEXT NOT NULL,\n    props_json TEXT NOT NULL,\n    PRIMARY KEY (snapshot_id, src_id, rel, dst_id, provenance)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_src ON knowledge_graph_edges(snapshot_id, src_id, rel);\nCREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_dst ON knowledge_graph_edges(snapshot_id, dst_id, rel);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS op_log (\n    seq INTEGER PRIMARY KEY AUTOINCREMENT,\n    commit_rev TEXT NOT NULL,\n    candidate_id TEXT,\n    op_index INTEGER NOT NULL DEFAULT 0,\n    op_kind TEXT NOT NULL,\n    op_json TEXT NOT NULL,\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_op_log_rev ON op_log(commit_rev, seq);\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_op_log_no_update BEFORE UPDATE ON op_log BEGIN SELECT RAISE(ABORT, 'op_log is append-only: UPDATE forbidden'); END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_op_log_no_delete BEFORE DELETE ON op_log BEGIN SELECT RAISE(ABORT, 'op_log is append-only: DELETE forbidden'); END;\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS logical_id_counters (\n    scope_key TEXT PRIMARY KEY,\n    next_seq INTEGER NOT NULL CHECK (next_seq >= 1)\n);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS logical_id_entries (\n    logical_id TEXT PRIMARY KEY,\n    package TEXT NOT NULL,\n    kind TEXT NOT NULL,\n    current_name TEXT NOT NULL,\n    symbol_key TEXT NOT NULL,\n    body_digest TEXT,\n    interface_digest TEXT,\n    updated_rev TEXT\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_logical_id_entries_pkg_sym ON logical_id_entries(package, symbol_key);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS logical_id_renames (\n    commit_rev TEXT NOT NULL,\n    op_index INTEGER NOT NULL,\n    logical_id TEXT NOT NULL,\n    package TEXT NOT NULL,\n    old_name TEXT NOT NULL,\n    new_name TEXT NOT NULL,\n    created_at_unix_s INTEGER NOT NULL DEFAULT 0 CHECK (created_at_unix_s >= 0),\n    PRIMARY KEY (commit_rev, op_index)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_logical_id_renames_lid_rev ON logical_id_renames(logical_id, commit_rev);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS evidence_cache (\n    cache_key TEXT PRIMARY KEY,\n    closure_digest TEXT,\n    verdict TEXT NOT NULL,\n    payload_json TEXT NOT NULL,\n    updated_at_unix_s INTEGER NOT NULL CHECK (updated_at_unix_s >= 0)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_evidence_cache_closure ON evidence_cache(closure_digest);\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS evidence_events (\n    event_id INTEGER PRIMARY KEY AUTOINCREMENT,\n    candidate_id TEXT,\n    revision TEXT,\n    evidence_id TEXT,\n    event_kind TEXT NOT NULL,\n    payload_json TEXT NOT NULL,\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_evidence_events_cand ON evidence_events(candidate_id, event_id);\nCREATE INDEX IF NOT EXISTS idx_evidence_events_ev ON evidence_events(evidence_id, event_id);\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_evidence_events_no_update BEFORE UPDATE ON evidence_events BEGIN SELECT RAISE(ABORT, 'evidence_events is append-only: UPDATE forbidden'); END;\n\n",
  )
  sb.write_string(
    "CREATE TRIGGER IF NOT EXISTS trg_evidence_events_no_delete BEFORE DELETE ON evidence_events BEGIN SELECT RAISE(ABORT, 'evidence_events is append-only: DELETE forbidden'); END;\n",
  )
  sb.to_string()
}

///|
fn load_ddl_text(ddl_override : String?) -> String {
  match ddl_override {
    Some(p) =>
      match host_read_file_string(p) {
        Some(txt) => return txt
        None => ()
      }
    None => ()
  }
  for cand in ["schemas/fact_store.sql", "../../schemas/fact_store.sql"] {
    if host_is_file(cand) {
      match host_read_file_string(cand) {
        Some(txt) => return txt
        None => ()
      }
    }
  }
  embedded_fact_store_ddl()
}
