-- Authoritative SQLite DDL for MoonBit Agentic Platform Fact Store & Object Store Index
-- Fact Schema: moonbit-source-facts/1
-- Graph Manifest Schema: moonbit-graph-manifest/1
-- Evidence Schema: moonbit-evidence/1
--
-- Enforces at the database layer:
--   1. Exact 13 entity types (no ad-hoc entity classes).
--   2. Exact 12 relationship types (explicitly forbids unqualified PROVES / proves edges).
--   3. Exact 8 distinct provenance classes that are NEVER merged into a single confidence score.
--   4. Strictly single-revision edges (from_revision = revision AND to_revision = revision,
--      backed by composite foreign keys and BEFORE INSERT / BEFORE UPDATE triggers).
--   5. Exact 10-value evidence status vocabulary with NO status upgrades (trigger-enforced).
--   6. Content-addressed manifest index: (revision, toolchain_digest) -> manifest_digest.
--   7. Structural sharing across package shards and TTL-expiring candidate overlays.

PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;

CREATE TABLE IF NOT EXISTS schema_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

INSERT OR IGNORE INTO schema_meta(key, value) VALUES
    ('fact_schema', 'moonbit-source-facts/1'),
    ('manifest_schema', 'moonbit-graph-manifest/1'),
    ('evidence_schema', 'moonbit-evidence/1'),
    ('context_pack_schema', 'moonbit-context-pack/1'),
    ('graph_adapter_schema', 'selune-sqlite-graph-adapter/1'),
    ('storage_prereqs_schema', 'selune-sqlite-d1-d5/1'),
    ('ddl_version', '1');

-- Content-addressed shard blobs stored on disk at shards/<sha256>.json
CREATE TABLE IF NOT EXISTS shards (
    shard_digest TEXT PRIMARY KEY CHECK (shard_digest GLOB 'sha256:*' AND length(shard_digest) = 71),
    package TEXT NOT NULL CHECK (length(package) > 0),
    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),
    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),
    fact_schema TEXT NOT NULL CHECK (fact_schema = 'moonbit-source-facts/1'),
    shard_key_digest TEXT NOT NULL CHECK (shard_key_digest GLOB 'sha256:*' AND length(shard_key_digest) = 71),
    blob_path TEXT NOT NULL CHECK (length(blob_path) > 0),
    byte_size INTEGER NOT NULL CHECK (byte_size >= 0),
    entity_count INTEGER NOT NULL CHECK (entity_count >= 0),
    edge_count INTEGER NOT NULL CHECK (edge_count >= 0),
    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)
);

CREATE INDEX IF NOT EXISTS idx_shards_pkg_tc
    ON shards(package, toolchain_digest, shard_key_digest);

-- Content-addressed accepted manifests stored on disk at manifests/<sha256>.json
CREATE TABLE IF NOT EXISTS manifests (
    manifest_digest TEXT PRIMARY KEY CHECK (manifest_digest GLOB 'man:sha256:*' AND length(manifest_digest) = 75),
    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),
    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),
    fact_schema TEXT NOT NULL CHECK (fact_schema = 'moonbit-source-facts/1'),
    knowledge_layer_digest TEXT CHECK (knowledge_layer_digest IS NULL OR (knowledge_layer_digest GLOB 'sha256:*' AND length(knowledge_layer_digest) = 71)),
    parent_revision TEXT CHECK (parent_revision IS NULL OR parent_revision GLOB 'rev:*'),
    signature_alg TEXT CHECK (signature_alg IS NULL OR signature_alg IN ('hmac-sha256', 'ed25519')),
    signature_key_id TEXT,
    signature_hex TEXT,
    blob_path TEXT NOT NULL CHECK (length(blob_path) > 0),
    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0),
    UNIQUE (revision, toolchain_digest)
);

-- Fast index table mapping (revision, toolchain_digest) -> manifest_digest (Sec 11)
CREATE TABLE IF NOT EXISTS revision_index (
    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),
    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),
    manifest_digest TEXT NOT NULL REFERENCES manifests(manifest_digest) ON DELETE RESTRICT,
    accepted INTEGER NOT NULL DEFAULT 1 CHECK (accepted IN (0, 1)),
    PRIMARY KEY (revision, toolchain_digest)
);

-- Many-to-many manifest -> package shard reference table (enables structural sharing & GC!)
CREATE TABLE IF NOT EXISTS manifest_shards (
    manifest_digest TEXT NOT NULL REFERENCES manifests(manifest_digest) ON DELETE CASCADE,
    package TEXT NOT NULL CHECK (length(package) > 0),
    shard_digest TEXT NOT NULL REFERENCES shards(shard_digest) ON DELETE RESTRICT,
    PRIMARY KEY (manifest_digest, package)
);

CREATE INDEX IF NOT EXISTS idx_manifest_shards_shard
    ON manifest_shards(shard_digest);

-- Ephemeral candidate overlays: base manifest (optional for pre-manifest CLI proposals) + local package shard overrides,
-- plan/ops/read-set/candidate payload, expiry, and cancel state (D3)
CREATE TABLE IF NOT EXISTS candidate_overlays (
    candidate_id TEXT PRIMARY KEY CHECK (candidate_id GLOB 'cand:*'),
    base_manifest_digest TEXT REFERENCES manifests(manifest_digest) ON DELETE RESTRICT,
    base_revision TEXT NOT NULL CHECK (base_revision GLOB 'rev:*'),
    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'committed', 'abandoned', 'expired', 'cancelled')),
    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0),
    expires_at_unix_s INTEGER NOT NULL CHECK (expires_at_unix_s >= created_at_unix_s),
    plan_json TEXT,
    ops_json TEXT,
    read_set_json TEXT,
    candidate_json TEXT,
    cancelled_at_unix_s INTEGER CHECK (cancelled_at_unix_s IS NULL OR cancelled_at_unix_s >= 0),
    cancel_reason TEXT
);

CREATE TABLE IF NOT EXISTS candidate_overlay_shards (
    candidate_id TEXT NOT NULL REFERENCES candidate_overlays(candidate_id) ON DELETE CASCADE,
    package TEXT NOT NULL CHECK (length(package) > 0),
    shard_digest TEXT NOT NULL REFERENCES shards(shard_digest) ON DELETE RESTRICT,
    PRIMARY KEY (candidate_id, package)
);

-- Revision-scoped entities (exact 13 entity types, exact 8 non-merged provenance classes)
CREATE TABLE IF NOT EXISTS entities (
    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),
    entity_id TEXT NOT NULL CHECK (length(entity_id) > 0),
    entity_type TEXT NOT NULL CHECK (entity_type IN (
        'Repository',
        'Snapshot',
        'LogicalDefinition',
        'DefinitionVersion',
        'Service',
        'Specification',
        'ProofObligation',
        'Evidence',
        'EditCandidate',
        'ContextPack',
        'ForeignSymbol',
        'BuildArtifact',
        'Document'
    )),
    package TEXT NOT NULL DEFAULT '*',
    provenance TEXT NOT NULL CHECK (provenance IN (
        'compiler_resolved',
        'parser_extracted',
        'build_metadata',
        'ffi_manifest',
        'runtime_observed',
        'formal_evidence',
        'human_asserted',
        'llm_inferred'
    )),
    logical_id TEXT,
    interface_digest TEXT CHECK (interface_digest IS NULL OR interface_digest GLOB 'if:sha256:*'),
    body_digest TEXT CHECK (body_digest IS NULL OR body_digest GLOB 'body:sha256:*'),
    closure_digest TEXT CHECK (closure_digest IS NULL OR closure_digest GLOB 'cl:sha256:*'),
    provenance_meta_json TEXT,
    properties_json TEXT NOT NULL,
    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,
    PRIMARY KEY (revision, entity_id, provenance)
);

CREATE INDEX IF NOT EXISTS idx_entities_rev_id ON entities(revision, entity_id);
CREATE INDEX IF NOT EXISTS idx_entities_type ON entities(revision, entity_type);
CREATE INDEX IF NOT EXISTS idx_entities_logical ON entities(revision, logical_id);
CREATE INDEX IF NOT EXISTS idx_entities_pkg ON entities(revision, package);
CREATE INDEX IF NOT EXISTS idx_entities_if_body ON entities(revision, interface_digest, body_digest);
CREATE INDEX IF NOT EXISTS idx_entities_provenance ON entities(revision, provenance);

-- Revision-scoped edges:
--   * Strictly single-revision: from_revision = revision AND to_revision = revision
--   * BEFORE INSERT / BEFORE UPDATE triggers guarantee both endpoints exist in the SAME revision
--     (and AFTER DELETE on entities cascades removal when the last provenance row for an entity disappears)
--   * Exact 12 relationship types (NO unqualified PROVES / proves edge)
--   * Provenance is part of the uniqueness key on BOTH entities and edges so distinct provenance classes are NEVER merged or dropped
CREATE TABLE IF NOT EXISTS edges (
    revision TEXT NOT NULL CHECK (revision GLOB 'rev:*'),
    edge_id TEXT NOT NULL CHECK (length(edge_id) > 0),
    rel_type TEXT NOT NULL CHECK (rel_type IN (
        'CONTAINS',
        'VERSION_OF',
        'DEPENDS_ON',
        'CALLS',
        'REQUIRES_SERVICE',
        'SPECIFIED_BY',
        'CREATES_OBLIGATION',
        'CHECKED_BY',
        'DERIVED_FROM',
        'CONTEXT_FOR',
        'BINDS_FOREIGN_SYMBOL',
        'DESCRIBES'
    )),
    from_revision TEXT NOT NULL CHECK (from_revision = revision),
    from_id TEXT NOT NULL CHECK (length(from_id) > 0),
    to_revision TEXT NOT NULL CHECK (to_revision = revision),
    to_id TEXT NOT NULL CHECK (length(to_id) > 0),
    provenance TEXT NOT NULL CHECK (provenance IN (
        'compiler_resolved',
        'parser_extracted',
        'build_metadata',
        'ffi_manifest',
        'runtime_observed',
        'formal_evidence',
        'human_asserted',
        'llm_inferred'
    )),
    provenance_meta_json TEXT,
    properties_json TEXT NOT NULL DEFAULT '{}',
    shard_digest TEXT REFERENCES shards(shard_digest) ON DELETE SET NULL,
    PRIMARY KEY (revision, edge_id),
    UNIQUE (revision, rel_type, from_id, to_id, provenance)
);

CREATE INDEX IF NOT EXISTS idx_edges_from ON edges(revision, from_id, rel_type);
CREATE INDEX IF NOT EXISTS idx_edges_to ON edges(revision, to_id, rel_type);
CREATE INDEX IF NOT EXISTS idx_edges_rel_prov ON edges(revision, rel_type, provenance);

-- Scoped evidence records table (Sec 8 & Sec 18: immutable verdicts, superseded never deleted, no status upgrades)
CREATE TABLE IF NOT EXISTS evidence_records (
    evidence_id TEXT PRIMARY KEY CHECK (evidence_id GLOB 'ev:sha256:*' AND length(evidence_id) = 74),
    candidate_id TEXT NOT NULL CHECK (candidate_id GLOB 'cand:*'),
    closure_digest TEXT NOT NULL CHECK (closure_digest GLOB 'cl:sha256:*' AND length(closure_digest) = 74),
    obligation TEXT NOT NULL CHECK (length(obligation) > 0),
    specification_digest TEXT NOT NULL CHECK (specification_digest GLOB '*sha256:*'),
    method TEXT NOT NULL CHECK (length(method) > 0),
    toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74),
    result TEXT NOT NULL CHECK (result IN (
        'proved',
        'passed',
        'failed',
        'disproved',
        'counterexample',
        'timeout',
        'unknown',
        'unsupported',
        'cancelled',
        'tool-error'
    )),
    receipt_digest TEXT NOT NULL CHECK (receipt_digest GLOB 'sha256:*' AND length(receipt_digest) = 71),
    cache_key TEXT CHECK (cache_key IS NULL OR (cache_key GLOB 'sha256:*' AND length(cache_key) = 71)),
    cacheable INTEGER NOT NULL DEFAULT 1 CHECK (
        cacheable IN (0, 1) AND
        NOT (result IN ('timeout', 'tool-error', 'cancelled') AND cacheable = 1)
    ),
    superseded INTEGER NOT NULL DEFAULT 0 CHECK (superseded IN (0, 1)),
    superseded_by TEXT,
    record_json TEXT NOT NULL,
    hmac_key_id TEXT,
    hmac_sha256_hex TEXT
);

CREATE INDEX IF NOT EXISTS idx_evidence_subject ON evidence_records(candidate_id, closure_digest);
CREATE INDEX IF NOT EXISTS idx_evidence_cache ON evidence_records(cache_key, cacheable, superseded);

-- Triggers providing explicit diagnostic aborts and immutability enforcement

CREATE TRIGGER IF NOT EXISTS trg_edges_no_cross_revision_insert
BEFORE INSERT ON edges
BEGIN
    SELECT CASE
        WHEN NEW.from_revision != NEW.revision OR NEW.to_revision != NEW.revision
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: cross-revision edge rejected')
    END;
    SELECT CASE
        WHEN NOT EXISTS (
            SELECT 1 FROM entities
            WHERE revision = NEW.from_revision AND entity_id = NEW.from_id
        )
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge from_id missing in same revision')
    END;
    SELECT CASE
        WHEN NOT EXISTS (
            SELECT 1 FROM entities
            WHERE revision = NEW.to_revision AND entity_id = NEW.to_id
        )
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge to_id missing in same revision')
    END;
    SELECT CASE
        WHEN lower(NEW.rel_type) IN ('proves', 'verifies')
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: unqualified proves edge forbidden')
    END;
    SELECT CASE
        WHEN NEW.properties_json LIKE '%"confidence"%'
          OR NEW.properties_json LIKE '%"merged_confidence"%'
          OR NEW.properties_json LIKE '%"combined_score"%'
          OR NEW.properties_json LIKE '%"merged_provenance"%'
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: merged provenance confidence score forbidden')
    END;
END;

CREATE TRIGGER IF NOT EXISTS trg_edges_no_cross_revision_update
BEFORE UPDATE ON edges
BEGIN
    SELECT CASE
        WHEN NEW.from_revision != NEW.revision OR NEW.to_revision != NEW.revision
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: cross-revision edge update rejected')
    END;
    SELECT CASE
        WHEN NOT EXISTS (
            SELECT 1 FROM entities
            WHERE revision = NEW.from_revision AND entity_id = NEW.from_id
        )
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge from_id missing in same revision')
    END;
    SELECT CASE
        WHEN NOT EXISTS (
            SELECT 1 FROM entities
            WHERE revision = NEW.to_revision AND entity_id = NEW.to_id
        )
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: edge to_id missing in same revision')
    END;
    SELECT CASE
        WHEN NEW.provenance != OLD.provenance
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: provenance class mutation/merging rejected')
    END;
END;

CREATE TRIGGER IF NOT EXISTS trg_entities_no_provenance_merge_update
BEFORE UPDATE ON entities
BEGIN
    SELECT CASE
        WHEN NEW.provenance != OLD.provenance
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: entity provenance class mutation/merging rejected')
    END;
END;

CREATE TRIGGER IF NOT EXISTS trg_entities_cascade_delete_edges
AFTER DELETE ON entities
BEGIN
    DELETE FROM edges
    WHERE (from_revision = OLD.revision AND from_id = OLD.entity_id
           AND NOT EXISTS (SELECT 1 FROM entities WHERE revision = OLD.revision AND entity_id = OLD.entity_id))
       OR (to_revision = OLD.revision AND to_id = OLD.entity_id
           AND NOT EXISTS (SELECT 1 FROM entities WHERE revision = OLD.revision AND entity_id = OLD.entity_id));
END;

CREATE TRIGGER IF NOT EXISTS trg_evidence_no_status_upgrade
BEFORE UPDATE ON evidence_records
BEGIN
    SELECT CASE
        WHEN NEW.result != OLD.result
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: evidence status is immutable and cannot be upgraded')
    END;
    SELECT CASE
        WHEN OLD.superseded = 1 AND NEW.superseded = 0
        THEN RAISE(ABORT, 'INVARIANT VIOLATION: superseded evidence cannot be un-superseded')
    END;
END;

CREATE TRIGGER IF NOT EXISTS trg_evidence_no_delete
BEFORE DELETE ON evidence_records
BEGIN
    SELECT RAISE(ABORT, 'INVARIANT VIOLATION: evidence records are never deleted; mark superseded instead');
END;

-- ============================================================================
-- SQLite Graph Adapter Tables (Neo4j OGS 1.1.0 Ontology + Graphify Knowledge Graph)
-- Zero external Neo4j server dependency: stores OGS 1.1.0 ontology metadata,
-- revision-scoped OGS graph projections, and snapshot-scoped Graphify knowledge
-- graphs with strict provenance separation and no unqualified PROVES edges.
-- ============================================================================

CREATE TABLE IF NOT EXISTS ogs_ontology_meta (
    ontology_id TEXT PRIMARY KEY,
    schema_uri TEXT NOT NULL,
    version TEXT NOT NULL,
    ogs_json TEXT NOT NULL,
    ogs_digest TEXT NOT NULL,
    updated_at_unix_s INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS ogs_graph_nodes (
    revision TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    label TEXT NOT NULL,
    provenance TEXT NOT NULL,
    props_json TEXT NOT NULL,
    PRIMARY KEY (revision, entity_id, label)
);

CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_label
    ON ogs_graph_nodes(revision, label);
CREATE INDEX IF NOT EXISTS idx_ogs_graph_nodes_rev_entity
    ON ogs_graph_nodes(revision, entity_id);

CREATE TABLE IF NOT EXISTS ogs_graph_edges (
    revision TEXT NOT NULL,
    from_id TEXT NOT NULL,
    rel_type TEXT NOT NULL CHECK (rel_type != 'PROVES' AND rel_type != 'proves' AND lower(rel_type) != 'proves'),
    to_id TEXT NOT NULL,
    provenance TEXT NOT NULL,
    props_json TEXT NOT NULL,
    PRIMARY KEY (revision, from_id, rel_type, to_id, provenance)
);

CREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_from
    ON ogs_graph_edges(revision, from_id, rel_type);
CREATE INDEX IF NOT EXISTS idx_ogs_graph_edges_to
    ON ogs_graph_edges(revision, to_id, rel_type);

CREATE TABLE IF NOT EXISTS knowledge_graph_snapshots (
    snapshot_id TEXT PRIMARY KEY,
    revision TEXT NOT NULL,
    manifest_digest TEXT NOT NULL,
    knowledge_digest TEXT NOT NULL,
    created_at_unix_s INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS knowledge_graph_nodes (
    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,
    node_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    title TEXT NOT NULL,
    provenance TEXT NOT NULL,
    body_json TEXT NOT NULL,
    PRIMARY KEY (snapshot_id, node_id)
);

CREATE TABLE IF NOT EXISTS knowledge_graph_edges (
    snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE,
    src_id TEXT NOT NULL,
    rel TEXT NOT NULL CHECK (rel != 'PROVES' AND rel != 'proves' AND lower(rel) != 'proves'),
    dst_id TEXT NOT NULL,
    provenance TEXT NOT NULL,
    props_json TEXT NOT NULL,
    PRIMARY KEY (snapshot_id, src_id, rel, dst_id, provenance)
);

CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_src
    ON knowledge_graph_edges(snapshot_id, src_id, rel);
CREATE INDEX IF NOT EXISTS idx_knowledge_graph_edges_dst
    ON knowledge_graph_edges(snapshot_id, dst_id, rel);

-- ============================================================================
-- SQLite Storage Prerequisites (D1-D4):
--   D1: Append-only op_log for landed edits & replay
--   D2: Logical ID registry counters, entries, and landed rename map
--   D3: Evidence cache table (paired with candidate_overlays plan/read_set/cancel)
--   D4: Append-only evidence_events stream (paired with evidence_records HMAC columns)
-- ============================================================================

-- D1: Append-only operation log
CREATE TABLE IF NOT EXISTS op_log (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    commit_rev TEXT NOT NULL,
    candidate_id TEXT,
    op_index INTEGER NOT NULL DEFAULT 0,
    op_kind TEXT NOT NULL,
    op_json TEXT NOT NULL,
    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)
);

CREATE INDEX IF NOT EXISTS idx_op_log_rev
    ON op_log(commit_rev, seq);

CREATE TRIGGER IF NOT EXISTS trg_op_log_no_update
BEFORE UPDATE ON op_log
BEGIN
    SELECT RAISE(ABORT, 'op_log is append-only: UPDATE forbidden');
END;

CREATE TRIGGER IF NOT EXISTS trg_op_log_no_delete
BEFORE DELETE ON op_log
BEGIN
    SELECT RAISE(ABORT, 'op_log is append-only: DELETE forbidden');
END;

-- D2: Logical ID registry counters, entries, and landed rename map
CREATE TABLE IF NOT EXISTS logical_id_counters (
    scope_key TEXT PRIMARY KEY,
    next_seq INTEGER NOT NULL CHECK (next_seq >= 1)
);

CREATE TABLE IF NOT EXISTS logical_id_entries (
    logical_id TEXT PRIMARY KEY,
    package TEXT NOT NULL,
    kind TEXT NOT NULL,
    current_name TEXT NOT NULL,
    symbol_key TEXT NOT NULL,
    body_digest TEXT,
    interface_digest TEXT,
    updated_rev TEXT
);

CREATE INDEX IF NOT EXISTS idx_logical_id_entries_pkg_sym
    ON logical_id_entries(package, symbol_key);

CREATE TABLE IF NOT EXISTS logical_id_renames (
    commit_rev TEXT NOT NULL,
    op_index INTEGER NOT NULL,
    logical_id TEXT NOT NULL,
    package TEXT NOT NULL,
    old_name TEXT NOT NULL,
    new_name TEXT NOT NULL,
    created_at_unix_s INTEGER NOT NULL DEFAULT 0 CHECK (created_at_unix_s >= 0),
    PRIMARY KEY (commit_rev, op_index)
);

CREATE INDEX IF NOT EXISTS idx_logical_id_renames_lid_rev
    ON logical_id_renames(logical_id, commit_rev);

-- D3: Evidence cache table
CREATE TABLE IF NOT EXISTS evidence_cache (
    cache_key TEXT PRIMARY KEY,
    closure_digest TEXT,
    verdict TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    updated_at_unix_s INTEGER NOT NULL CHECK (updated_at_unix_s >= 0)
);

CREATE INDEX IF NOT EXISTS idx_evidence_cache_closure
    ON evidence_cache(closure_digest);

-- D4: Append-only evidence lifecycle event stream
CREATE TABLE IF NOT EXISTS evidence_events (
    event_id INTEGER PRIMARY KEY AUTOINCREMENT,
    candidate_id TEXT,
    revision TEXT,
    evidence_id TEXT,
    event_kind TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0)
);

CREATE INDEX IF NOT EXISTS idx_evidence_events_cand
    ON evidence_events(candidate_id, event_id);
CREATE INDEX IF NOT EXISTS idx_evidence_events_ev
    ON evidence_events(evidence_id, event_id);

CREATE TRIGGER IF NOT EXISTS trg_evidence_events_no_update
BEFORE UPDATE ON evidence_events
BEGIN
    SELECT RAISE(ABORT, 'evidence_events is append-only: UPDATE forbidden');
END;

CREATE TRIGGER IF NOT EXISTS trg_evidence_events_no_delete
BEFORE DELETE ON evidence_events
BEGIN
    SELECT RAISE(ABORT, 'evidence_events is append-only: DELETE forbidden');
END;
