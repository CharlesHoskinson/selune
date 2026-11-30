# Selûne RAM disk and context implementation tasks

## 1. Controller and host contracts

- [ ] 1.1 Pin MoonBit 1.0 RC1. Capture the legacy action surface and telemetry fixtures. Define typed failures for unavailable observations.
- [ ] 1.2 Implement telemetry and admission with checked units and monotonic sample age. Test byte, inode, PSI and GPU headroom thresholds.
- [ ] 1.3 Implement separate owner planning and privilege dispatch. Test unauthorized, mismatched, replayed and over-limit requests without changing the host.
- [ ] 1.4 Implement tmpfs identity verification and noswap setup. Test shrink safety and teardown in a private mount namespace.
- [ ] 1.5 Implement linked worktree creation, commit, retirement and registry recovery. Test dirty, busy and merged worktree cases.
- [ ] 1.6 Implement staged baseline manifests, read-only diff and atomic managed publication. Test content conflicts and interruptions at each synchronization barrier.
- [ ] 1.7 Add scoped cache purge, staged checkpoints, shutdown handling and owner-approved configuration changes. Test blocked teardown and reversible registration.

## 2. SSD authority and RAM retrieval

- [ ] 2.1 Pin a maintained SQLite build with FTS5. Check native linkage and WAL synchronization settings before serving.
- [ ] 2.2 Implement workspace registrations and SSD transactions with generation compare-and-swap and operation receipts. Test competing writers and lost replies.
- [ ] 2.3 Implement verified backups and boot recovery. Test process loss, I/O errors, WAL recovery and corruption. Include restart from SSD with no RAM mount.
- [ ] 2.4 Implement aggregate memory reservations and bounded per-workspace SQLite projections. Account for simultaneous generations, sidecars and worker buffers.
- [ ] 2.5 Add lexical and vector candidates, graph adjacency and stable reciprocal rank fusion. Record source lineage and degraded branches.
- [ ] 2.6 Exercise mount replacement, 80 percent occupancy and host pressure. Verify bounded SSD fallback and no partial authority view.
- [ ] 2.7 Benchmark hybrid hot queries, warm SSD, cold start, fallback and durable mutations. Record the corpus, hardware and query profile.

## 3. Context tiers and recall

- [ ] 3.1 Add authenticated Tier 0 mutations and append-only revisions. Test pin protection and explicit supersession.
- [ ] 3.2 Add typed decisions, blockers, verified receipts and episodic checkpoints. Preserve the existing Selûne provenance and evidence vocabulary.
- [ ] 3.3 Implement evidence sanitation, invalidation and eviction. Exercise untrusted text, held-out content and cross-workspace isolation.
- [ ] 3.4 Build canonical recall packets. Test stable prefixes, exact or conservative token counts, reserve boundaries and pinned overflow.
- [ ] 3.5 Route recall through the managed adapter. Verify authoritative delivery across startup, resume, clear and compaction.

## 4. Lifecycle and enforcement

- [ ] 4.1 Implement broker identity, private signing state and atomic per-session dispatch admission. Validate lease fields and exact scope.
- [ ] 4.2 Implement PreCompact fencing and durable checkpoint acknowledgements. Test missed hooks, failed storage and post-compaction recovery.
- [ ] 4.3 Integrate Claude Code, Codex and Antigravity lifecycle adapters. Verify native event names and denial semantics against installed versions.
- [ ] 4.4 Integrate herdr session identity and cells isolation. Exercise a missing broker, a client disconnect and a launcher restart.
- [ ] 4.5 Enforce age, turn, token and scope thresholds before protected prompts and effects. Test exact boundaries and queued dispatch races.
- [ ] 4.6 Exercise the fixed recall and inspection paths in a stale session. Verify loop-free denial and separate advisory behavior.
- [ ] 4.7 Test Stop, disconnect and close independently. Bound checkpoint attempts and reject obsolete leases after restart.

## 5. Knowledge graph and ontology

- [ ] 5.1 Import typed knowledge snapshots and versioned Graphify artifacts. Preserve stable IDs, source citations, communities and god-node ranks with their lineage.
- [ ] 5.2 Add indexed adjacency, class and property definitions, typed relations and cardinality and disjointness rules. Reject invalid references and cyclic `subClassOf` and `partOf` batches before commit.
- [ ] 5.3 Use one verified workspace generation across lexical, vector, graph and ontology reads. Compare portable RAM and SSD SQLite snapshots and exercise lag, fallback and concurrent writes.
- [ ] 5.4 Implement bounded neighborhood, shortest-path, class expansion and typed entity queries. Benchmark every query kind on the pinned hot graph profile. Record completeness, limits and citations.
- [ ] 5.5 Apply ordered graph and ontology deltas under the existing RAM reservation limits. Test deletes, replay, missing bases and interruption without rebuilding a current projection.
- [ ] 5.6 Quarantine imported labels and put optional graph slices in the Tier 3 recall suffix. Test compaction with pinned authority at the token limit.
- [ ] 5.7 Implement and verify the planned taxonomy rank and graph expansion kernels. Test their production callers and complete graph behavior separately.

## 6. Evidence and formal acceptance

- [ ] 6.1 Implement the planned pure Int kernels. Wire each to its runtime decision and verify its input domain.
- [ ] 6.2 Run moon prove with the default and machine-int preludes. Test boundary and invalid inputs through production callers.
- [ ] 6.3 Run frozen warning-denying builds, race tests, fault injection and isolated power-cut recovery. Inspect durable receipts after each run.
- [ ] 6.4 Run OpenSpec strict validation and all MARS gates. Keep behavior rows open until production evidence is reviewed.

## 7. K15 orchestration and context

- [ ] 7.1 Define typed fact sources, active-fact identity and scoped supersession. Reject dead citations before publishing handoffs and briefs or dispatching prompts.
- [ ] 7.2 Add the synchronized event append path and deterministic STATE, goals, workstreams and handoff projections. Test idempotency and replay after interruption.
- [ ] 7.3 Bind lead transfer to a verified complete handoff and a current epoch. Rebuild from durable queries after compaction and test omissions, stale rulings and racing transfers.
- [ ] 7.4 Verify brief scope, completion artifacts, independent review, council quorum, Dr Watt dependencies and readiness gates.
- [ ] 7.5 Add typed pane and model observations and per-target batch reconciliation. Test occupied input, stale pane names, quota resets, model drift and incomplete swarms.
- [ ] 7.6 Enforce managed checkout, disk and Git limits. Check dependent refs and external-job references before graph moves or cleanup.
- [ ] 7.7 Bind receipts to the current tree, ruling epoch and verified execution. Test earlier GREEN after later RED, unexecuted checks, missing pins and synthetic clearance isolation.
- [ ] 7.8 Import both graph provenance profiles and ontology 2.6.0. Test selective RAM pages over exact-tree SSD data and replay ledger-driven settlement lineage.
- [ ] 7.9 Validate the agent-neutral CLI and reference-only off-host manifest. Confirm secret rejection and restore with both present and missing source artifacts.
- [ ] 7.10 Run the deterministic legacy migration preview and classify handoff differences. Verify successor parity without legacy notes before presenting a cutover for owner approval.
- [ ] 7.11 Test scratch and process loss after migration. Verify the three planned K15 integer kernels at their production callers and run all structural gates.
