// Scenario unit tests for `spec/sqlite_graph_adapter.qnt`.
// Exercises D1 (append-only op_log), D2 (logical-ID rename map), D3 (candidate
// lifecycle & no resurrection), D4 (append-only HMAC evidence_events & non-cacheable
// timeout/cancelled/tool-error), D5 (atomic publish_manifest + OGS materialization),
// strict PROVES/VERIFIES rejection, provenance isolation, and stale KG fail-open.
module sqlite_graph_adapter_test {
  import sqlite_graph_adapter.* from "./sqlite_graph_adapter"

  // D5: publish_manifest atomically writes entities/edges and materializes OGS tables.
  run atomicPublishAndOgsMaterializationTest =
    init
      .expect(inv_all and current_rev == 0 and ogs_nodes.size() == 0)
      .then(publish_manifest("def:auth/login", "spec:auth", "SPECIFIED_BY", "compiler_resolved"))
      .expect(
        inv_all and
        current_rev == 1 and
        current_manifest == 1 and
        entities.size() == 2 and
        ogs_nodes.size() == 2 and
        edges.size() == 1 and
        ogs_edges.size() == 1
      )

  // D1 + D2 + D3 + D4: propose candidate, record cacheable & non-cacheable evidence,
  // commit with rename (appending to op_log & rename_map), and verify prefix immutability.
  run candidateCommitOpLogAndEvidenceTest =
    init
      .then(publish_manifest("def:auth/login", "spec:auth", "SPECIFIED_BY", "compiler_resolved"))
      .then(propose_candidate("cand:1"))
      .expect(
        inv_all and
        candidates.get("cand:1").status == "active" and
        candidates.get("cand:1").has_plan and
        candidates.get("cand:1").has_read_set
      )
      .then(record_evidence("cand:1", "ev:1", "timeout", true))
      .expect(
        inv_all and
        evidence_events.length() == 1 and
        evidence_events[0].hmac_valid and
        not(evidence_events[0].cacheable)
      )
      .then(record_evidence("cand:1", "ev:2", "proved", true))
      .expect(
        inv_all and
        evidence_events.length() == 2 and
        evidence_events[1].cacheable and
        evidence_events.slice(0, 1) == prev_evidence_events
      )
      .then(commit_candidate("cand:1", "def:auth/login", "def:auth/verify", "CALLS", true, "lid:1"))
      .expect(
        inv_all and
        wit_commit_and_rename and
        candidates.get("cand:1").status == "committed" and
        candidates.get("cand:1").ever_committed and
        op_log.length() == 1 and
        rename_map.length() == 1 and
        current_rev == 2 and
        ogs_edges.size() == 2
      )

  // D3: cancelled, abandoned, and expired candidates enter terminal states with no resurrection.
  run candidateTerminalLifecycleTest =
    init
      .then(publish_manifest("def:auth/login", "spec:auth", "SPECIFIED_BY", "compiler_resolved"))
      .then(propose_candidate("cand:1"))
      .then(cancel_candidate("cand:1"))
      .expect(
        inv_all and
        candidates.get("cand:1").status == "cancelled" and
        candidates.get("cand:1").ever_cancelled and
        candidates.get("cand:1").ever_terminal
      )
      .then(propose_candidate("cand:2"))
      .then(abandon_candidate("cand:2"))
      .expect(inv_all and candidates.get("cand:2").status == "abandoned")
      .then(propose_candidate("cand:3"))
      .then(expire_candidate("cand:3"))
      .expect(inv_all and candidates.get("cand:3").status == "expired")

  // Ontology discipline: forbidden PROVES / VERIFIES attempts are rejected cleanly.
  run forbiddenProvesAndVerifiesRejectedTest =
    init
      .then(publish_manifest("def:auth/login", "ob:auth_safe", "CREATES_OBLIGATION", "formal_evidence"))
      .then(reject_forbidden_edge("PROVES"))
      .then(reject_forbidden_edge("verifies"))
      .expect(
        inv_all and
        inv_no_unqualified_proves and
        wit_proves_rejected and
        rejected_proves_attempts == 2 and
        edges.size() == 1 and
        ogs_edges.size() == 1
      )

  // Provenance isolation & stale KG fail-open degradation when manifest_digest advances.
  run staleKgFailOpenAndProvenanceIsolationTest =
    init
      .then(publish_manifest("def:auth/login", "spec:auth", "SPECIFIED_BY", "compiler_resolved"))
      .then(store_kg_snapshot("kg:1", "concept:auth_flow", "def:auth/login", "DESCRIBES", "llm_inferred"))
      // Fresh KG snapshot at manifest 1 -> used_kg = true, served_compiler_facts = true
      .then(query_with_kg("kg:1"))
      .expect(
        inv_all and
        inv_provenance_isolation and
        last_query.used_kg and
        not(last_query.degraded_fail_open) and
        last_query.served_compiler_facts and
        kg_nodes.size() == 1 and
        entities.size() == 2
      )
      // Advance manifest_digest to 2 -> kg:1 (manifest 1) becomes stale!
      .then(publish_manifest("def:auth/verify", "spec:auth", "SPECIFIED_BY", "compiler_resolved"))
      .then(query_with_kg("kg:1"))
      .expect(
        inv_all and
        inv_stale_kg_fail_open and
        wit_stale_kg_degraded and
        not(last_query.used_kg) and
        last_query.degraded_fail_open and
        last_query.served_compiler_facts and
        last_query.kg_manifest_id == 1 and
        last_query.query_manifest_id == 2
      )
      // Missing KG snapshot kg:2 also degrades fail-open cleanly to compiler facts
      .then(query_with_kg("kg:2"))
      .expect(
        inv_all and
        not(last_query.used_kg) and
        last_query.degraded_fail_open and
        last_query.served_compiler_facts
      )
}
