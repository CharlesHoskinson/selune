// Selune SQLite Primary Storage & OGS 1.1.0 + Graphify Graph Adapter Model (Quint 0.35.0).
//
// Faithfully models `schemas/fact_store.sql`, storage design gaps D1-D5, and
// `libs/facts/cmd/graph_adapter.mbt`:
//   - D1: Append-only `op_log` (length monotonic, committed prefix immutable, sequential seq).
//   - D2: Append-only `rename_map` storing landed logical-ID renames in SQLite.
//   - D3: Candidate lifecycle (`active -> committed | cancelled | abandoned | expired`)
//         carrying plan & read-set flags, with zero resurrection of terminal candidates.
//   - D4: Append-only HMAC-authenticated `evidence_events` stream with strict
//         non-cacheability of `timeout`, `tool-error`, and `cancelled` verdicts.
//   - D5: Atomic `publish_manifest` writing revision manifest + entities/edges +
//         auto-materializing `ogs_graph_nodes` and `ogs_graph_edges` in one transaction.
//   - Ontology & Provenance discipline: unqualified `PROVES`/`VERIFIES` NEVER enters
//         `edges`, `ogs_graph_edges`, or `knowledge_graph_edges`; Graphify `knowledge_graph_*`
//         NEVER merges into authoritative `compiler_resolved` entities/edges; stale KG
//         snapshots degrade fail-open to authoritative compiler facts when `manifest_digest`
//         advances.
module sqlite_graph_adapter {
  // ---- constants (exact vocabularies from schemas/fact_store.sql) --------
  pure val ENTITY_IDS = Set("def:auth/login", "def:auth/verify", "spec:auth", "ob:auth_safe")
  pure val KG_NODE_IDS = Set("concept:auth_flow", "concept:token_guard")
  pure val LOGICAL_IDS = Set("lid:1", "lid:2")
  pure val CAND_IDS = Set("cand:1", "cand:2", "cand:3")
  pure val KG_SNAPSHOT_IDS = Set("kg:1", "kg:2")
  pure val EVIDENCE_IDS = Set("ev:1", "ev:2")

  pure val ENTITY_TYPES = Set(
    "Repository", "Snapshot", "LogicalDefinition", "DefinitionVersion",
    "Service", "Specification", "ProofObligation", "Evidence",
    "EditCandidate", "ContextPack", "ForeignSymbol", "BuildArtifact", "Document"
  )

  // Exact 12 authoritative relationship types (schemas/fact_store.sql:161-174).
  pure val VALID_REL_TYPES = Set(
    "CONTAINS", "VERSION_OF", "DEPENDS_ON", "CALLS",
    "REQUIRES_SERVICE", "SPECIFIED_BY", "CREATES_OBLIGATION", "CHECKED_BY",
    "DERIVED_FROM", "CONTEXT_FOR", "BINDS_FOREIGN_SYMBOL", "DESCRIBES"
  )

  // Unqualified PROVES / VERIFIES variants forbidden in all 3 edge tables.
  pure val FORBIDDEN_REL_TYPES = Set(
    "PROVES", "proves", "Proves", "VERIFIES", "verifies", "Verifies"
  )

  // Exact 8 non-merged provenance classes (schemas/fact_store.sql:125-134).
  pure val PROVENANCE_CLASSES = Set(
    "compiler_resolved", "parser_extracted", "build_metadata", "ffi_manifest",
    "runtime_observed", "formal_evidence", "human_asserted", "llm_inferred"
  )

  // Graphify knowledge-graph provenances (strictly excludes `compiler_resolved`).
  pure val KG_PROVENANCES = Set("human_asserted", "llm_inferred", "parser_extracted")

  // D3 candidate lifecycle statuses.
  pure val CAND_STATUSES = Set("active", "committed", "cancelled", "abandoned", "expired")

  // Exact 10-value evidence status vocabulary (schemas/fact_store.sql:209-220).
  pure val EVIDENCE_RESULTS = Set(
    "proved", "passed", "failed", "disproved", "counterexample",
    "timeout", "unknown", "unsupported", "cancelled", "tool-error"
  )

  // Results that must NEVER be cached (schemas/fact_store.sql:225).
  pure val NON_CACHEABLE_RESULTS = Set("timeout", "tool-error", "cancelled")

  // ---- record types -----------------------------------------------------
  type EntityRow = {
    rev: int,
    eid: str,
    etype: str,
    prov: str,
  }

  type EdgeRow = {
    rev: int,
    from_rev: int,
    from_id: str,
    rel: str,
    to_rev: int,
    to_id: str,
    prov: str,
  }

  type OgsNodeRow = {
    rev: int,
    eid: str,
    label: str,
    prov: str,
  }

  type OgsEdgeRow = {
    rev: int,
    from_id: str,
    rel: str,
    to_id: str,
    prov: str,
  }

  type KgSnapshot = {
    snap_id: str,
    rev: int,
    manifest_id: int,
    active: bool,
  }

  type KgNodeRow = {
    snap_id: str,
    node_id: str,
    prov: str,
  }

  type KgEdgeRow = {
    snap_id: str,
    src_id: str,
    rel: str,
    dst_id: str,
    prov: str,
  }

  type OpLogEntry = {
    seq: int,
    rev: int,
    cand_id: str,
    kind: str,
  }

  type RenameRec = {
    seq: int,
    logical_id: str,
    old_name: str,
    new_name: str,
  }

  type EvidenceEvent = {
    seq: int,
    ev_id: str,
    cand_id: str,
    result: str,
    hmac_valid: bool,
    cacheable: bool,
  }

  type CandidateRec = {
    status: str,
    base_manifest: int,
    has_plan: bool,
    has_read_set: bool,
    ever_terminal: bool,
    terminal_status: str,
    ever_cancelled: bool,
    ever_committed: bool,
  }

  type QueryOutcome = {
    used_kg: bool,
    kg_snap_id: str,
    kg_was_active: bool,
    kg_manifest_id: int,
    query_manifest_id: int,
    served_compiler_facts: bool,
    degraded_fail_open: bool,
  }

  pure val EMPTY_CAND: CandidateRec = {
    status: "none",
    base_manifest: 0,
    has_plan: false,
    has_read_set: false,
    ever_terminal: false,
    terminal_status: "",
    ever_cancelled: false,
    ever_committed: false,
  }

  pure val EMPTY_QUERY: QueryOutcome = {
    used_kg: false,
    kg_snap_id: "",
    kg_was_active: false,
    kg_manifest_id: 0,
    query_manifest_id: 0,
    served_compiler_facts: false,
    degraded_fail_open: false,
  }

  // ---- state variables --------------------------------------------------
  var current_rev: int
  var current_manifest: int
  var published_manifests: int -> int
  var entities: Set[EntityRow]
  var edges: Set[EdgeRow]
  var ogs_nodes: Set[OgsNodeRow]
  var ogs_edges: Set[OgsEdgeRow]
  var kg_snapshots: str -> KgSnapshot
  var kg_nodes: Set[KgNodeRow]
  var kg_edges: Set[KgEdgeRow]
  var op_log: List[OpLogEntry]
  var prev_op_log: List[OpLogEntry]
  var rename_map: List[RenameRec]
  var prev_rename_map: List[RenameRec]
  var evidence_events: List[EvidenceEvent]
  var prev_evidence_events: List[EvidenceEvent]
  var candidates: str -> CandidateRec
  var last_query: QueryOutcome
  var rejected_proves_attempts: int

  // ---- helpers ----------------------------------------------------------
  pure def isKgStale(snap: KgSnapshot, cur_man: int): bool =
    not(snap.active) or snap.manifest_id != cur_man

  action keep_logs_unchanged: bool = all {
    op_log' = op_log,
    prev_op_log' = op_log,
    rename_map' = rename_map,
    prev_rename_map' = rename_map,
    evidence_events' = evidence_events,
    prev_evidence_events' = evidence_events,
  }

  action keep_facts_unchanged: bool = all {
    current_rev' = current_rev,
    current_manifest' = current_manifest,
    published_manifests' = published_manifests,
    entities' = entities,
    edges' = edges,
    ogs_nodes' = ogs_nodes,
    ogs_edges' = ogs_edges,
  }

  action keep_kg_unchanged: bool = all {
    kg_snapshots' = kg_snapshots,
    kg_nodes' = kg_nodes,
    kg_edges' = kg_edges,
  }

  // ---- initial state ----------------------------------------------------
  action init = all {
    current_rev' = 0,
    current_manifest' = 0,
    published_manifests' = Map(),
    entities' = Set(),
    edges' = Set(),
    ogs_nodes' = Set(),
    ogs_edges' = Set(),
    kg_snapshots' = KG_SNAPSHOT_IDS.mapBy(sid => {
      snap_id: sid, rev: 0, manifest_id: 0, active: false
    }),
    kg_nodes' = Set(),
    kg_edges' = Set(),
    op_log' = List(),
    prev_op_log' = List(),
    rename_map' = List(),
    prev_rename_map' = List(),
    evidence_events' = List(),
    prev_evidence_events' = List(),
    candidates' = CAND_IDS.mapBy(_ => EMPTY_CAND),
    last_query' = EMPTY_QUERY,
    rejected_proves_attempts' = 0,
  }

  // ---- D5: atomic publish_manifest + OGS materialization ----------------
  action publish_manifest(ent_id: str, target_id: str, rel: str, prov: str): bool = all {
    ent_id.in(ENTITY_IDS),
    target_id.in(ENTITY_IDS),
    ent_id != target_id,
    rel.in(VALID_REL_TYPES),
    not(rel.in(FORBIDDEN_REL_TYPES)),
    prov.in(PROVENANCE_CLASSES),
    val next_rev = current_rev + 1
    val next_man = current_manifest + 1
    val e1: EntityRow = { rev: next_rev, eid: ent_id, etype: "DefinitionVersion", prov: prov }
    val e2: EntityRow = { rev: next_rev, eid: target_id, etype: "Specification", prov: "compiler_resolved" }
    val ed: EdgeRow = {
      rev: next_rev, from_rev: next_rev, from_id: ent_id,
      rel: rel, to_rev: next_rev, to_id: target_id, prov: prov
    }
    val on1: OgsNodeRow = { rev: next_rev, eid: ent_id, label: "DefinitionVersion", prov: prov }
    val on2: OgsNodeRow = { rev: next_rev, eid: target_id, label: "Specification", prov: "compiler_resolved" }
    val oe: OgsEdgeRow = { rev: next_rev, from_id: ent_id, rel: rel, to_id: target_id, prov: prov }
    all {
      current_rev' = next_rev,
      current_manifest' = next_man,
      published_manifests' = published_manifests.put(next_rev, next_man),
      entities' = entities.union(Set(e1, e2)),
      edges' = edges.union(Set(ed)),
      ogs_nodes' = ogs_nodes.union(Set(on1, on2)),
      ogs_edges' = ogs_edges.union(Set(oe)),
      keep_kg_unchanged,
      keep_logs_unchanged,
      candidates' = candidates,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- Forbidden PROVES / VERIFIES rejection guard ----------------------
  action reject_forbidden_edge(rel: str): bool = all {
    rel.in(FORBIDDEN_REL_TYPES),
    keep_facts_unchanged,
    keep_kg_unchanged,
    keep_logs_unchanged,
    candidates' = candidates,
    last_query' = last_query,
    rejected_proves_attempts' = rejected_proves_attempts + 1,
  }

  // ---- D3: propose candidate with plan & read-set -----------------------
  action propose_candidate(cid: str): bool = all {
    cid.in(CAND_IDS),
    current_manifest > 0,
    val cur = candidates.get(cid)
    all {
      cur.status == "none",
      not(cur.ever_terminal),
      candidates' = candidates.put(cid, {
        status: "active",
        base_manifest: current_manifest,
        has_plan: true,
        has_read_set: true,
        ever_terminal: false,
        terminal_status: "",
        ever_cancelled: false,
        ever_committed: false,
      }),
      keep_facts_unchanged,
      keep_kg_unchanged,
      keep_logs_unchanged,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- D4: append HMAC-authenticated evidence event ---------------------
  action record_evidence(cid: str, ev_id: str, res: str, req_cacheable: bool): bool = all {
    cid.in(CAND_IDS),
    ev_id.in(EVIDENCE_IDS),
    res.in(EVIDENCE_RESULTS),
    candidates.get(cid).status == "active",
    val eff_cache = req_cacheable and not(res.in(NON_CACHEABLE_RESULTS))
    val entry: EvidenceEvent = {
      seq: evidence_events.length() + 1,
      ev_id: ev_id,
      cand_id: cid,
      result: res,
      hmac_valid: true,
      cacheable: eff_cache,
    }
    all {
      keep_facts_unchanged,
      keep_kg_unchanged,
      op_log' = op_log,
      prev_op_log' = op_log,
      rename_map' = rename_map,
      prev_rename_map' = rename_map,
      evidence_events' = evidence_events.append(entry),
      prev_evidence_events' = evidence_events,
      candidates' = candidates,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- D1 + D2 + D3 + D5: atomic candidate commit -----------------------
  action commit_candidate(
    cid: str,
    ent_id: str,
    target_id: str,
    rel: str,
    is_rename: bool,
    lid: str
  ): bool = all {
    cid.in(CAND_IDS),
    ent_id.in(ENTITY_IDS),
    target_id.in(ENTITY_IDS),
    ent_id != target_id,
    rel.in(VALID_REL_TYPES),
    not(rel.in(FORBIDDEN_REL_TYPES)),
    lid.in(LOGICAL_IDS),
    val cur = candidates.get(cid)
    val next_rev = current_rev + 1
    val next_man = current_manifest + 1
    val e1: EntityRow = { rev: next_rev, eid: ent_id, etype: "DefinitionVersion", prov: "compiler_resolved" }
    val e2: EntityRow = { rev: next_rev, eid: target_id, etype: "Specification", prov: "compiler_resolved" }
    val ed: EdgeRow = {
      rev: next_rev, from_rev: next_rev, from_id: ent_id,
      rel: rel, to_rev: next_rev, to_id: target_id, prov: "compiler_resolved"
    }
    val on1: OgsNodeRow = { rev: next_rev, eid: ent_id, label: "DefinitionVersion", prov: "compiler_resolved" }
    val on2: OgsNodeRow = { rev: next_rev, eid: target_id, label: "Specification", prov: "compiler_resolved" }
    val oe: OgsEdgeRow = { rev: next_rev, from_id: ent_id, rel: rel, to_id: target_id, prov: "compiler_resolved" }
    val op_entry: OpLogEntry = {
      seq: op_log.length() + 1,
      rev: next_rev,
      cand_id: cid,
      kind: if (is_rename) "rename" else "commit",
    }
    val ren_entry: RenameRec = {
      seq: rename_map.length() + 1,
      logical_id: lid,
      old_name: ent_id,
      new_name: target_id,
    }
    all {
      cur.status == "active",
      not(cur.ever_terminal),
      current_rev' = next_rev,
      current_manifest' = next_man,
      published_manifests' = published_manifests.put(next_rev, next_man),
      entities' = entities.union(Set(e1, e2)),
      edges' = edges.union(Set(ed)),
      ogs_nodes' = ogs_nodes.union(Set(on1, on2)),
      ogs_edges' = ogs_edges.union(Set(oe)),
      keep_kg_unchanged,
      op_log' = op_log.append(op_entry),
      prev_op_log' = op_log,
      rename_map' = if (is_rename) rename_map.append(ren_entry) else rename_map,
      prev_rename_map' = rename_map,
      evidence_events' = evidence_events,
      prev_evidence_events' = evidence_events,
      candidates' = candidates.put(cid, {
        ...cur,
        status: "committed",
        ever_terminal: true,
        terminal_status: "committed",
        ever_committed: true,
      }),
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- D3: cancel / abandon / expire candidate (terminal, no resurrection)
  action cancel_candidate(cid: str): bool = all {
    cid.in(CAND_IDS),
    val cur = candidates.get(cid)
    all {
      cur.status == "active",
      not(cur.ever_terminal),
      candidates' = candidates.put(cid, {
        ...cur,
        status: "cancelled",
        ever_terminal: true,
        terminal_status: "cancelled",
        ever_cancelled: true,
      }),
      keep_facts_unchanged,
      keep_kg_unchanged,
      keep_logs_unchanged,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  action abandon_candidate(cid: str): bool = all {
    cid.in(CAND_IDS),
    val cur = candidates.get(cid)
    all {
      cur.status == "active",
      not(cur.ever_terminal),
      candidates' = candidates.put(cid, {
        ...cur,
        status: "abandoned",
        ever_terminal: true,
        terminal_status: "abandoned",
      }),
      keep_facts_unchanged,
      keep_kg_unchanged,
      keep_logs_unchanged,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  action expire_candidate(cid: str): bool = all {
    cid.in(CAND_IDS),
    val cur = candidates.get(cid)
    all {
      cur.status == "active",
      not(cur.ever_terminal),
      candidates' = candidates.put(cid, {
        ...cur,
        status: "expired",
        ever_terminal: true,
        terminal_status: "expired",
      }),
      keep_facts_unchanged,
      keep_kg_unchanged,
      keep_logs_unchanged,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- Graphify knowledge graph snapshot ingest (provenance-isolated) ---
  action store_kg_snapshot(
    sid: str,
    kg_node: str,
    target_ent: str,
    rel: str,
    prov: str
  ): bool = all {
    sid.in(KG_SNAPSHOT_IDS),
    current_manifest > 0,
    kg_node.in(KG_NODE_IDS),
    target_ent.in(ENTITY_IDS),
    rel.in(VALID_REL_TYPES),
    not(rel.in(FORBIDDEN_REL_TYPES)),
    prov.in(KG_PROVENANCES),
    val snap: KgSnapshot = {
      snap_id: sid,
      rev: current_rev,
      manifest_id: current_manifest,
      active: true,
    }
    val kn: KgNodeRow = { snap_id: sid, node_id: kg_node, prov: prov }
    val ke: KgEdgeRow = { snap_id: sid, src_id: kg_node, rel: rel, dst_id: target_ent, prov: prov }
    all {
      keep_facts_unchanged,
      kg_snapshots' = kg_snapshots.put(sid, snap),
      kg_nodes' = kg_nodes.union(Set(kn)),
      kg_edges' = kg_edges.union(Set(ke)),
      keep_logs_unchanged,
      candidates' = candidates,
      last_query' = last_query,
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- Fail-open query: stale KG degrades cleanly to compiler facts -----
  action query_with_kg(sid: str): bool = all {
    sid.in(KG_SNAPSHOT_IDS),
    current_manifest > 0,
    val snap = kg_snapshots.get(sid)
    val fresh = snap.active and snap.manifest_id == current_manifest
    all {
      keep_facts_unchanged,
      keep_kg_unchanged,
      keep_logs_unchanged,
      candidates' = candidates,
      last_query' = {
        used_kg: fresh,
        kg_snap_id: sid,
        kg_was_active: snap.active,
        kg_manifest_id: snap.manifest_id,
        query_manifest_id: current_manifest,
        served_compiler_facts: true,
        degraded_fail_open: not(fresh),
      },
      rejected_proves_attempts' = rejected_proves_attempts,
    }
  }

  // ---- Nondeterministic step --------------------------------------------
  action step = {
    nondet ent = ENTITY_IDS.oneOf()
    nondet tgt = ENTITY_IDS.oneOf()
    nondet rel = VALID_REL_TYPES.oneOf()
    nondet bad_rel = FORBIDDEN_REL_TYPES.oneOf()
    nondet prov = PROVENANCE_CLASSES.oneOf()
    nondet kg_prov = KG_PROVENANCES.oneOf()
    nondet cid = CAND_IDS.oneOf()
    nondet ev_id = EVIDENCE_IDS.oneOf()
    nondet ev_res = EVIDENCE_RESULTS.oneOf()
    nondet req_cache = Set(true, false).oneOf()
    nondet is_ren = Set(true, false).oneOf()
    nondet lid = LOGICAL_IDS.oneOf()
    nondet sid = KG_SNAPSHOT_IDS.oneOf()
    nondet kg_node = KG_NODE_IDS.oneOf()
    any {
      publish_manifest(ent, tgt, rel, prov),
      reject_forbidden_edge(bad_rel),
      propose_candidate(cid),
      record_evidence(cid, ev_id, ev_res, req_cache),
      commit_candidate(cid, ent, tgt, rel, is_ren, lid),
      cancel_candidate(cid),
      abandon_candidate(cid),
      expire_candidate(cid),
      store_kg_snapshot(sid, kg_node, tgt, rel, kg_prov),
      query_with_kg(sid),
    }
  }

  // =======================================================================
  // Safety Invariants (Level 2 machine-checked in Lean 4.35.0 + Veil 2.0)
  // =======================================================================

  // D5: Atomic publish_manifest + OGS materialization & single-revision edges.
  val inv_atomic_ogs_projection = all {
    current_rev >= 0,
    current_manifest == current_rev,
    entities.forall(e =>
      1 <= e.rev and e.rev <= current_rev and
      e.rev.in(published_manifests.keys()) and
      { rev: e.rev, eid: e.eid, label: e.etype, prov: e.prov }.in(ogs_nodes)
    ),
    ogs_nodes.forall(n =>
      1 <= n.rev and n.rev <= current_rev and
      { rev: n.rev, eid: n.eid, etype: n.label, prov: n.prov }.in(entities)
    ),
    edges.forall(e =>
      1 <= e.rev and e.rev <= current_rev and
      e.from_rev == e.rev and e.to_rev == e.rev and
      entities.exists(n => n.rev == e.rev and n.eid == e.from_id) and
      entities.exists(n => n.rev == e.rev and n.eid == e.to_id) and
      { rev: e.rev, from_id: e.from_id, rel: e.rel, to_id: e.to_id, prov: e.prov }.in(ogs_edges)
    ),
    ogs_edges.forall(oe =>
      1 <= oe.rev and oe.rev <= current_rev and
      { rev: oe.rev, from_rev: oe.rev, from_id: oe.from_id, rel: oe.rel, to_rev: oe.rev, to_id: oe.to_id, prov: oe.prov }.in(edges)
    ),
  }

  // D1 + D2: Append-only op_log and rename_map (monotonic length, immutable prefix).
  val inv_op_log_append_only = all {
    prev_op_log.length() <= op_log.length(),
    op_log.slice(0, prev_op_log.length()) == prev_op_log,
    op_log.indices().forall(i =>
      op_log[i].seq == i + 1 and
      1 <= op_log[i].rev and op_log[i].rev <= current_rev
    ),
    prev_rename_map.length() <= rename_map.length(),
    rename_map.slice(0, prev_rename_map.length()) == prev_rename_map,
    rename_map.indices().forall(i =>
      rename_map[i].seq == i + 1 and
      rename_map[i].logical_id.in(LOGICAL_IDS)
    ),
  }

  // D4: Append-only HMAC-authenticated evidence_events + non-cacheability rule.
  val inv_evidence_events_append_only = all {
    prev_evidence_events.length() <= evidence_events.length(),
    evidence_events.slice(0, prev_evidence_events.length()) == prev_evidence_events,
    evidence_events.indices().forall(i =>
      evidence_events[i].seq == i + 1 and
      evidence_events[i].result.in(EVIDENCE_RESULTS) and
      evidence_events[i].hmac_valid and
      not(evidence_events[i].result.in(NON_CACHEABLE_RESULTS) and evidence_events[i].cacheable)
    ),
  }

  // D3: Candidate lifecycle finality — no resurrection of cancelled/committed/abandoned/expired.
  val inv_candidate_lifecycle_no_resurrection =
    CAND_IDS.forall(cid => {
      val c = candidates.get(cid)
      all {
        c.status == "none" or c.status.in(CAND_STATUSES),
        c.ever_terminal implies (c.status == c.terminal_status and c.status != "active"),
        c.ever_cancelled implies (c.status == "cancelled" and not(c.ever_committed)),
        c.ever_committed implies (c.status == "committed" and not(c.ever_cancelled)),
        (c.status != "none") implies (
          c.has_plan and c.has_read_set and
          1 <= c.base_manifest and c.base_manifest <= current_manifest
        ),
      }
    })

  // Ontology discipline: unqualified PROVES/VERIFIES NEVER enters any edge table.
  val inv_no_unqualified_proves = all {
    edges.forall(e => e.rel.in(VALID_REL_TYPES) and not(e.rel.in(FORBIDDEN_REL_TYPES))),
    ogs_edges.forall(oe => oe.rel.in(VALID_REL_TYPES) and not(oe.rel.in(FORBIDDEN_REL_TYPES))),
    kg_edges.forall(ke => ke.rel.in(VALID_REL_TYPES) and not(ke.rel.in(FORBIDDEN_REL_TYPES))),
  }

  // Strict provenance isolation: Graphify KG NEVER merges into authoritative compiler facts.
  val inv_provenance_isolation = all {
    entities.forall(e => e.prov.in(PROVENANCE_CLASSES) and e.eid.in(ENTITY_IDS) and not(e.eid.in(KG_NODE_IDS))),
    ogs_nodes.forall(n => n.prov.in(PROVENANCE_CLASSES) and n.eid.in(ENTITY_IDS) and not(n.eid.in(KG_NODE_IDS))),
    edges.forall(e => e.prov.in(PROVENANCE_CLASSES) and e.from_id.in(ENTITY_IDS) and e.to_id.in(ENTITY_IDS)),
    ogs_edges.forall(oe => oe.prov.in(PROVENANCE_CLASSES) and oe.from_id.in(ENTITY_IDS) and oe.to_id.in(ENTITY_IDS)),
    kg_nodes.forall(kn => kn.prov.in(KG_PROVENANCES) and kn.prov != "compiler_resolved" and kn.node_id.in(KG_NODE_IDS)),
    kg_edges.forall(ke => ke.prov.in(KG_PROVENANCES) and ke.prov != "compiler_resolved" and ke.src_id.in(KG_NODE_IDS)),
  }

  // Stale KG fail-open degradation when manifest_digest advances.
  val inv_stale_kg_fail_open = all {
    KG_SNAPSHOT_IDS.forall(sid => {
      val snap = kg_snapshots.get(sid)
      snap.active implies (1 <= snap.manifest_id and snap.manifest_id <= current_manifest)
    }),
    last_query.query_manifest_id >= 0,
    last_query.query_manifest_id <= current_manifest,
    (last_query.query_manifest_id > 0) implies last_query.served_compiler_facts,
    last_query.used_kg implies (
      last_query.query_manifest_id > 0 and
      last_query.kg_was_active and
      last_query.kg_manifest_id == last_query.query_manifest_id and
      not(last_query.degraded_fail_open)
    ),
    last_query.degraded_fail_open implies (
      not(last_query.used_kg) and
      last_query.served_compiler_facts and
      (not(last_query.kg_was_active) or last_query.kg_manifest_id != last_query.query_manifest_id)
    ),
  }

  // Top-level conjunction of all 7 SQLite storage + graph adapter safety invariants.
  val inv_all =
    inv_atomic_ogs_projection and
    inv_op_log_append_only and
    inv_evidence_events_append_only and
    inv_candidate_lifecycle_no_resurrection and
    inv_no_unqualified_proves and
    inv_provenance_isolation and
    inv_stale_kg_fail_open

  // ---- reachability witnesses -------------------------------------------
  val wit_stale_kg_degraded = last_query.degraded_fail_open and last_query.served_compiler_facts
  val wit_commit_and_rename = op_log.length() > 0 and rename_map.length() > 0 and evidence_events.length() > 0
  val wit_proves_rejected = rejected_proves_attempts > 0
}
