///|
/// Pure-MoonBit SQLite Primary Storage Adapter & OGS Graph Adapter for `libs/cli/cmd`
/// (Gap 13, schemas/fact_store.sql D1-D5):
///   - Fact store: `shards`, `manifests`, `revision_index`, `manifest_shards`, `entities`, `edges`
///   - OGS Graph Adapter (D5): `ogs_graph_nodes`, `ogs_graph_edges` + `WITH RECURSIVE` traversal
///   - Append-only Op Log (D1): `op_log`
///   - Logical ID Registry (D2): `logical_id_counters`, `logical_id_entries`, `logical_id_renames`
///   - Candidate Overlays & Cache (D3): `candidate_overlays`, `evidence_cache`
///   - Evidence & Events (D4): `evidence_records`, `evidence_events`

///|
#borrow(path_buf)
extern "C" fn c_sql_open(path_buf : Bytes, path_len : Int) -> Int = "mbt_cli_sql_open"

///|
#borrow(path_buf)
extern "C" fn c_sql_open_ro(path_buf : Bytes, path_len : Int) -> Int = "mbt_cli_sql_open_ro"

///|
extern "C" fn c_sql_close(db_id : Int) -> Int = "mbt_cli_sql_close"

///|
extern "C" fn c_sql_changes(db_id : Int) -> Int = "mbt_cli_sql_changes"

///|
#borrow(sql_buf)
extern "C" fn c_sql_exec(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "mbt_cli_sql_exec"

///|
#borrow(out_buf)
extern "C" fn c_sql_errmsg(
  db_id : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "mbt_cli_sql_errmsg"

///|
#borrow(sql_buf)
extern "C" fn c_sql_prepare(db_id : Int, sql_buf : Bytes, sql_len : Int) -> Int = "mbt_cli_sql_prepare"

///|
#borrow(val_buf)
extern "C" fn c_sql_bind_text(
  stmt_id : Int,
  idx : Int,
  val_buf : Bytes,
  val_len : Int,
) -> Int = "mbt_cli_sql_bind_text"

///|
extern "C" fn c_sql_bind_int64(stmt_id : Int, idx : Int, val : Int64) -> Int = "mbt_cli_sql_bind_int64"

///|
extern "C" fn c_sql_bind_null(stmt_id : Int, idx : Int) -> Int = "mbt_cli_sql_bind_null"

///|
extern "C" fn c_sql_step(stmt_id : Int) -> Int = "mbt_cli_sql_step"

///|
extern "C" fn c_sql_col_type(stmt_id : Int, col : Int) -> Int = "mbt_cli_sql_col_type"

///|
extern "C" fn c_sql_col_bytes(stmt_id : Int, col : Int) -> Int = "mbt_cli_sql_col_bytes"

///|
#borrow(out_buf)
extern "C" fn c_sql_col_text(
  stmt_id : Int,
  col : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "mbt_cli_sql_col_text"

///|
extern "C" fn c_sql_col_int64(stmt_id : Int, col : Int) -> Int64 = "mbt_cli_sql_col_int64"

///|
extern "C" fn c_sql_finalize(stmt_id : Int) -> Int = "mbt_cli_sql_finalize"

///|
fn cli_sql_open_raw(path : String) -> Int {
  let b = @utf8.encode(path)
  c_sql_open(b, b.length())
}

///|
fn cli_sql_open_ro_raw(path : String) -> Int {
  let b = @utf8.encode(path)
  c_sql_open_ro(b, b.length())
}

///|
fn cli_sql_exec_raw(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  c_sql_exec(db, b, b.length())
}

///|
fn cli_sql_errmsg(db : Int) -> String {
  let buf = FixedArray::make(1024, b'\x00')
  let n = c_sql_errmsg(db, buf, 1024)
  if n <= 0 {
    ""
  } else {
    @utf8.decode_lossy(Bytes::makei(n, fn(i) { buf[i] }))
  }
}

///|
fn cli_sql_prepare_raw(db : Int, sql : String) -> Int {
  let b = @utf8.encode(sql)
  c_sql_prepare(db, b, b.length())
}

///|
fn cli_sql_bind_text(st : Int, idx : Int, val : String) -> Int {
  let b = @utf8.encode(val)
  c_sql_bind_text(st, idx, b, b.length())
}

///|
fn cli_sql_bind_opt_text(st : Int, idx : Int, val : String?) -> Int {
  match val {
    Some(s) => cli_sql_bind_text(st, idx, s)
    None => c_sql_bind_null(st, idx)
  }
}

///|
fn cli_sql_bind_opt_int64(st : Int, idx : Int, val : Int64?) -> Int {
  match val {
    Some(v) => c_sql_bind_int64(st, idx, v)
    None => c_sql_bind_null(st, idx)
  }
}

///|
fn cli_sql_col_text(st : Int, col : Int) -> String {
  let n = c_sql_col_bytes(st, col)
  if n <= 0 {
    return ""
  }
  let buf = FixedArray::make(n, b'\x00')
  let got = c_sql_col_text(st, col, buf, n)
  if got <= 0 {
    ""
  } else {
    @utf8.decode_lossy(Bytes::makei(got, fn(i) { buf[i] }))
  }
}

///|
fn cli_sql_col_opt_text(st : Int, col : Int) -> String? {
  if c_sql_col_type(st, col) == 5 {
    None
  } else {
    Some(cli_sql_col_text(st, col))
  }
}

///|
fn cli_sql_col_opt_int64(st : Int, col : Int) -> Int64? {
  if c_sql_col_type(st, col) == 5 {
    None
  } else {
    Some(c_sql_col_int64(st, col))
  }
}

///|
fn cli_sql_now_unix_s() -> Int64 {
  let s = now_ms() / 1000L
  if s < 0L { 0L } else { s }
}

///|
fn cli_embedded_fact_store_ddl() -> String {
  let sb = StringBuilder()
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS schema_meta (\n    key TEXT PRIMARY KEY,\n    value TEXT NOT NULL\n);\n\n",
  )
  sb.write_string(
    "INSERT OR IGNORE INTO schema_meta(key, value) VALUES\n    ('fact_schema', 'moonbit-source-facts/1'),\n    ('manifest_schema', 'moonbit-graph-manifest/1'),\n    ('evidence_schema', 'moonbit-evidence/1'),\n    ('context_pack_schema', 'moonbit-context-pack/1'),\n    ('graph_adapter_schema', 'selune-sqlite-graph-adapter/1'),\n    ('ddl_version', '1');\n\n",
  )
  sb.write_string(
    "CREATE TABLE IF NOT EXISTS shards (\n    shard_digest TEXT PRIMARY KEY CHECK (shard_digest GLOB 'sha256:*' AND length(shard_digest) = 71),\n    package TEXT NOT NULL CHECK (length(package) > 0),\n    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n    fact_schema TEXT NOT NULL CHECK (fact_schema = 'moonbit-source-facts/1'),\n    shard_key_digest TEXT NOT NULL CHECK (shard_key_digest GLOB 'sha256:*' AND length(shard_key_digest) = 71),\n    blob_path TEXT NOT NULL CHECK (length(blob_path) > 0),\n    byte_size INTEGER NOT NULL CHECK (byte_size >= 0),\n    entity_count INTEGER NOT NULL CHECK (entity_count >= 0),\n    edge_count INTEGER NOT NULL CHECK (edge_count >= 0),\n    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)\n);\n\n",
  )
  sb.write_string(
    "CREATE INDEX IF NOT EXISTS idx_shards_pkg_tc ON shards(package, toolchain_digest, shard_key_digest);\n\n",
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
    "CREATE INDEX IF NOT EXISTS idx_manifest_shards_shard ON manifest_shards(shard_digest);\n\n",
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
fn cli_sqlite_path(repo : String) -> String {
  path_join(ensure_agentic_dir(repo), "fact_store/index.sqlite")
}

///|
fn cli_sql_exec_retry(db : Int, sql : String) -> Result[Unit, String] {
  for _attempt = 0; _attempt < 20; _attempt = _attempt + 1 {
    let rc = cli_sql_exec_raw(db, sql)
    if rc == 0 {
      return Ok(())
    }
    if rc != 5 && rc != 6 {
      return Err("SQLite error (\{rc}): " + cli_sql_errmsg(db))
    }
  }
  Err("SQLite busy timeout: " + cli_sql_errmsg(db))
}

///|
fn cli_sql_step_done(db : Int, st : Int) -> Result[Unit, String] {
  let rc = c_sql_step(st)
  ignore(c_sql_finalize(st))
  if rc == 101 || rc == 100 {
    Ok(())
  } else {
    Err("SQLite step error (\{rc}): " + cli_sql_errmsg(db))
  }
}

///|
fn cli_sql_table_columns(db : Int, table : String) -> Array[String] {
  let cols : Array[String] = []
  let st = cli_sql_prepare_raw(db, "PRAGMA table_info(\{table});")
  if st < 0 {
    return cols
  }
  while c_sql_step(st) == 100 {
    cols.push(cli_sql_col_text(st, 1))
  }
  ignore(c_sql_finalize(st))
  cols
}

///|
fn cli_sql_table_create_sql(db : Int, table : String) -> String? {
  let st = cli_sql_prepare_raw(
    db,
    "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?1",
  )
  if st < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st, 1, table))
  let out = if c_sql_step(st) == 100 { cli_sql_col_opt_text(st, 0) } else { None }
  ignore(c_sql_finalize(st))
  out
}

///|
fn cli_sql_has_col(cols : Array[String], name : String) -> Bool {
  for c in cols {
    if c == name {
      return true
    }
  }
  false
}

///|
fn cli_sql_needs_candidate_overlays_rebuild(db : Int) -> Bool {
  match cli_sql_table_create_sql(db, "candidate_overlays") {
    Some(sql) =>
      !sql.contains("'cancelled'") ||
      sql.contains("base_manifest_digest TEXT NOT NULL")
    None => false
  }
}

///|
fn cli_sql_needs_entities_edges_rebuild(db : Int) -> Bool {
  match cli_sql_table_create_sql(db, "entities") {
    Some(sql) => !sql.contains("PRIMARY KEY (revision, entity_id, provenance)")
    None => false
  }
}

///|
fn cli_sql_schema_is_migrated(db : Int) -> Bool {
  let st_chk = cli_sql_prepare_raw(
    db,
    "SELECT value FROM schema_meta WHERE key = 'storage_prereqs_schema'",
  )
  if st_chk < 0 {
    return false
  }
  let rc = c_sql_step(st_chk)
  let val = if rc == 100 { cli_sql_col_text(st_chk, 0) } else { "" }
  ignore(c_sql_finalize(st_chk))
  if rc != 100 || val != "selune-sqlite-d1-d5/1" {
    return false
  }
  let co_cols = cli_sql_table_columns(db, "candidate_overlays")
  if co_cols.is_empty() ||
    !cli_sql_has_col(co_cols, "plan_json") ||
    !cli_sql_has_col(co_cols, "ops_json") ||
    !cli_sql_has_col(co_cols, "read_set_json") ||
    !cli_sql_has_col(co_cols, "candidate_json") ||
    !cli_sql_has_col(co_cols, "cancelled_at_unix_s") ||
    !cli_sql_has_col(co_cols, "cancel_reason") ||
    cli_sql_needs_candidate_overlays_rebuild(db) {
    return false
  }
  let ev_cols = cli_sql_table_columns(db, "evidence_records")
  if ev_cols.is_empty() ||
    !cli_sql_has_col(ev_cols, "hmac_key_id") ||
    !cli_sql_has_col(ev_cols, "hmac_sha256_hex") {
    return false
  }
  if cli_sql_needs_entities_edges_rebuild(db) {
    return false
  }
  true
}

///|
fn cli_sql_migrate_legacy_tables_in_tx(db : Int) -> Result[Unit, String] {
  // 1. Inspect PRAGMA table_info(candidate_overlays) and add any missing D3 columns explicitly.
  let co_cols = cli_sql_table_columns(db, "candidate_overlays")
  if !co_cols.is_empty() {
    let co_additions : Array[(String, String)] = [
      ("plan_json", "TEXT"),
      ("ops_json", "TEXT"),
      ("read_set_json", "TEXT"),
      ("candidate_json", "TEXT"),
      (
        "cancelled_at_unix_s",
        "INTEGER CHECK (cancelled_at_unix_s IS NULL OR cancelled_at_unix_s >= 0)",
      ),
      ("cancel_reason", "TEXT"),
    ]
    for pair in co_additions {
      let (col_name, col_type) = pair
      if !cli_sql_has_col(co_cols, col_name) {
        match
          cli_sql_exec_retry(
            db,
            "ALTER TABLE candidate_overlays ADD COLUMN \{col_name} \{col_type};",
          ) {
          Ok(_) => ()
          Err(e) => return Err("migrate candidate_overlays.\{col_name}: \{e}")
        }
      }
    }
    // If legacy table had NOT NULL base_manifest_digest or lacked 'cancelled' status CHECK, rebuild preserving rows.
    if cli_sql_needs_candidate_overlays_rebuild(db) {
      let mig_co_sql =
        "DROP TABLE IF EXISTS candidate_overlays__d3_mig;\n" +
        "CREATE TABLE candidate_overlays__d3_mig (\n" +
        "    candidate_id TEXT PRIMARY KEY CHECK (candidate_id GLOB 'cand:*'),\n" +
        "    base_manifest_digest TEXT REFERENCES manifests(manifest_digest) ON DELETE RESTRICT,\n" +
        "    base_revision TEXT NOT NULL CHECK (base_revision GLOB 'rev:*'),\n" +
        "    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),\n" +
        "    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'committed', 'abandoned', 'expired', 'cancelled')),\n" +
        "    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0),\n" +
        "    expires_at_unix_s INTEGER NOT NULL CHECK (expires_at_unix_s >= created_at_unix_s),\n" +
        "    plan_json TEXT,\n" +
        "    ops_json TEXT,\n" +
        "    read_set_json TEXT,\n" +
        "    candidate_json TEXT,\n" +
        "    cancelled_at_unix_s INTEGER CHECK (cancelled_at_unix_s IS NULL OR cancelled_at_unix_s >= 0),\n" +
        "    cancel_reason TEXT\n" +
        ");\n" +
        "INSERT INTO candidate_overlays__d3_mig(candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s, plan_json, ops_json, read_set_json, candidate_json, cancelled_at_unix_s, cancel_reason) " +
        "SELECT candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s, plan_json, ops_json, read_set_json, candidate_json, cancelled_at_unix_s, cancel_reason FROM candidate_overlays;\n" +
        "DROP TABLE candidate_overlays;\n" +
        "ALTER TABLE candidate_overlays__d3_mig RENAME TO candidate_overlays;\n"
      match cli_sql_exec_retry(db, mig_co_sql) {
        Ok(_) => ()
        Err(e) => return Err("rebuild candidate_overlays: \{e}")
      }
    }
  }

  // 2. Inspect PRAGMA table_info(evidence_records) and add missing D4 HMAC columns explicitly.
  let ev_cols = cli_sql_table_columns(db, "evidence_records")
  if !ev_cols.is_empty() {
    if !cli_sql_has_col(ev_cols, "hmac_key_id") {
      match
        cli_sql_exec_retry(
          db,
          "ALTER TABLE evidence_records ADD COLUMN hmac_key_id TEXT;",
        ) {
        Ok(_) => ()
        Err(e) => return Err("migrate evidence_records.hmac_key_id: \{e}")
      }
    }
    if !cli_sql_has_col(ev_cols, "hmac_sha256_hex") {
      match
        cli_sql_exec_retry(
          db,
          "ALTER TABLE evidence_records ADD COLUMN hmac_sha256_hex TEXT;",
        ) {
        Ok(_) => ()
        Err(e) => return Err("migrate evidence_records.hmac_sha256_hex: \{e}")
      }
    }
  }

  // 3. Upgrade legacy entities/edges (3-col PK with provenance + trigger-enforced single-revision endpoints).
  if cli_sql_needs_entities_edges_rebuild(db) {
    let mig_ee_sql =
      "DROP TRIGGER IF EXISTS trg_edges_no_cross_revision_insert;\n" +
      "DROP TRIGGER IF EXISTS trg_edges_no_cross_revision_update;\n" +
      "DROP TRIGGER IF EXISTS trg_entities_no_provenance_merge_update;\n" +
      "DROP TRIGGER IF EXISTS trg_entities_cascade_delete_edges;\n" +
      "DROP TABLE IF EXISTS edges__d5_mig;\n" +
      "DROP TABLE IF EXISTS entities__d5_mig;\n" +
      "CREATE TABLE entities__d5_mig (\n" +
      "    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n" +
      "    entity_id TEXT NOT NULL CHECK (length(entity_id) > 0),\n" +
      "    entity_type TEXT NOT NULL CHECK (entity_type IN ('Repository','Snapshot','LogicalDefinition','DefinitionVersion','Service','Specification','ProofObligation','Evidence','EditCandidate','ContextPack','ForeignSymbol','BuildArtifact','Document')),\n" +
      "    package TEXT NOT NULL DEFAULT '*',\n" +
      "    provenance TEXT NOT NULL CHECK (provenance IN ('compiler_resolved','parser_extracted','build_metadata','ffi_manifest','runtime_observed','formal_evidence','human_asserted','llm_inferred')),\n" +
      "    logical_id TEXT,\n" +
      "    interface_digest TEXT CHECK (interface_digest IS NULL OR interface_digest GLOB 'if:sha256:*'),\n" +
      "    body_digest TEXT CHECK (body_digest IS NULL OR body_digest GLOB 'body:sha256:*'),\n" +
      "    closure_digest TEXT CHECK (closure_digest IS NULL OR closure_digest GLOB 'cl:sha256:*'),\n" +
      "    provenance_meta_json TEXT,\n" +
      "    properties_json TEXT NOT NULL,\n" +
      "    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,\n" +
      "    PRIMARY KEY (revision, entity_id, provenance)\n" +
      ");\n" +
      "INSERT INTO entities__d5_mig(revision, entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, provenance_meta_json, properties_json, shard_digest) " +
      "SELECT revision, entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, provenance_meta_json, properties_json, shard_digest FROM entities;\n" +
      "CREATE TABLE edges__d5_mig (\n" +
      "    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),\n" +
      "    edge_id TEXT NOT NULL CHECK (length(edge_id) > 0),\n" +
      "    rel_type TEXT NOT NULL CHECK (rel_type IN ('CONTAINS','VERSION_OF','DEPENDS_ON','CALLS','REQUIRES_SERVICE','SPECIFIED_BY','CREATES_OBLIGATION','CHECKED_BY','DERIVED_FROM','CONTEXT_FOR','BINDS_FOREIGN_SYMBOL','DESCRIBES')),\n" +
      "    from_revision TEXT NOT NULL CHECK (from_revision = revision),\n" +
      "    from_id TEXT NOT NULL CHECK (length(from_id) > 0),\n" +
      "    to_revision TEXT NOT NULL CHECK (to_revision = revision),\n" +
      "    to_id TEXT NOT NULL CHECK (length(to_id) > 0),\n" +
      "    provenance TEXT NOT NULL CHECK (provenance IN ('compiler_resolved','parser_extracted','build_metadata','ffi_manifest','runtime_observed','formal_evidence','human_asserted','llm_inferred')),\n" +
      "    provenance_meta_json TEXT,\n" +
      "    properties_json TEXT NOT NULL DEFAULT '{}',\n" +
      "    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,\n" +
      "    PRIMARY KEY (revision, edge_id),\n" +
      "    UNIQUE (revision, rel_type, from_id, to_id, provenance)\n" +
      ");\n" +
      "INSERT INTO edges__d5_mig(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json, shard_digest) " +
      "SELECT revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json, shard_digest FROM edges;\n" +
      "DROP TABLE edges;\n" +
      "DROP TABLE entities;\n" +
      "ALTER TABLE entities__d5_mig RENAME TO entities;\n" +
      "ALTER TABLE edges__d5_mig RENAME TO edges;\n"
    match cli_sql_exec_retry(db, mig_ee_sql) {
      Ok(_) => ()
      Err(e) => return Err("rebuild entities/edges: \{e}")
    }
  }
  Ok(())
}

///|
fn cli_sql_open_readonly(repo : String) -> Result[Int, String] {
  let db_path = path_join(repo, ".agentic/fact_store/index.sqlite")
  if !is_file_follow(db_path) {
    return Err("fact_store_unindexed_read_only")
  }
  let db = cli_sql_open_ro_raw(db_path)
  if db < 0 {
    return Err("Failed to open SQLite database read-only: \{db_path}")
  }
  Ok(db)
}

///|
fn cli_sql_open_for_mode(repo : String, read_only : Bool) -> Result[Int, String] {
  if read_only {
    cli_sql_open_readonly(repo)
  } else {
    cli_sql_open_initialized(repo)
  }
}

///|
fn cli_sql_open_initialized(repo : String) -> Result[Int, String] {
  let db_path = cli_sqlite_path(repo)
  let db = cli_sql_open_raw(db_path)
  if db < 0 {
    return Err("Failed to open SQLite database: \{db_path}")
  }
  match cli_sql_exec_retry(db, "PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA busy_timeout = 5000;") {
    Ok(_) => ()
    Err(e) => {
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  // Fast check: only skip migration/DDL when marker AND required D1-D5 columns/constraints are verified!
  if cli_sql_schema_is_migrated(db) {
    return Ok(db)
  }
  let need_fk_off = cli_sql_needs_candidate_overlays_rebuild(db) ||
    cli_sql_needs_entities_edges_rebuild(db)
  if need_fk_off {
    match cli_sql_exec_retry(db, "PRAGMA foreign_keys = OFF;") {
      Ok(_) => ()
      Err(e) => {
        ignore(c_sql_close(db))
        return Err(e)
      }
    }
  }
  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => {
      if need_fk_off {
        ignore(cli_sql_exec_raw(db, "PRAGMA foreign_keys = ON;"))
      }
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  match cli_sql_migrate_legacy_tables_in_tx(db) {
    Ok(_) => ()
    Err(e) => {
      ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
      if need_fk_off {
        ignore(cli_sql_exec_raw(db, "PRAGMA foreign_keys = ON;"))
      }
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  match cli_sql_exec_retry(db, cli_embedded_fact_store_ddl()) {
    Ok(_) => ()
    Err(e) => {
      ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
      if need_fk_off {
        ignore(cli_sql_exec_raw(db, "PRAGMA foreign_keys = ON;"))
      }
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  match cli_sql_set_meta(db, "storage_prereqs_schema", "selune-sqlite-d1-d5/1") {
    Ok(_) => ()
    Err(e) => {
      ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
      if need_fk_off {
        ignore(cli_sql_exec_raw(db, "PRAGMA foreign_keys = ON;"))
      }
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  match cli_sql_exec_retry(db, "COMMIT;") {
    Ok(_) => {
      if need_fk_off {
        ignore(cli_sql_exec_retry(db, "PRAGMA foreign_keys = ON;"))
      }
      Ok(db)
    }
    Err(e) => {
      ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
      if need_fk_off {
        ignore(cli_sql_exec_raw(db, "PRAGMA foreign_keys = ON;"))
      }
      ignore(c_sql_close(db))
      Err(e)
    }
  }
}

///|
fn cli_sql_get_meta(db : Int, key : String) -> String? {
  let st = cli_sql_prepare_raw(db, "SELECT value FROM schema_meta WHERE key = ?1")
  if st < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st, 1, key))
  let rc = c_sql_step(st)
  let out = if rc == 100 { Some(cli_sql_col_text(st, 0)) } else { None }
  ignore(c_sql_finalize(st))
  out
}

///|
fn cli_sql_set_meta(db : Int, key : String, value : String) -> Result[Unit, String] {
  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO schema_meta(key, value) VALUES (?1, ?2) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
  )
  if st < 0 {
    return Err("prepare schema_meta failed: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, key))
  ignore(cli_sql_bind_text(st, 2, value))
  cli_sql_step_done(db, st)
}

///|
fn ensure_rev_prefix(raw : String) -> String {
  if raw.has_prefix("rev:") {
    raw
  } else if raw.is_empty() {
    "rev:working-tree"
  } else {
    "rev:" + raw
  }
}

///|
fn ensure_tc_digest_col(raw : String) -> String {
  if raw.has_prefix("tc:sha256:") && raw.length() == 74 {
    raw
  } else {
    "tc:sha256:" + sha256_str_hex(raw)
  }
}

///|
fn ensure_cand_id_col(raw : String) -> String {
  if raw.has_prefix("cand:") {
    raw
  } else {
    "cand:" + raw
  }
}

///|
fn ensure_closure_col(raw : String) -> String {
  if raw.has_prefix("cl:sha256:") && raw.length() == 74 {
    raw
  } else {
    "cl:sha256:" + sha256_str_hex(raw)
  }
}

///|
fn ensure_sha256_71(raw : String) -> String {
  if raw.has_prefix("sha256:") && raw.length() == 71 {
    raw
  } else {
    "sha256:" + sha256_str_hex(raw)
  }
}

///|
fn map_cli_status_to_overlay_col(raw : String) -> String {
  match raw {
    "committed" => "committed"
    "cancelled" => "cancelled"
    "abandoned" => "abandoned"
    "expired" => "expired"
    _ => "active"
  }
}

///|
fn sqlite_publish_facts(
  repo : String,
  rev_raw : String,
  tc_digest_raw : String,
  manifest : Json,
  pkg_shards : Array[(String, String, String, Json)],
  defs_by_vid : Map[String, Json],
  tests_by_eid : Map[String, Json],
) -> Result[Unit, String] {
  let rev = ensure_rev_prefix(rev_raw)
  let tc_digest = ensure_tc_digest_col(tc_digest_raw)
  let manifest_digest = jget_str_or(manifest, "manifest_digest", "")
  let man_hex = if manifest_digest.has_prefix("man:sha256:") {
    substr(manifest_digest, 11, manifest_digest.length())
  } else {
    sha256_str_hex(canonical_json(manifest))
  }
  let kl_opt : String? = match jget_str(manifest, "knowledge_layer") {
    Some(s) if s.has_prefix("sha256:") && s.length() == 71 => Some(s)
    _ => None
  }
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let ts = cli_sql_now_unix_s()

  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let fail_tx = fn(msg : String) -> Result[Unit, String] {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    Err(msg)
  }
  match cli_sql_exec_retry(db, "PRAGMA defer_foreign_keys = ON;") {
    Ok(_) => ()
    Err(e) => return fail_tx("defer_foreign_keys: \{e}")
  }

  // 1. Shards table
  for item in pkg_shards {
    let (pk, shard_digest, shard_raw, shard_json) = item
    let shard_hex = if shard_digest.has_prefix("sha256:") {
      substr(shard_digest, 7, shard_digest.length())
    } else {
      sha256_str_hex(shard_raw)
    }
    let sk_digest = match jget(shard_json, "shard_key") {
      Some(sk) => "sha256:" + sha256_str_hex(canonical_json(sk))
      None => shard_digest
    }
    let ent_count = jget_arr(shard_json, "entities").length()
    let edge_count = jget_arr(shard_json, "edges").length()
    let st = cli_sql_prepare_raw(
      db,
      "INSERT INTO shards(shard_digest, package, revision, toolchain_digest, fact_schema, shard_key_digest, blob_path, byte_size, entity_count, edge_count, created_at_unix_s) VALUES (?1, ?2, ?3, ?4, 'moonbit-source-facts/1', ?5, ?6, ?7, ?8, ?9, ?10) ON CONFLICT(shard_digest) DO NOTHING",
    )
    if st < 0 {
      return fail_tx("prepare shards: " + cli_sql_errmsg(db))
    }
    ignore(cli_sql_bind_text(st, 1, ensure_sha256_71(shard_digest)))
    ignore(cli_sql_bind_text(st, 2, pk))
    ignore(cli_sql_bind_text(st, 3, rev))
    ignore(cli_sql_bind_text(st, 4, tc_digest))
    ignore(cli_sql_bind_text(st, 5, ensure_sha256_71(sk_digest)))
    ignore(cli_sql_bind_text(st, 6, "shards/" + shard_hex + ".json"))
    ignore(c_sql_bind_int64(st, 7, @utf8.encode(shard_raw).length().to_int64()))
    ignore(c_sql_bind_int64(st, 8, ent_count.to_int64()))
    ignore(c_sql_bind_int64(st, 9, edge_count.to_int64()))
    ignore(c_sql_bind_int64(st, 10, ts))
    match cli_sql_step_done(db, st) {
      Ok(_) => ()
      Err(e) => return fail_tx("insert shard \{pk}: \{e}")
    }
  }

  // 2. Manifest + revision_index + manifest_shards (atomic update on republish!)
  let mut old_man_digest : String? = None
  let st_old = cli_sql_prepare_raw(
    db,
    "SELECT manifest_digest FROM manifests WHERE revision = ?1 AND toolchain_digest = ?2",
  )
  if st_old >= 0 {
    ignore(cli_sql_bind_text(st_old, 1, rev))
    ignore(cli_sql_bind_text(st_old, 2, tc_digest))
    if c_sql_step(st_old) == 100 {
      old_man_digest = Some(cli_sql_col_text(st_old, 0))
    }
    ignore(c_sql_finalize(st_old))
  }

  // Delete old shard mappings for any prior manifest_digest under this (rev, tc_digest)
  match old_man_digest {
    Some(old_dig) => {
      let st_dms_old = cli_sql_prepare_raw(
        db,
        "DELETE FROM manifest_shards WHERE manifest_digest = ?1",
      )
      if st_dms_old >= 0 {
        ignore(cli_sql_bind_text(st_dms_old, 1, old_dig))
        match cli_sql_step_done(db, st_dms_old) {
          Ok(_) => ()
          Err(e) => return fail_tx("delete old manifest_shards: \{e}")
        }
      }
    }
    None => ()
  }

  let st_man = cli_sql_prepare_raw(
    db,
    "INSERT INTO manifests(manifest_digest, revision, toolchain_digest, fact_schema, knowledge_layer_digest, parent_revision, signature_alg, signature_key_id, signature_hex, blob_path, created_at_unix_s) VALUES (?1, ?2, ?3, 'moonbit-source-facts/1', ?4, NULL, NULL, NULL, NULL, ?5, ?6) ON CONFLICT(revision, toolchain_digest) DO UPDATE SET manifest_digest = excluded.manifest_digest, fact_schema = excluded.fact_schema, knowledge_layer_digest = excluded.knowledge_layer_digest, blob_path = excluded.blob_path, created_at_unix_s = excluded.created_at_unix_s",
  )
  if st_man < 0 {
    return fail_tx("prepare manifests: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_man, 1, manifest_digest))
  ignore(cli_sql_bind_text(st_man, 2, rev))
  ignore(cli_sql_bind_text(st_man, 3, tc_digest))
  ignore(cli_sql_bind_opt_text(st_man, 4, kl_opt))
  ignore(cli_sql_bind_text(st_man, 5, "manifests/" + man_hex + ".json"))
  ignore(c_sql_bind_int64(st_man, 6, ts))
  match cli_sql_step_done(db, st_man) {
    Ok(_) => ()
    Err(e) => return fail_tx("insert manifest: \{e}")
  }

  let active_man_digest = manifest_digest

  // Re-point any existing candidate_overlays whose base_manifest_digest referenced the replaced manifest
  match old_man_digest {
    Some(old_dig) if old_dig != active_man_digest => {
      let st_co_repoint = cli_sql_prepare_raw(
        db,
        "UPDATE candidate_overlays SET base_manifest_digest = ?1 WHERE base_manifest_digest = ?2",
      )
      if st_co_repoint >= 0 {
        ignore(cli_sql_bind_text(st_co_repoint, 1, active_man_digest))
        ignore(cli_sql_bind_text(st_co_repoint, 2, old_dig))
        match cli_sql_step_done(db, st_co_repoint) {
          Ok(_) => ()
          Err(e) => return fail_tx("repoint candidate_overlays: \{e}")
        }
      }
    }
    _ => ()
  }

  let st_ri = cli_sql_prepare_raw(
    db,
    "INSERT INTO revision_index(revision, toolchain_digest, manifest_digest, accepted) VALUES (?1, ?2, ?3, 1) ON CONFLICT(revision, toolchain_digest) DO UPDATE SET manifest_digest = excluded.manifest_digest, accepted = 1",
  )
  if st_ri < 0 {
    return fail_tx("prepare revision_index: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_ri, 1, rev))
  ignore(cli_sql_bind_text(st_ri, 2, tc_digest))
  ignore(cli_sql_bind_text(st_ri, 3, active_man_digest))
  match cli_sql_step_done(db, st_ri) {
    Ok(_) => ()
    Err(e) => return fail_tx("insert revision_index: \{e}")
  }

  let st_dms = cli_sql_prepare_raw(
    db,
    "DELETE FROM manifest_shards WHERE manifest_digest = ?1",
  )
  if st_dms >= 0 {
    ignore(cli_sql_bind_text(st_dms, 1, active_man_digest))
    ignore(cli_sql_step_done(db, st_dms))
  }
  for item in pkg_shards {
    let (pk, shard_digest, _, _) = item
    let st_ms = cli_sql_prepare_raw(
      db,
      "INSERT OR REPLACE INTO manifest_shards(manifest_digest, package, shard_digest) VALUES (?1, ?2, ?3)",
    )
    if st_ms < 0 {
      return fail_tx("prepare manifest_shards: " + cli_sql_errmsg(db))
    }
    ignore(cli_sql_bind_text(st_ms, 1, active_man_digest))
    ignore(cli_sql_bind_text(st_ms, 2, pk))
    ignore(cli_sql_bind_text(st_ms, 3, ensure_sha256_71(shard_digest)))
    match cli_sql_step_done(db, st_ms) {
      Ok(_) => ()
      Err(e) => return fail_tx("insert manifest_shards: \{e}")
    }
  }

  // 3. Refresh entities & edges for this revision (entities first, then edges)
  let st_de = cli_sql_prepare_raw(db, "DELETE FROM edges WHERE revision = ?1")
  if st_de >= 0 {
    ignore(cli_sql_bind_text(st_de, 1, rev))
    ignore(cli_sql_step_done(db, st_de))
  }
  let st_dn = cli_sql_prepare_raw(db, "DELETE FROM entities WHERE revision = ?1")
  if st_dn >= 0 {
    ignore(cli_sql_bind_text(st_dn, 1, rev))
    ignore(cli_sql_step_done(db, st_dn))
  }

  let present_entities : Map[String, Bool] = Map([])
  for item in pkg_shards {
    let (pk, shard_digest, _, shard_json) = item
    let sd = ensure_sha256_71(shard_digest)
    for ent in jget_arr(shard_json, "entities") {
      let eid = jget_str_or(ent, "entity_id", "")
      let etype = jget_str_or(ent, "entity_type", "")
      let prov = jget_str_or(ent, "provenance", "parser_extracted")
      if eid.is_empty() || etype.is_empty() {
        continue
      }
      let props = jget(ent, "properties").unwrap_or(jobj([]))
      let pkg_col = jget_str_or(props, "package", pk)
      let lid_col = jget_str(props, "logical_id")
      let if_col : String? = match jget_str(props, "interface_digest") {
        Some(s) if s.has_prefix("if:sha256:") => Some(s)
        _ => None
      }
      let body_col : String? = match jget_str(props, "body_digest") {
        Some(s) if s.has_prefix("body:sha256:") => Some(s)
        _ => None
      }
      let cl_col : String? = match jget_str(props, "closure_digest") {
        Some(s) if s.has_prefix("cl:sha256:") => Some(s)
        _ => None
      }
      // Enrich provenance_meta_json (not copied into ogs_graph_nodes!) with CLI snapshot metadata
      let pmeta_m : Map[String, Json] = Map([])
      match jget(ent, "provenance_meta") {
        Some(Object(pm)) => pm.each((k, v) => pmeta_m[k] = v)
        _ => ()
      }
      if etype == "DefinitionVersion" {
        match defs_by_vid.get(eid) {
          Some(dj) => pmeta_m["cli_def"] = dj
          None => ()
        }
      } else if etype == "Specification" || etype == "ProofObligation" {
        match tests_by_eid.get(eid) {
          Some(tj) => pmeta_m["cli_test"] = tj
          None => ()
        }
      }
      let pmeta_str : String? = if pmeta_m.is_empty() {
        None
      } else {
        Some(canonical_json(Json::object(pmeta_m)))
      }
      let st_e = cli_sql_prepare_raw(
        db,
        "INSERT OR IGNORE INTO entities(revision, entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, provenance_meta_json, properties_json, shard_digest) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)",
      )
      if st_e < 0 {
        return fail_tx("prepare entities: " + cli_sql_errmsg(db))
      }
      ignore(cli_sql_bind_text(st_e, 1, rev))
      ignore(cli_sql_bind_text(st_e, 2, eid))
      ignore(cli_sql_bind_text(st_e, 3, etype))
      ignore(cli_sql_bind_text(st_e, 4, pkg_col))
      ignore(cli_sql_bind_text(st_e, 5, prov))
      ignore(cli_sql_bind_opt_text(st_e, 6, lid_col))
      ignore(cli_sql_bind_opt_text(st_e, 7, if_col))
      ignore(cli_sql_bind_opt_text(st_e, 8, body_col))
      ignore(cli_sql_bind_opt_text(st_e, 9, cl_col))
      ignore(cli_sql_bind_opt_text(st_e, 10, pmeta_str))
      ignore(cli_sql_bind_text(st_e, 11, canonical_json(props)))
      ignore(cli_sql_bind_text(st_e, 12, sd))
      match cli_sql_step_done(db, st_e) {
        Ok(_) => present_entities[eid] = true
        Err(e) => return fail_tx("insert entity \{eid}: \{e}")
      }
    }
  }

  for item in pkg_shards {
    let (_, shard_digest, _, shard_json) = item
    let sd = ensure_sha256_71(shard_digest)
    for edge in jget_arr(shard_json, "edges") {
      let edge_id = jget_str_or(edge, "edge_id", "")
      let rel_type = jget_str_or(edge, "rel_type", "")
      let from_id = jget_str_or(edge, "from_id", "")
      let to_id = jget_str_or(edge, "to_id", "")
      let prov = jget_str_or(edge, "provenance", "parser_extracted")
      if edge_id.is_empty() ||
        rel_type.is_empty() ||
        present_entities.get(from_id) is None ||
        present_entities.get(to_id) is None {
        continue
      }
      let props = jget(edge, "properties").unwrap_or(jobj([]))
      let pmeta : String? = match jget(edge, "provenance_meta") {
        Some(v) => Some(canonical_json(v))
        None => None
      }
      let st_ed = cli_sql_prepare_raw(
        db,
        "INSERT OR IGNORE INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json, shard_digest) VALUES (?1, ?2, ?3, ?1, ?4, ?1, ?5, ?6, ?7, ?8, ?9)",
      )
      if st_ed < 0 {
        return fail_tx("prepare edges: " + cli_sql_errmsg(db))
      }
      ignore(cli_sql_bind_text(st_ed, 1, rev))
      ignore(cli_sql_bind_text(st_ed, 2, edge_id))
      ignore(cli_sql_bind_text(st_ed, 3, rel_type))
      ignore(cli_sql_bind_text(st_ed, 4, from_id))
      ignore(cli_sql_bind_text(st_ed, 5, to_id))
      ignore(cli_sql_bind_text(st_ed, 6, prov))
      ignore(cli_sql_bind_opt_text(st_ed, 7, pmeta))
      ignore(cli_sql_bind_text(st_ed, 8, canonical_json(props)))
      ignore(cli_sql_bind_text(st_ed, 9, sd))
      match cli_sql_step_done(db, st_ed) {
        Ok(_) => ()
        Err(e) => return fail_tx("insert edge \{edge_id}: \{e}")
      }
    }
  }

  // 4. D5: Auto-materialize OGS Graph Adapter tables inside the same transaction!
  let st_doe = cli_sql_prepare_raw(
    db,
    "DELETE FROM ogs_graph_edges WHERE revision = ?1",
  )
  if st_doe >= 0 {
    ignore(cli_sql_bind_text(st_doe, 1, rev))
    ignore(cli_sql_step_done(db, st_doe))
  }
  let st_don = cli_sql_prepare_raw(
    db,
    "DELETE FROM ogs_graph_nodes WHERE revision = ?1",
  )
  if st_don >= 0 {
    ignore(cli_sql_bind_text(st_don, 1, rev))
    ignore(cli_sql_step_done(db, st_don))
  }
  let st_ion = cli_sql_prepare_raw(
    db,
    "INSERT OR REPLACE INTO ogs_graph_nodes(revision, entity_id, label, provenance, props_json) SELECT revision, entity_id, entity_type, provenance, properties_json FROM entities WHERE revision = ?1",
  )
  if st_ion < 0 {
    return fail_tx("prepare ogs_graph_nodes: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_ion, 1, rev))
  match cli_sql_step_done(db, st_ion) {
    Ok(_) => ()
    Err(e) => return fail_tx("project ogs_graph_nodes: \{e}")
  }
  let st_ioe = cli_sql_prepare_raw(
    db,
    "INSERT OR REPLACE INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) SELECT revision, from_id, rel_type, to_id, provenance, properties_json FROM edges WHERE revision = ?1",
  )
  if st_ioe < 0 {
    return fail_tx("prepare ogs_graph_edges: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_ioe, 1, rev))
  match cli_sql_step_done(db, st_ioe) {
    Ok(_) => ()
    Err(e) => return fail_tx("project ogs_graph_edges: \{e}")
  }

  match cli_sql_set_meta(db, "active_manifest:" + rev, active_man_digest) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  match cli_sql_exec_retry(db, "COMMIT;") {
    Ok(_) => Ok(())
    Err(e) => fail_tx(e)
  }
}

///|
fn sqlite_load_snapshot(
  repo : String,
  rev_raw : String,
  tc_digest_raw : String,
) -> Json? {
  sqlite_load_snapshot_mode(repo, rev_raw, tc_digest_raw, false)
}

///|
fn sqlite_load_snapshot_mode(
  repo : String,
  rev_raw : String,
  tc_digest_raw : String,
  read_only : Bool,
) -> Json? {
  let rev = ensure_rev_prefix(rev_raw)
  let tc_digest = ensure_tc_digest_col(tc_digest_raw)
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(_) => return None
  }
  defer ignore(c_sql_close(db))
  // Pin a single SQLite read snapshot so concurrent republish cannot tear
  // manifests, manifest_shards, entities, and edges across revisions/digests.
  match cli_sql_exec_retry(db, "BEGIN DEFERRED;") {
    Ok(_) => ()
    Err(_) => return None
  }
  defer ignore(cli_sql_exec_raw(db, "COMMIT;"))

  // Lookup accepted manifest for exact (rev, tc_digest)
  let st_ri = cli_sql_prepare_raw(
    db,
    "SELECT r.manifest_digest, m.knowledge_layer_digest FROM revision_index r JOIN manifests m ON m.manifest_digest = r.manifest_digest WHERE r.revision = ?1 AND r.toolchain_digest = ?2 AND r.accepted = 1",
  )
  if st_ri < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st_ri, 1, rev))
  ignore(cli_sql_bind_text(st_ri, 2, tc_digest))
  if c_sql_step(st_ri) != 100 {
    ignore(c_sql_finalize(st_ri))
    return None
  }
  let man_digest = cli_sql_col_text(st_ri, 0)
  let kl_opt = cli_sql_col_opt_text(st_ri, 1)
  ignore(c_sql_finalize(st_ri))

  // Ensure entities currently materialized for `rev` belong to this (rev, tc_digest) manifest
  if cli_sql_get_meta(db, "active_manifest:" + rev) != Some(man_digest) {
    return None
  }

  // Reconstruct manifest.shards from manifest_shards
  let shards_map : Map[String, Json] = Map([])
  let st_ms = cli_sql_prepare_raw(
    db,
    "SELECT package, shard_digest FROM manifest_shards WHERE manifest_digest = ?1 ORDER BY package ASC",
  )
  if st_ms < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st_ms, 1, man_digest))
  for ;; {
    let rc = c_sql_step(st_ms)
    if rc == 100 {
      shards_map[cli_sql_col_text(st_ms, 0)] = jstr(cli_sql_col_text(st_ms, 1))
    } else {
      break
    }
  }
  ignore(c_sql_finalize(st_ms))

  let manifest = jobj([
    ("schema", jstr("moonbit-graph-manifest/1")),
    ("revision", jstr(rev)),
    ("toolchain_digest", jstr(tc_digest)),
    ("fact_schema", jstr("moonbit-source-facts/1")),
    ("shards", Json::object(shards_map)),
    (
      "knowledge_layer",
      match kl_opt {
        Some(k) => jstr(k)
        None => jnull()
      },
    ),
    ("manifest_digest", jstr(man_digest)),
  ])

  // Reconstruct definitions and tests_and_specs from entities
  let defs_out : Array[Json] = []
  let tests_out : Array[Json] = []
  let st_ent = cli_sql_prepare_raw(
    db,
    "SELECT entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, provenance_meta_json, properties_json FROM entities WHERE revision = ?1 ORDER BY package ASC, entity_id ASC",
  )
  if st_ent < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st_ent, 1, rev))
  let ld_props_by_id : Map[String, Json] = Map([])
  let dv_rows : Array[(String, String, String, String, String?, String)] = []
  for ;; {
    let rc = c_sql_step(st_ent)
    if rc != 100 {
      break
    }
    let eid = cli_sql_col_text(st_ent, 0)
    let etype = cli_sql_col_text(st_ent, 1)
    let pkg = cli_sql_col_text(st_ent, 2)
    let prov = cli_sql_col_text(st_ent, 3)
    let pmeta_opt = cli_sql_col_opt_text(st_ent, 8)
    let props_str = cli_sql_col_text(st_ent, 9)
    if etype == "LogicalDefinition" {
      match parse_json_str(props_str) {
        Ok(pj) => ld_props_by_id[eid] = pj
        Err(_) => ()
      }
    } else if etype == "DefinitionVersion" {
      dv_rows.push((eid, pkg, prov, cli_sql_col_opt_text(st_ent, 4).unwrap_or(""), pmeta_opt, props_str))
    } else if etype == "Specification" || etype == "ProofObligation" {
      match pmeta_opt {
        Some(pm_s) =>
          match parse_json_str(pm_s) {
            Ok(pmj) =>
              match jget(pmj, "cli_test") {
                Some(tj) => tests_out.push(tj)
                None => ()
              }
            Err(_) => ()
          }
        None => ()
      }
    }
  }
  ignore(c_sql_finalize(st_ent))

  for row in dv_rows {
    let (vid, pkg, prov, lid, pmeta_opt, props_str) = row
    let mut restored : Json? = None
    match pmeta_opt {
      Some(pm_s) =>
        match parse_json_str(pm_s) {
          Ok(pmj) => restored = jget(pmj, "cli_def")
          Err(_) => ()
        }
      None => ()
    }
    match restored {
      Some(dj) => defs_out.push(dj)
      None => {
        let props = parse_json_str(props_str).unwrap_or(jobj([]))
        let ld = ld_props_by_id.get(lid).unwrap_or(jobj([]))
        let span = jget(ld, "span").unwrap_or(jget(props, "span").unwrap_or(jobj([])))
        defs_out.push(
          jobj([
            ("logical_id", jstr(lid)),
            ("package", jstr(pkg)),
            ("pkg_leaf", jstr(path_basename(pkg))),
            ("kind", jstr(jget_str_or(ld, "kind", "fn"))),
            ("name", jstr(jget_str_or(ld, "name", ""))),
            ("visibility", jstr(jget_str_or(ld, "visibility", "priv"))),
            ("signature", jstr(jget_str_or(props, "signature", ""))),
            ("doc_comment", jstr(jget_str_or(props, "doc_comment", ""))),
            ("body", jstr("")),
            ("interface_digest", jstr(jget_str_or(props, "interface_digest", ""))),
            ("body_digest", jstr(jget_str_or(props, "body_digest", ""))),
            ("closure_digest", jstr(jget_str_or(props, "closure_digest", ""))),
            ("version_id", jstr(vid)),
            ("file", jstr(jget_str_or(span, "file_path", ""))),
            ("start_line", jint(jget_int(span, "start_line").unwrap_or(1))),
            ("end_line", jint(jget_int(span, "end_line").unwrap_or(1))),
            ("provenance", jstr(prov)),
            ("extractor", jstr("sqlite_fact_store")),
          ]),
        )
      }
    }
  }

  // Reconstruct edges from edges table
  let edges_out : Array[Json] = []
  let st_ed = cli_sql_prepare_raw(
    db,
    "SELECT edge_id, rel_type, from_id, to_id, provenance, provenance_meta_json, properties_json FROM edges WHERE revision = ?1 ORDER BY edge_id ASC",
  )
  if st_ed < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st_ed, 1, rev))
  for ;; {
    let rc = c_sql_step(st_ed)
    if rc != 100 {
      break
    }
    let eid = cli_sql_col_text(st_ed, 0)
    let rt = cli_sql_col_text(st_ed, 1)
    let fid = cli_sql_col_text(st_ed, 2)
    let tid = cli_sql_col_text(st_ed, 3)
    let prov = cli_sql_col_text(st_ed, 4)
    let pmeta_opt = cli_sql_col_opt_text(st_ed, 5)
    let props_str = cli_sql_col_text(st_ed, 6)
    let entries : Array[(String, Json)] = [
      ("edge_id", jstr(eid)),
      ("rel_type", jstr(rt)),
      ("revision", jstr(rev)),
      ("from_revision", jstr(rev)),
      ("from_id", jstr(fid)),
      ("to_revision", jstr(rev)),
      ("to_id", jstr(tid)),
      ("provenance", jstr(prov)),
      ("properties", parse_json_str(props_str).unwrap_or(jobj([]))),
    ]
    match pmeta_opt {
      Some(pm_s) =>
        match parse_json_str(pm_s) {
          Ok(pmj) => entries.push(("provenance_meta", pmj))
          Err(_) => ()
        }
      None => ()
    }
    edges_out.push(jobj(entries))
  }
  ignore(c_sql_finalize(st_ed))

  Some(
    jobj([
      ("revision", jstr(rev)),
      ("toolchain_digest", jstr(tc_digest)),
      ("manifest", manifest),
      ("definitions", jarr(defs_out)),
      ("tests_and_specs", jarr(tests_out)),
      ("edges", jarr(edges_out)),
    ]),
  )
}

///|
/// SQLite Graph Adapter: query `ogs_graph_nodes` (`LogicalDefinition` + `VERSION_OF` -> `DefinitionVersion`)
/// directly inside `.agentic/fact_store/index.sqlite`.
pub fn sqlite_graph_find_definitions(
  repo : String,
  rev_raw : String,
  name_q : String,
  type_q : String,
  pkg_q : String,
  kind_q : String,
) -> Result[Array[Json], String] {
  sqlite_graph_find_definitions_mode(
    repo, rev_raw, name_q, type_q, pkg_q, kind_q, false,
  )
}

///|
fn sqlite_graph_find_definitions_mode(
  repo : String,
  rev_raw : String,
  name_q : String,
  type_q : String,
  pkg_q : String,
  kind_q : String,
  read_only : Bool,
) -> Result[Array[Json], String] {
  let rev = ensure_rev_prefix(rev_raw)
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  // Pin a single SQLite read snapshot across both node and edge WITH RECURSIVE queries.
  match cli_sql_exec_retry(db, "BEGIN DEFERRED;") {
    Ok(_) => ()
    Err(e) => return Err("begin read snapshot failed: \{e}")
  }
  defer ignore(cli_sql_exec_raw(db, "COMMIT;"))
  let sql =
    "SELECT n.entity_id, n.provenance, n.props_json, COALESCE(dv.props_json, '{}')" +
    " FROM ogs_graph_nodes n" +
    " LEFT JOIN ogs_graph_edges ve ON ve.revision = n.revision AND ve.rel_type = 'VERSION_OF' AND ve.to_id = n.entity_id" +
    " LEFT JOIN ogs_graph_nodes dv ON dv.revision = n.revision AND dv.label = 'DefinitionVersion' AND dv.entity_id = ve.from_id" +
    " WHERE n.revision = ?1 AND n.label = 'LogicalDefinition'" +
    " ORDER BY n.entity_id ASC"
  let st = cli_sql_prepare_raw(db, sql)
  if st < 0 {
    return Err("prepare ogs_graph find failed: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, rev))
  let matched : Array[(String, Json)] = []
  let seen : Map[String, Bool] = Map([])
  for ;; {
    let rc = c_sql_step(st)
    if rc != 100 {
      break
    }
    let lid = cli_sql_col_text(st, 0)
    if seen.get(lid) is Some(true) {
      continue
    }
    let prov = cli_sql_col_text(st, 1)
    let ld_props = parse_json_str(cli_sql_col_text(st, 2)).unwrap_or(jobj([]))
    let dv_props = parse_json_str(cli_sql_col_text(st, 3)).unwrap_or(jobj([]))
    let pkg = jget_str_or(ld_props, "package", jget_str_or(dv_props, "package", ""))
    let name = jget_str_or(ld_props, "name", "")
    let kind = jget_str_or(ld_props, "kind", "")
    let sig = jget_str_or(dv_props, "signature", "")
    let leaf = path_basename(pkg)
    let full_name = ascii_lower("\{pkg}.\{name}")
    let leaf_name = ascii_lower("\{leaf}.\{name}")
    if !name_q.is_empty() &&
      !ascii_lower(name).contains(name_q) &&
      !full_name.contains(name_q) &&
      !leaf_name.contains(name_q) &&
      !ascii_lower(lid).contains(name_q) {
      continue
    }
    if !type_q.is_empty() && !ascii_lower(sig).contains(type_q) {
      continue
    }
    if !pkg_q.is_empty() &&
      pkg_q != ascii_lower(pkg) &&
      pkg_q != ascii_lower(leaf) {
      continue
    }
    if !kind_q.is_empty() && ascii_lower(kind) != kind_q {
      continue
    }
    seen[lid] = true
    let span = jget(ld_props, "span").unwrap_or(jget(dv_props, "span").unwrap_or(jobj([])))
    matched.push(
      (
        lid,
        jobj([
          ("logical_id", jstr(lid)),
          ("package", jstr(pkg)),
          ("kind", jstr(kind)),
          ("name", jstr(name)),
          ("visibility", jstr(jget_str_or(ld_props, "visibility", "priv"))),
          ("signature", jstr(sig)),
          ("interface_digest", jstr(jget_str_or(dv_props, "interface_digest", ""))),
          ("body_digest", jstr(jget_str_or(dv_props, "body_digest", ""))),
          ("closure_digest", jstr(jget_str_or(dv_props, "closure_digest", ""))),
          ("file", jstr(jget_str_or(span, "file_path", ""))),
          ("line", jint(jget_int(span, "start_line").unwrap_or(1))),
          ("provenance", jstr(prov)),
        ]),
      ),
    )
  }
  ignore(c_sql_finalize(st))
  matched.sort_by((a, b) => lex_compare(a.0, b.0))
  let out : Array[Json] = []
  for item in matched {
    out.push(item.1)
  }
  Ok(out)
}

///|
/// SQLite Graph Adapter: real `WITH RECURSIVE` CTE traversal over `ogs_graph_edges`
/// and `ogs_graph_nodes` with cycle prevention (`instr(w.path, ...)=0`) for `deps`,
/// `dependents`, `impact`, and `context build`.
pub fn sqlite_graph_traverse(
  repo : String,
  rev_raw : String,
  root_id : String,
  direction : String,
  depth : Int,
) -> Result[(Array[Json], Array[Json]), String] {
  sqlite_graph_traverse_mode(repo, rev_raw, root_id, direction, depth, false)
}

///|
fn sqlite_graph_traverse_mode(
  repo : String,
  rev_raw : String,
  root_id : String,
  direction : String,
  depth : Int,
  read_only : Bool,
) -> Result[(Array[Json], Array[Json]), String] {
  let rev = ensure_rev_prefix(rev_raw)
  let steps = if depth < 0 { 0 } else if depth > 32 { 32 } else { depth }
  if steps == 0 {
    return Ok(([], []))
  }
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  // Pin a single SQLite read snapshot across both node and edge WITH RECURSIVE queries.
  match cli_sql_exec_retry(db, "BEGIN DEFERRED;") {
    Ok(_) => ()
    Err(e) => return Err("begin read snapshot failed: \{e}")
  }
  defer ignore(cli_sql_exec_raw(db, "COMMIT;"))

  // 1. WITH RECURSIVE over ogs_graph_edges for reachable LogicalDefinitions
  let join_clause = if direction == "out" {
    " SELECT e.to_id, w.hop + 1, w.path || e.to_id || '|'" +
    " FROM walk w" +
    " JOIN ogs_graph_edges e ON e.revision = ?1 AND e.from_id = w.entity_id AND e.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " WHERE w.hop < ?3 AND instr(w.path, '|' || e.to_id || '|') = 0"
  } else {
    " SELECT e.from_id, w.hop + 1, w.path || e.from_id || '|'" +
    " FROM walk w" +
    " JOIN ogs_graph_edges e ON e.revision = ?1 AND e.to_id = w.entity_id AND e.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " WHERE w.hop < ?3 AND instr(w.path, '|' || e.from_id || '|') = 0"
  }
  let node_sql =
    "WITH RECURSIVE walk(entity_id, hop, path) AS (" +
    " SELECT ?2, 0, '|' || ?2 || '|'" +
    " UNION ALL" +
    join_clause +
    ")," +
    " shortest(entity_id, min_hop) AS (" +
    " SELECT entity_id, MIN(hop)" +
    " FROM walk" +
    " WHERE hop > 0" +
    " GROUP BY entity_id" +
    ")" +
    " SELECT s.entity_id, s.min_hop, COALESCE(n.provenance, 'parser_extracted'), COALESCE(n.props_json, '{}'), COALESCE(dv.props_json, '{}')" +
    " FROM shortest s" +
    " JOIN ogs_graph_nodes n ON n.revision = ?1 AND n.label = 'LogicalDefinition' AND n.entity_id = s.entity_id" +
    " LEFT JOIN ogs_graph_edges ve ON ve.revision = ?1 AND ve.rel_type = 'VERSION_OF' AND ve.to_id = n.entity_id" +
    " LEFT JOIN ogs_graph_nodes dv ON dv.revision = ?1 AND dv.label = 'DefinitionVersion' AND dv.entity_id = ve.from_id" +
    " ORDER BY s.min_hop ASC, s.entity_id ASC"

  let st_n = cli_sql_prepare_raw(db, node_sql)
  if st_n < 0 {
    return Err("prepare WITH RECURSIVE node traversal failed: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_n, 1, rev))
  ignore(cli_sql_bind_text(st_n, 2, root_id))
  ignore(c_sql_bind_int64(st_n, 3, steps.to_int64()))
  let found_defs : Array[Json] = []
  let seen_defs : Map[String, Bool] = Map([])
  for ;; {
    let rc = c_sql_step(st_n)
    if rc != 100 {
      break
    }
    let lid = cli_sql_col_text(st_n, 0)
    if seen_defs.get(lid) is Some(true) {
      continue
    }
    seen_defs[lid] = true
    let raw_hop = c_sql_col_int64(st_n, 1).to_int()
    let hop = if raw_hop < 1 { 1 } else { raw_hop }
    let prov = cli_sql_col_text(st_n, 2)
    let ld_props = parse_json_str(cli_sql_col_text(st_n, 3)).unwrap_or(jobj([]))
    let dv_props = parse_json_str(cli_sql_col_text(st_n, 4)).unwrap_or(jobj([]))
    let span = jget(ld_props, "span").unwrap_or(jget(dv_props, "span").unwrap_or(jobj([])))
    found_defs.push(
      jobj([
        ("logical_id", jstr(lid)),
        ("package", jstr(jget_str_or(ld_props, "package", jget_str_or(dv_props, "package", "")))),
        ("name", jstr(jget_str_or(ld_props, "name", ""))),
        ("signature", jstr(jget_str_or(dv_props, "signature", ""))),
        ("interface_digest", jstr(jget_str_or(dv_props, "interface_digest", ""))),
        ("body_digest", jstr(jget_str_or(dv_props, "body_digest", ""))),
        ("file", jstr(jget_str_or(span, "file_path", ""))),
        ("line", jint(jget_int(span, "start_line").unwrap_or(1))),
        ("provenance", jstr(prov)),
        ("depth", jint(hop)),
      ]),
    )
  }
  ignore(c_sql_finalize(st_n))

  // 2. WITH RECURSIVE over ogs_graph_edges for traversed edges (preserving full edge metadata from `edges`)
  let edge_sql = if direction == "out" {
    "WITH RECURSIVE walk(entity_id, hop, path) AS (" +
    " SELECT ?2, 0, '|' || ?2 || '|'" +
    " UNION ALL" +
    " SELECT e.to_id, w.hop + 1, w.path || e.to_id || '|'" +
    " FROM walk w" +
    " JOIN ogs_graph_edges e ON e.revision = ?1 AND e.from_id = w.entity_id AND e.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " WHERE w.hop < ?3 AND instr(w.path, '|' || e.to_id || '|') = 0" +
    ")" +
    " SELECT DISTINCT ed.edge_id, ed.rel_type, ed.from_id, ed.to_id, ed.provenance, ed.provenance_meta_json, ed.properties_json" +
    " FROM walk w" +
    " JOIN ogs_graph_edges oe ON oe.revision = ?1 AND oe.from_id = w.entity_id AND oe.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " JOIN edges ed ON ed.revision = ?1 AND ed.from_id = oe.from_id AND ed.to_id = oe.to_id AND ed.rel_type = oe.rel_type AND ed.provenance = oe.provenance" +
    " WHERE w.hop < ?3" +
    " ORDER BY ed.edge_id ASC"
  } else {
    "WITH RECURSIVE walk(entity_id, hop, path) AS (" +
    " SELECT ?2, 0, '|' || ?2 || '|'" +
    " UNION ALL" +
    " SELECT e.from_id, w.hop + 1, w.path || e.from_id || '|'" +
    " FROM walk w" +
    " JOIN ogs_graph_edges e ON e.revision = ?1 AND e.to_id = w.entity_id AND e.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " WHERE w.hop < ?3 AND instr(w.path, '|' || e.from_id || '|') = 0" +
    ")" +
    " SELECT DISTINCT ed.edge_id, ed.rel_type, ed.from_id, ed.to_id, ed.provenance, ed.provenance_meta_json, ed.properties_json" +
    " FROM walk w" +
    " JOIN ogs_graph_edges oe ON oe.revision = ?1 AND oe.to_id = w.entity_id AND oe.rel_type IN ('CALLS', 'DEPENDS_ON')" +
    " JOIN edges ed ON ed.revision = ?1 AND ed.from_id = oe.from_id AND ed.to_id = oe.to_id AND ed.rel_type = oe.rel_type AND ed.provenance = oe.provenance" +
    " WHERE w.hop < ?3" +
    " ORDER BY ed.edge_id ASC"
  }
  let st_e = cli_sql_prepare_raw(db, edge_sql)
  if st_e < 0 {
    return Err("prepare WITH RECURSIVE edge traversal failed: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_e, 1, rev))
  ignore(cli_sql_bind_text(st_e, 2, root_id))
  ignore(c_sql_bind_int64(st_e, 3, steps.to_int64()))
  let found_edges : Array[Json] = []
  for ;; {
    let rc = c_sql_step(st_e)
    if rc != 100 {
      break
    }
    let entries : Array[(String, Json)] = [
      ("edge_id", jstr(cli_sql_col_text(st_e, 0))),
      ("rel_type", jstr(cli_sql_col_text(st_e, 1))),
      ("revision", jstr(rev)),
      ("from_revision", jstr(rev)),
      ("from_id", jstr(cli_sql_col_text(st_e, 2))),
      ("to_revision", jstr(rev)),
      ("to_id", jstr(cli_sql_col_text(st_e, 3))),
      ("provenance", jstr(cli_sql_col_text(st_e, 4))),
      ("properties", parse_json_str(cli_sql_col_text(st_e, 6)).unwrap_or(jobj([]))),
    ]
    match cli_sql_col_opt_text(st_e, 5) {
      Some(pm_s) =>
        match parse_json_str(pm_s) {
          Ok(pmj) => entries.push(("provenance_meta", pmj))
          Err(_) => ()
        }
      None => ()
    }
    found_edges.push(jobj(entries))
  }
  ignore(c_sql_finalize(st_e))
  Ok((found_defs, found_edges))
}

// ============================================================================
// Store 2 (D2): Logical ID Registry in SQLite
// ============================================================================

///|
fn sqlite_load_logical_id_registry(repo : String) -> PersistedLogicalRegistry {
  let empty : PersistedLogicalRegistry = {
    registry: @id.LogicalIdRegistry::new(),
    renames: [],
    applied_landings: [],
  }
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return empty
  }
  defer ignore(c_sql_close(db))

  // 1. next_seq from logical_id_counters
  let mut next_seq = 1
  let st_c = cli_sql_prepare_raw(
    db,
    "SELECT next_seq FROM logical_id_counters WHERE scope_key = 'global'",
  )
  if st_c >= 0 {
    if c_sql_step(st_c) == 100 {
      let v = c_sql_col_int64(st_c, 0).to_int()
      if v >= 1 {
        next_seq = v
      }
    }
    ignore(c_sql_finalize(st_c))
  }

  // 2. entries from logical_id_entries
  let entries : Array[(String, @id.LogicalDefId)] = []
  let st_e = cli_sql_prepare_raw(
    db,
    "SELECT symbol_key, logical_id FROM logical_id_entries ORDER BY symbol_key ASC",
  )
  if st_e >= 0 {
    for ;; {
      if c_sql_step(st_e) != 100 {
        break
      }
      let sym_key = cli_sql_col_text(st_e, 0)
      let raw_lid = cli_sql_col_text(st_e, 1)
      match @id.LogicalDefId::parse(raw_lid) {
        Some(lid) => entries.push((sym_key, lid))
        None => ()
      }
    }
    ignore(c_sql_finalize(st_e))
  }

  // 3. renames from logical_id_renames (+ optional landing_id/kind metadata in schema_meta)
  let rename_meta : Map[String, (String, String)] = Map([])
  match cli_sql_get_meta(db, "logical_id_rename_meta") {
    Some(raw_m) =>
      match parse_json_str(raw_m) {
        Ok(Object(m)) =>
          m.each((k, v) =>
            rename_meta[k] = (
              jget_str_or(v, "landing_id", ""),
              jget_str_or(v, "kind", "fn"),
            ),
          )
        _ => ()
      }
    None => ()
  }
  let renames : Array[PersistedRename] = []
  let st_r = cli_sql_prepare_raw(
    db,
    "SELECT commit_rev, op_index, logical_id, package, old_name, new_name FROM logical_id_renames ORDER BY rowid ASC",
  )
  if st_r >= 0 {
    for ;; {
      if c_sql_step(st_r) != 100 {
        break
      }
      let rev = cli_sql_col_text(st_r, 0)
      let op_idx = c_sql_col_int64(st_r, 1).to_int()
      let lid = cli_sql_col_text(st_r, 2)
      let pkg = cli_sql_col_text(st_r, 3)
      let old_name = cli_sql_col_text(st_r, 4)
      let new_name = cli_sql_col_text(st_r, 5)
      let (landing_id, kind) = rename_meta.get("\{rev}|\{op_idx}").unwrap_or(("", "fn"))
      renames.push({
        landing_id,
        revision: rev,
        pkg,
        kind,
        old_name,
        new_name,
        logical_id: lid,
      })
    }
    ignore(c_sql_finalize(st_r))
  }

  let applied_landings : Array[String] = match cli_sql_get_meta(db, "logical_id_applied_landings") {
    Some(raw_a) =>
      match parse_json_str(raw_a) {
        Ok(Array(arr)) => {
          let out : Array[String] = []
          for v in arr {
            match v {
              String(s) => out.push(s)
              _ => ()
            }
          }
          out
        }
        _ => []
      }
    None => []
  }
  {
    registry: @id.LogicalIdRegistry::from_entries(entries, next_seq),
    renames,
    applied_landings,
  }
}

///|
fn sqlite_save_logical_id_registry(
  repo : String,
  state : PersistedLogicalRegistry,
) -> Result[Unit, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let ts = cli_sql_now_unix_s()
  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let fail_tx = fn(msg : String) -> Result[Unit, String] {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    Err(msg)
  }

  let seq = if state.registry.next_sequence() < 1 {
    1
  } else {
    state.registry.next_sequence()
  }
  let st_c = cli_sql_prepare_raw(
    db,
    "INSERT INTO logical_id_counters(scope_key, next_seq) VALUES ('global', ?1) ON CONFLICT(scope_key) DO UPDATE SET next_seq = excluded.next_seq",
  )
  if st_c < 0 {
    return fail_tx("prepare logical_id_counters: " + cli_sql_errmsg(db))
  }
  ignore(c_sql_bind_int64(st_c, 1, seq.to_int64()))
  match cli_sql_step_done(db, st_c) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }

  match cli_sql_exec_retry(db, "DELETE FROM logical_id_entries;") {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  for pair in state.registry.entries() {
    let sym_key = pair.0
    let lid_str = pair.1.to_string()
    let (pkg, kind, cur_name) = match @id.parse_registry_key(sym_key) {
      Some(t) => t
      None => (".", "fn", sym_key)
    }
    let st_e = cli_sql_prepare_raw(
      db,
      "INSERT OR REPLACE INTO logical_id_entries(logical_id, package, kind, current_name, symbol_key, body_digest, interface_digest, updated_rev) VALUES (?1, ?2, ?3, ?4, ?5, NULL, NULL, NULL)",
    )
    if st_e < 0 {
      return fail_tx("prepare logical_id_entries: " + cli_sql_errmsg(db))
    }
    ignore(cli_sql_bind_text(st_e, 1, lid_str))
    ignore(cli_sql_bind_text(st_e, 2, pkg))
    ignore(cli_sql_bind_text(st_e, 3, kind))
    ignore(cli_sql_bind_text(st_e, 4, cur_name))
    ignore(cli_sql_bind_text(st_e, 5, sym_key))
    match cli_sql_step_done(db, st_e) {
      Ok(_) => ()
      Err(e) => return fail_tx(e)
    }
  }

  match cli_sql_exec_retry(db, "DELETE FROM logical_id_renames;") {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  let rmeta : Map[String, Json] = Map([])
  let rev_op_counts : Map[String, Int] = Map([])
  for r in state.renames {
    let c_rev = if r.revision.is_empty() { "rev:local" } else { r.revision }
    let op_idx = rev_op_counts.get(c_rev).unwrap_or(0)
    rev_op_counts[c_rev] = op_idx + 1
    let st_r = cli_sql_prepare_raw(
      db,
      "INSERT OR REPLACE INTO logical_id_renames(commit_rev, op_index, logical_id, package, old_name, new_name, created_at_unix_s) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
    )
    if st_r < 0 {
      return fail_tx("prepare logical_id_renames: " + cli_sql_errmsg(db))
    }
    ignore(cli_sql_bind_text(st_r, 1, c_rev))
    ignore(c_sql_bind_int64(st_r, 2, op_idx.to_int64()))
    ignore(cli_sql_bind_text(st_r, 3, r.logical_id))
    ignore(cli_sql_bind_text(st_r, 4, r.pkg))
    ignore(cli_sql_bind_text(st_r, 5, r.old_name))
    ignore(cli_sql_bind_text(st_r, 6, r.new_name))
    ignore(c_sql_bind_int64(st_r, 7, ts))
    match cli_sql_step_done(db, st_r) {
      Ok(_) => ()
      Err(e) => return fail_tx(e)
    }
    rmeta["\{c_rev}|\{op_idx}"] = jobj([
      ("landing_id", jstr(r.landing_id)),
      ("kind", jstr(r.kind)),
    ])
  }
  match cli_sql_set_meta(db, "logical_id_rename_meta", canonical_json(Json::object(rmeta))) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  match cli_sql_set_meta(db, "logical_id_applied_landings", canonical_json(jstr_arr(state.applied_landings))) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  match cli_sql_exec_retry(db, "COMMIT;") {
    Ok(_) => Ok(())
    Err(e) => fail_tx(e)
  }
}

// ============================================================================
// Store 3 (D1): Append-Only Operation Log in SQLite
// ============================================================================

///|
fn sqlite_append_op_log(
  repo : String,
  landing_id : String,
  revision : String,
  parent_revision : String,
  candidate_id : String,
  operations : Array[Json],
) -> Result[Unit, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let op_entry = jobj([
    ("landing_id", jstr(landing_id)),
    ("revision", jstr(revision)),
    ("parent_revision", jstr(parent_revision)),
    ("candidate_id", jstr(candidate_id)),
    ("operations", jarr(operations)),
  ])
  let first_kind = if operations.is_empty() {
    "Batch"
  } else {
    let k1 = jget_str_or(operations[0], "op", "")
    if !k1.is_empty() { k1 } else { jget_str_or(operations[0], "kind", "Batch") }
  }
  let ts = cli_sql_now_unix_s()
  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO op_log(commit_rev, candidate_id, op_index, op_kind, op_json, created_at_unix_s) VALUES (?1, ?2, 0, ?3, ?4, ?5)",
  )
  if st < 0 {
    return Err("prepare op_log: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, revision))
  ignore(cli_sql_bind_opt_text(st, 2, if candidate_id.is_empty() { None } else { Some(candidate_id) }))
  ignore(cli_sql_bind_text(st, 3, first_kind))
  ignore(cli_sql_bind_text(st, 4, canonical_json(op_entry)))
  ignore(c_sql_bind_int64(st, 5, ts))
  cli_sql_step_done(db, st)
}

///|
fn sqlite_list_op_log(repo : String) -> Array[Json] {
  let out : Array[Json] = []
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return out
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(db, "SELECT op_json FROM op_log ORDER BY seq ASC")
  if st < 0 {
    return out
  }
  for ;; {
    if c_sql_step(st) != 100 {
      break
    }
    match parse_json_str(cli_sql_col_text(st, 0)) {
      Ok(j) => out.push(j)
      Err(_) => ()
    }
  }
  ignore(c_sql_finalize(st))
  out
}

///|
fn sqlite_has_op_log_entry(
  repo : String,
  landing_id : String,
  revision : String,
) -> Bool {
  for rec in sqlite_list_op_log(repo) {
    if (!landing_id.is_empty() &&
      jget_str_or(rec, "landing_id", "") == landing_id) ||
      jget_str_or(rec, "revision", "") == revision {
      return true
    }
  }
  false
}

// ============================================================================
// Store 4 (D3): Candidate Overlays in SQLite
// ============================================================================

///|
pub fn sqlite_save_candidate(
  repo : String,
  cand_json : Json,
) -> Result[Unit, String] {
  let cand_id = ensure_cand_id_col(jget_str_or(cand_json, "candidate_id", ""))
  if cand_id == "cand:" {
    return Err("sqlite_save_candidate: missing candidate_id")
  }
  let base_rev = ensure_rev_prefix(jget_str_or(cand_json, "base", ""))
  let tc_digest = ensure_tc_digest_col(
    jget_str_or(
      cand_json,
      "toolchain_digest",
      get_toolchain_digest(repo).unwrap_or("tc:sha256:" + sha256_str_hex("default")),
    ),
  )
  let status_col = map_cli_status_to_overlay_col(
    jget_str_or(cand_json, "status", "proposed"),
  )
  let ops_json = canonical_json(jarr(jget_arr(cand_json, "operations")))
  let read_set_json = canonical_json(jarr(jget_arr(cand_json, "read_set")))
  let plan_json = canonical_json(
    jobj([
      ("base", jstr(base_rev)),
      ("operations", jarr(jget_arr(cand_json, "operations"))),
      ("read_set", jarr(jget_arr(cand_json, "read_set"))),
    ]),
  )
  let cancelled_at_opt : Int64? = match jget(cand_json, "cancelled_at_unix_s") {
    Some(Number(n, ..)) => Some(n.to_int64())
    _ => None
  }
  let cancel_reason_opt = jget_str(cand_json, "cancel_reason")

  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let ts = cli_sql_now_unix_s()
  let expires = ts + 86400L

  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let fail_tx = fn(msg : String) -> Result[Unit, String] {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    Err(msg)
  }

  // P1 #1: NEVER overwrite a terminal 'cancelled' or 'committed' candidate row!
  let st_cur = cli_sql_prepare_raw(
    db,
    "SELECT status FROM candidate_overlays WHERE candidate_id = ?1",
  )
  if st_cur >= 0 {
    ignore(cli_sql_bind_text(st_cur, 1, cand_id))
    if c_sql_step(st_cur) == 100 {
      let existing_status = cli_sql_col_text(st_cur, 0)
      ignore(c_sql_finalize(st_cur))
      if existing_status == "cancelled" {
        return fail_tx("candidate_cancelled:\{cand_id}")
      }
      if existing_status == "committed" {
        return fail_tx("candidate_committed:\{cand_id}")
      }
    } else {
      ignore(c_sql_finalize(st_cur))
    }
  }

  // Lookup optional base_manifest_digest from revision_index (nullable per D3!)
  let mut base_man : String? = None
  let st_bm = cli_sql_prepare_raw(
    db,
    "SELECT manifest_digest FROM revision_index WHERE revision = ?1 AND toolchain_digest = ?2",
  )
  if st_bm >= 0 {
    ignore(cli_sql_bind_text(st_bm, 1, base_rev))
    ignore(cli_sql_bind_text(st_bm, 2, tc_digest))
    if c_sql_step(st_bm) == 100 {
      base_man = Some(cli_sql_col_text(st_bm, 0))
    }
    ignore(c_sql_finalize(st_bm))
  }

  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO candidate_overlays(candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s, plan_json, ops_json, read_set_json, candidate_json, cancelled_at_unix_s, cancel_reason) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13) ON CONFLICT(candidate_id) DO UPDATE SET base_manifest_digest = COALESCE(excluded.base_manifest_digest, candidate_overlays.base_manifest_digest), base_revision = excluded.base_revision, toolchain_digest = excluded.toolchain_digest, status = excluded.status, expires_at_unix_s = excluded.expires_at_unix_s, plan_json = excluded.plan_json, ops_json = excluded.ops_json, read_set_json = excluded.read_set_json, candidate_json = excluded.candidate_json, cancelled_at_unix_s = COALESCE(excluded.cancelled_at_unix_s, candidate_overlays.cancelled_at_unix_s), cancel_reason = COALESCE(excluded.cancel_reason, candidate_overlays.cancel_reason) WHERE candidate_overlays.status NOT IN ('cancelled', 'committed')",
  )
  if st < 0 {
    return fail_tx("prepare candidate_overlays: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, cand_id))
  ignore(cli_sql_bind_opt_text(st, 2, base_man))
  ignore(cli_sql_bind_text(st, 3, base_rev))
  ignore(cli_sql_bind_text(st, 4, tc_digest))
  ignore(cli_sql_bind_text(st, 5, status_col))
  ignore(c_sql_bind_int64(st, 6, ts))
  ignore(c_sql_bind_int64(st, 7, expires))
  ignore(cli_sql_bind_text(st, 8, plan_json))
  ignore(cli_sql_bind_text(st, 9, ops_json))
  ignore(cli_sql_bind_text(st, 10, read_set_json))
  ignore(cli_sql_bind_text(st, 11, canonical_json(cand_json)))
  ignore(cli_sql_bind_opt_int64(st, 12, cancelled_at_opt))
  ignore(cli_sql_bind_opt_text(st, 13, cancel_reason_opt))
  match cli_sql_step_done(db, st) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  if c_sql_changes(db) == 0 {
    return fail_tx("candidate_cancelled:\{cand_id}")
  }
  match cli_sql_exec_retry(db, "COMMIT;") {
    Ok(_) => Ok(())
    Err(e) => fail_tx(e)
  }
}

///|
/// Idempotently record landed metadata on an already-landed candidate without
/// ever resurrecting a `'cancelled'` row.
fn sqlite_update_committed_candidate_metadata(
  repo : String,
  cand_id_arg : String,
  cand_json : Json,
) -> Result[Unit, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "UPDATE candidate_overlays SET status = 'committed', candidate_json = ?1 WHERE candidate_id = ?2 AND status IN ('active', 'committed')",
  )
  if st < 0 {
    return Err("prepare update committed candidate: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, canonical_json(cand_json)))
  ignore(cli_sql_bind_text(st, 2, cand_id_arg))
  cli_sql_step_done(db, st)
}

///|
/// Acquire a serialized SQLite `BEGIN IMMEDIATE` write lock and recheck candidate
/// cancellation IMMEDIATELY BEFORE `git update-ref` (P1 #1).
/// Caller MUST pair every `Ok(db)` with `sqlite_finish_commit_ref_critical_section`.
fn sqlite_begin_commit_ref_critical_section(
  repo : String,
  cand_id_arg : String,
) -> Result[Int, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => {
      ignore(c_sql_close(db))
      return Err(e)
    }
  }
  let st = cli_sql_prepare_raw(
    db,
    "SELECT status FROM candidate_overlays WHERE candidate_id = ?1",
  )
  if st < 0 {
    let err = "prepare candidate status failed: " + cli_sql_errmsg(db)
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    ignore(c_sql_close(db))
    return Err(err)
  }
  ignore(cli_sql_bind_text(st, 1, cand_id_arg))
  let step_rc = c_sql_step(st)
  if step_rc != 100 {
    let err = if step_rc == 101 {
      "candidate_not_found:" + cand_id_arg
    } else {
      "query candidate status failed: " + cli_sql_errmsg(db)
    }
    ignore(c_sql_finalize(st))
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    ignore(c_sql_close(db))
    return Err(err)
  }
  let cur_status = cli_sql_col_text(st, 0)
  ignore(c_sql_finalize(st))
  if cur_status == "cancelled" ||
    cur_status == "abandoned" ||
    cur_status == "expired" {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    ignore(c_sql_close(db))
    return Err("candidate_cancelled")
  }
  Ok(db)
}

///|
/// Release the serialized commit critical section opened by
/// `sqlite_begin_commit_ref_critical_section`, atomically marking `'committed'`
/// if and only if the Git ref update succeeded.
fn sqlite_finish_commit_ref_critical_section(
  db : Int,
  cand_id_arg : String,
  committed : Bool,
) -> Unit {
  if committed {
    let st = cli_sql_prepare_raw(
      db,
      "UPDATE candidate_overlays SET status = 'committed' WHERE candidate_id = ?1 AND status NOT IN ('cancelled', 'committed')",
    )
    if st >= 0 {
      ignore(cli_sql_bind_text(st, 1, cand_id_arg))
      ignore(cli_sql_step_done(db, st))
    }
    match cli_sql_exec_retry(db, "COMMIT;") {
      Ok(_) => ()
      Err(_) => ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    }
  } else {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
  }
  ignore(c_sql_close(db))
}

///|
pub fn sqlite_load_candidate(
  repo : String,
  cand_id_arg : String,
) -> Result[Json, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "SELECT status, candidate_json, cancelled_at_unix_s, cancel_reason FROM candidate_overlays WHERE candidate_id = ?1",
  )
  if st < 0 {
    return Err("prepare load candidate: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, cand_id_arg))
  if c_sql_step(st) != 100 {
    ignore(c_sql_finalize(st))
    return Err("Candidate not found: \{cand_id_arg}")
  }
  let db_status = cli_sql_col_text(st, 0)
  let raw_json = cli_sql_col_opt_text(st, 1).unwrap_or("{}")
  let cancelled_at = cli_sql_col_opt_int64(st, 2)
  let cancel_reason = cli_sql_col_opt_text(st, 3)
  ignore(c_sql_finalize(st))

  let parsed = match parse_json_str(raw_json) {
    Ok(j) => j
    Err(e) => return Err("Corrupt candidate JSON in SQLite for \{cand_id_arg}: \{e}")
  }
  let m : Map[String, Json] = Map([])
  match parsed {
    Object(om) => om.each((k, v) => m[k] = v)
    _ => ()
  }
  if db_status == "cancelled" || db_status == "committed" || db_status == "abandoned" || db_status == "expired" {
    m["status"] = jstr(db_status)
  }
  match cancelled_at {
    Some(ts) => m["cancelled_at_unix_s"] = jint64(ts)
    None => ()
  }
  match cancel_reason {
    Some(r) => m["cancel_reason"] = jstr(r)
    None => ()
  }
  Ok(Json::object(m))
}

///|
/// Gap 73: Atomically cancel a candidate inside `candidate_overlays` in `.agentic/fact_store/index.sqlite`.
/// Refuses already-`'committed'` candidates. Returns `(updated_candidate_json, prev_status)`.
pub fn sqlite_cancel_candidate(
  repo : String,
  cand_id_arg : String,
  reason_opt : String?,
) -> Result[(Json, String), String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  match cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let fail_tx = fn(msg : String) -> Result[(Json, String), String] {
    ignore(cli_sql_exec_raw(db, "ROLLBACK;"))
    Err(msg)
  }
  let st_sel = cli_sql_prepare_raw(
    db,
    "SELECT status, candidate_json, cancelled_at_unix_s, cancel_reason FROM candidate_overlays WHERE candidate_id = ?1",
  )
  if st_sel < 0 {
    return fail_tx("prepare select candidate: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st_sel, 1, cand_id_arg))
  if c_sql_step(st_sel) != 100 {
    ignore(c_sql_finalize(st_sel))
    return fail_tx("Candidate not found: \{cand_id_arg}")
  }
  let cur_status = cli_sql_col_text(st_sel, 0)
  let raw_json = cli_sql_col_opt_text(st_sel, 1).unwrap_or("{}")
  let existing_cancel_ts = cli_sql_col_opt_int64(st_sel, 2)
  let existing_reason = cli_sql_col_opt_text(st_sel, 3)
  ignore(c_sql_finalize(st_sel))

  if cur_status == "committed" {
    return fail_tx("cannot_cancel_committed_candidate:\{cand_id_arg}")
  }
  let ts = match existing_cancel_ts {
    Some(t) if cur_status == "cancelled" => t
    _ => cli_sql_now_unix_s()
  }
  let eff_reason : String? = match reason_opt {
    Some(r) if !r.trim().is_empty() => Some(r.trim().to_owned())
    _ =>
      match existing_reason {
        Some(er) => Some(er)
        None => Some("cancelled_by_cli")
      }
  }
  let m : Map[String, Json] = Map([])
  match parse_json_str(raw_json) {
    Ok(Object(om)) => om.each((k, v) => m[k] = v)
    _ => ()
  }
  m["candidate_id"] = jstr(cand_id_arg)
  m["status"] = jstr("cancelled")
  m["cancelled_at_unix_s"] = jint64(ts)
  match eff_reason {
    Some(r) => m["cancel_reason"] = jstr(r)
    None => ()
  }
  let updated_json = Json::object(m)
  let st_upd = cli_sql_prepare_raw(
    db,
    "UPDATE candidate_overlays SET status = 'cancelled', cancelled_at_unix_s = ?1, cancel_reason = ?2, candidate_json = ?3 WHERE candidate_id = ?4",
  )
  if st_upd < 0 {
    return fail_tx("prepare cancel update: " + cli_sql_errmsg(db))
  }
  ignore(c_sql_bind_int64(st_upd, 1, ts))
  ignore(cli_sql_bind_opt_text(st_upd, 2, eff_reason))
  ignore(cli_sql_bind_text(st_upd, 3, canonical_json(updated_json)))
  ignore(cli_sql_bind_text(st_upd, 4, cand_id_arg))
  match cli_sql_step_done(db, st_upd) {
    Ok(_) => ()
    Err(e) => return fail_tx(e)
  }
  match cli_sql_exec_retry(db, "COMMIT;") {
    Ok(_) => Ok((updated_json, cur_status))
    Err(e) => fail_tx(e)
  }
}

// ============================================================================
// Store 5 (D4): Evidence Records & Append-Only Evidence Events in SQLite
// ============================================================================

///|
fn sqlite_save_evidence(repo : String, ev : Json) -> Result[Unit, String] {
  let ev_id = jget_str_or(ev, "evidence_id", "")
  let subj = jget(ev, "subject").unwrap_or(jobj([]))
  let claim = jget(ev, "claim").unwrap_or(jobj([]))
  let cand_id = ensure_cand_id_col(jget_str_or(subj, "candidate", "cand:unknown"))
  let closure = ensure_closure_col(jget_str_or(subj, "closure_digest", ""))
  let obligation = {
    let o = jget_str_or(claim, "obligation", "")
    if o.is_empty() { "unknown" } else { o }
  }
  let spec_dig = {
    let sd = jget_str_or(claim, "specification_digest", "")
    if sd.contains("sha256:") { sd } else { "spec:sha256:" + sha256_str_hex(obligation) }
  }
  let meth = {
    let m = jget_str_or(ev, "method", "")
    if m.is_empty() { "unknown" } else { m }
  }
  let tc_dig = ensure_tc_digest_col(jget_str_or(ev, "toolchain_digest", ""))
  let result = jget_str_or(ev, "result", "tool-error")
  let receipt_dig = ensure_sha256_71(jget_str_or(ev, "receipt_digest", ""))
  let cache_key_opt : String? = match jget_str(ev, "cache_key") {
    Some(ck) if !ck.is_empty() => Some(ensure_sha256_71(ck))
    _ => None
  }
  let raw_cacheable = jget_bool(ev, "cacheable").unwrap_or(false)
  let cacheable_i : Int64 = if raw_cacheable &&
    result != "timeout" &&
    result != "tool-error" &&
    result != "cancelled" {
    1L
  } else {
    0L
  }
  let att = jget(ev, "attestation").unwrap_or(jobj([]))
  let hmac_kid = jget_str(att, "key_id")
  let hmac_hex = jget_str(att, "signature_hex")

  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))

  // Check if immutable evidence already exists
  let st_chk = cli_sql_prepare_raw(
    db,
    "SELECT record_json FROM evidence_records WHERE evidence_id = ?1",
  )
  if st_chk >= 0 {
    ignore(cli_sql_bind_text(st_chk, 1, ev_id))
    if c_sql_step(st_chk) == 100 {
      let existing_raw = cli_sql_col_text(st_chk, 0)
      ignore(c_sql_finalize(st_chk))
      match parse_json_str(existing_raw) {
        Ok(existing) =>
          if !verify_immutable_evidence_id(existing) {
            return Err("Corrupt immutable evidence record in SQLite: \{ev_id}")
          } else {
            return Ok(())
          }
        Err(e) => return Err(e)
      }
    }
    ignore(c_sql_finalize(st_chk))
  }

  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO evidence_records(evidence_id, candidate_id, closure_digest, obligation, specification_digest, method, toolchain_digest, result, receipt_digest, cache_key, cacheable, superseded, superseded_by, record_json, hmac_key_id, hmac_sha256_hex) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, 0, NULL, ?12, ?13, ?14)",
  )
  if st < 0 {
    return Err("prepare evidence_records: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, ev_id))
  ignore(cli_sql_bind_text(st, 2, cand_id))
  ignore(cli_sql_bind_text(st, 3, closure))
  ignore(cli_sql_bind_text(st, 4, obligation))
  ignore(cli_sql_bind_text(st, 5, spec_dig))
  ignore(cli_sql_bind_text(st, 6, meth))
  ignore(cli_sql_bind_text(st, 7, tc_dig))
  ignore(cli_sql_bind_text(st, 8, result))
  ignore(cli_sql_bind_text(st, 9, receipt_dig))
  ignore(cli_sql_bind_opt_text(st, 10, cache_key_opt))
  ignore(c_sql_bind_int64(st, 11, cacheable_i))
  ignore(cli_sql_bind_text(st, 12, canonical_json(ev)))
  ignore(cli_sql_bind_opt_text(st, 13, hmac_kid))
  ignore(cli_sql_bind_opt_text(st, 14, hmac_hex))
  cli_sql_step_done(db, st)
}

///|
pub fn sqlite_load_evidence(repo : String, ev_id : String) -> Result[Json, String] {
  sqlite_load_evidence_mode(repo, ev_id, false)
}

///|
fn sqlite_load_evidence_mode(
  repo : String,
  ev_id : String,
  read_only : Bool,
) -> Result[Json, String] {
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  // Pin a single SQLite read snapshot across both node and edge WITH RECURSIVE queries.
  match cli_sql_exec_retry(db, "BEGIN DEFERRED;") {
    Ok(_) => ()
    Err(e) => return Err("begin read snapshot failed: \{e}")
  }
  defer ignore(cli_sql_exec_raw(db, "COMMIT;"))
  let st = cli_sql_prepare_raw(
    db,
    "SELECT record_json FROM evidence_records WHERE evidence_id = ?1",
  )
  if st < 0 {
    return Err("prepare load evidence: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, ev_id))
  if c_sql_step(st) != 100 {
    ignore(c_sql_finalize(st))
    return Err("evidence_not_found:\{ev_id}")
  }
  let raw = cli_sql_col_text(st, 0)
  ignore(c_sql_finalize(st))
  parse_json_str(raw)
}

///|
fn sqlite_load_all_evidence(repo : String) -> Array[Json] {
  sqlite_load_all_evidence_mode(repo, false)
}

///|
fn sqlite_load_all_evidence_mode(repo : String, read_only : Bool) -> Array[Json] {
  let out : Array[Json] = []
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(_) => return out
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "SELECT record_json FROM evidence_records ORDER BY evidence_id ASC",
  )
  if st < 0 {
    return out
  }
  for ;; {
    if c_sql_step(st) != 100 {
      break
    }
    match parse_json_str(cli_sql_col_text(st, 0)) {
      Ok(j) => out.push(j)
      Err(_) => ()
    }
  }
  ignore(c_sql_finalize(st))
  out
}

///|
fn sqlite_append_evidence_event(repo : String, payload : Json) -> Unit {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return
  }
  defer ignore(c_sql_close(db))
  let kind = jget_str_or(payload, "event", "event")
  let cand_opt = jget_str(payload, "candidate_id")
  let rev_opt = match jget_str(payload, "revision") {
    Some(r) => Some(r)
    None => jget_str(payload, "superseded_by")
  }
  let ev_ids = jget_str_arr(payload, "evidence_ids")
  let first_ev : String? = if ev_ids.is_empty() { None } else { Some(ev_ids[0]) }
  let ts = cli_sql_now_unix_s()
  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO evidence_events(candidate_id, revision, evidence_id, event_kind, payload_json, created_at_unix_s) VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
  )
  if st >= 0 {
    ignore(cli_sql_bind_opt_text(st, 1, cand_opt))
    ignore(cli_sql_bind_opt_text(st, 2, rev_opt))
    ignore(cli_sql_bind_opt_text(st, 3, first_ev))
    ignore(cli_sql_bind_text(st, 4, kind))
    ignore(cli_sql_bind_text(st, 5, canonical_json(payload)))
    ignore(c_sql_bind_int64(st, 6, ts))
    ignore(cli_sql_step_done(db, st))
  }
  // If superseded event, also mark `evidence_records.superseded = 1` (trigger-safe: result unchanged!)
  if kind == "superseded" {
    let by_rev = jget_str_or(payload, "superseded_by", "")
    for eid in ev_ids {
      let st_u = cli_sql_prepare_raw(
        db,
        "UPDATE evidence_records SET superseded = 1, superseded_by = ?1 WHERE evidence_id = ?2",
      )
      if st_u >= 0 {
        ignore(cli_sql_bind_text(st_u, 1, by_rev))
        ignore(cli_sql_bind_text(st_u, 2, eid))
        ignore(cli_sql_step_done(db, st_u))
      }
    }
  }
}

///|
fn sqlite_list_evidence_events(repo : String) -> Array[Json] {
  sqlite_list_evidence_events_mode(repo, false)
}

///|
fn sqlite_list_evidence_events_mode(
  repo : String,
  read_only : Bool,
) -> Array[Json] {
  let out : Array[Json] = []
  let db = match cli_sql_open_for_mode(repo, read_only) {
    Ok(d) => d
    Err(_) => return out
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "SELECT payload_json FROM evidence_events ORDER BY event_id ASC",
  )
  if st < 0 {
    return out
  }
  for ;; {
    if c_sql_step(st) != 100 {
      break
    }
    match parse_json_str(cli_sql_col_text(st, 0)) {
      Ok(j) => out.push(j)
      Err(_) => ()
    }
  }
  ignore(c_sql_finalize(st))
  out
}

///|
/// Whitebox helper: update `record_json` on an existing `evidence_records` row
/// without changing `result` (used for MAC tampering rejection tests while keeping SQLite triggers active).
pub fn sqlite_update_evidence_record_json_for_test(
  repo : String,
  ev_id : String,
  new_ev : Json,
) -> Result[Unit, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "UPDATE evidence_records SET record_json = ?1 WHERE evidence_id = ?2",
  )
  if st < 0 {
    return Err("prepare test evidence update: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, canonical_json(new_ev)))
  ignore(cli_sql_bind_text(st, 2, ev_id))
  cli_sql_step_done(db, st)
}

// ============================================================================
// Store 6 (D3): Evidence Cache in SQLite
// ============================================================================

///|
fn sqlite_put_evidence_cache(
  repo : String,
  cache_key : String,
  closure_digest : String?,
  verdict : String,
  payload : Json,
) -> Result[Unit, String] {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  defer ignore(c_sql_close(db))
  let ts = cli_sql_now_unix_s()
  let st = cli_sql_prepare_raw(
    db,
    "INSERT INTO evidence_cache(cache_key, closure_digest, verdict, payload_json, updated_at_unix_s) VALUES (?1, ?2, ?3, ?4, ?5) ON CONFLICT(cache_key) DO UPDATE SET closure_digest = excluded.closure_digest, verdict = excluded.verdict, payload_json = excluded.payload_json, updated_at_unix_s = excluded.updated_at_unix_s",
  )
  if st < 0 {
    return Err("prepare evidence_cache: " + cli_sql_errmsg(db))
  }
  ignore(cli_sql_bind_text(st, 1, cache_key))
  ignore(cli_sql_bind_opt_text(st, 2, closure_digest))
  ignore(cli_sql_bind_text(st, 3, verdict))
  ignore(cli_sql_bind_text(st, 4, canonical_json(payload)))
  ignore(c_sql_bind_int64(st, 5, ts))
  cli_sql_step_done(db, st)
}

///|
fn sqlite_get_evidence_cache(repo : String, cache_key : String) -> Json? {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return None
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "SELECT payload_json FROM evidence_cache WHERE cache_key = ?1",
  )
  if st < 0 {
    return None
  }
  ignore(cli_sql_bind_text(st, 1, cache_key))
  if c_sql_step(st) != 100 {
    ignore(c_sql_finalize(st))
    return None
  }
  let raw = cli_sql_col_text(st, 0)
  ignore(c_sql_finalize(st))
  match parse_json_str(raw) {
    Ok(j) => Some(j)
    Err(_) => None
  }
}

///|
fn sqlite_delete_evidence_cache(repo : String, cache_key : String) -> Unit {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(
    db,
    "DELETE FROM evidence_cache WHERE cache_key = ?1",
  )
  if st >= 0 {
    ignore(cli_sql_bind_text(st, 1, cache_key))
    ignore(cli_sql_step_done(db, st))
  }
}

///|
fn sqlite_next_cache_sample_hit_index(repo : String) -> Int {
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return 0
  }
  defer ignore(c_sql_close(db))
  if cli_sql_exec_retry(db, "BEGIN IMMEDIATE;") is Err(_) {
    return 0
  }
  let cur = match cli_sql_get_meta(db, "evidence_cache_sample_hit_index") {
    Some(s) => {
      let mut acc = 0
      for i = 0; i < s.length(); i = i + 1 {
        let c = s[i].to_int()
        if c >= 48 && c <= 57 {
          acc = acc * 10 + (c - 48)
        }
      }
      acc
    }
    None => 0
  }
  ignore(cli_sql_set_meta(db, "evidence_cache_sample_hit_index", (cur + 1).to_string()))
  ignore(cli_sql_exec_retry(db, "COMMIT;"))
  cur
}

///|
/// Helper for whitebox / self-test verification of exact SQLite table row counts.
pub fn sqlite_table_row_count(repo : String, table : String) -> Int {
  let safe = match table {
    "shards"
    | "manifests"
    | "revision_index"
    | "manifest_shards"
    | "entities"
    | "edges"
    | "ogs_graph_nodes"
    | "ogs_graph_edges"
    | "op_log"
    | "logical_id_counters"
    | "logical_id_entries"
    | "logical_id_renames"
    | "candidate_overlays"
    | "evidence_records"
    | "evidence_events"
    | "evidence_cache" => table
    _ => return -1
  }
  let db = match cli_sql_open_initialized(repo) {
    Ok(d) => d
    Err(_) => return -1
  }
  defer ignore(c_sql_close(db))
  let st = cli_sql_prepare_raw(db, "SELECT COUNT(*) FROM " + safe)
  if st < 0 {
    return -1
  }
  let cnt = if c_sql_step(st) == 100 {
    c_sql_col_int64(st, 0).to_int()
  } else {
    -1
  }
  ignore(c_sql_finalize(st))
  cnt
}
