# Knowledge graph and domain ontology

## ADDED Requirements

### Requirement: SRC-038 RAM Knowledge Graph Projection and Parity

When an eligible workspace graph is indexed, Selûne SHALL project its nodes, typed edges, communities and god-node rankings into generation-checked tmpfs SQLite and preserve RAM and SSD snapshot parity.

#### Scenario: Import and snapshot parity

- **GIVEN** a `libs/knowledge` snapshot and compatible `graphify-out` artifacts with source revisions, typed edges, community memberships and preferred ranks
- **WHEN** Selûne imports them and exports the resulting verified generation as a portable `.sqlite` snapshot from each storage mode
- **THEN** both files open under the same versioned schema and give identical normalized rows, lineage, graph digests and ordered query results

#### Scenario: SSD fallback

- **GIVEN** a verified graph snapshot on SSD and an unavailable, replaced or over-budget tmpfs mount
- **WHEN** an eligible graph or ontology query runs
- **THEN** it uses the matching SSD snapshot under the same query contract and reports the storage mode without creating a RAM index on the invalid mount

#### Scenario: Invalid snapshot

- **GIVEN** an import with an incompatible schema, missing edge endpoint or mismatched source digest
- **WHEN** Selûne validates the snapshot
- **THEN** it rejects the candidate and preserves the last valid published generation

### Requirement: SRC-039 Typed Domain Ontology Schema and Acyclic Taxonomy

When an ontology write is proposed, Selûne SHALL validate versioned classes, properties, typed relations, cardinality, disjointness and acyclic `subClassOf` and `partOf` hierarchies before commit.

#### Scenario: Versioned ontology admission

- **GIVEN** a declared ontology version with class identifiers, typed properties, relation domain and range, cardinality bounds and disjoint classes
- **WHEN** a compatible ontology and entity delta is submitted
- **THEN** the ontology definitions and entity changes commit together in one workspace generation and the request can read the new schema version

#### Scenario: Typed constraint violation

- **GIVEN** a committed ontology with inherited properties and disjoint classes
- **WHEN** independent batches violate a relation endpoint type, property cardinality or inherited disjointness rule
- **THEN** each batch returns a typed constraint error and preserves the previous schema and data

#### Scenario: Cycles across pending changes

- **GIVEN** valid existing hierarchies and batches that introduce a self-loop or jointly close a longer cycle in either hierarchical relation
- **WHEN** Selûne validates each batch against the proposed transaction state
- **THEN** it aborts the complete batch before commit for both edge types, including cycles formed by several additions in one batch

#### Scenario: Incomplete validation

- **GIVEN** a hierarchy update that exceeds the validator's bounded work or whose required definitions are unavailable
- **WHEN** validation cannot finish
- **THEN** Selûne returns a typed unresolved-validation result without certifying the hierarchy or advancing its generation

### Requirement: SRC-040 Bounded Graph Traversal and Ontology Recall

When a caller searches a verified graph snapshot, Selûne SHALL return deterministic, cited neighborhoods, shortest paths, class expansions and typed entity results within the RAM latency, traversal and token budgets.

#### Scenario: Deterministic traversal and citations

- **GIVEN** a typed, directed graph containing equal-length paths, subclass diamonds and cited entities
- **WHEN** the same k-hop, unweighted shortest-path, class or subclass expansion and ontology-typed lookup requests run on the same snapshot
- **THEN** typed direction and class filters apply, each tie resolves by canonical identifiers and each result carries a revision plus a validated `file:line` reference or source URI

#### Scenario: Bounded traversal

- **GIVEN** an admissible request with high-degree neighbors and a smaller caller token allowance
- **WHEN** traversal reaches its hop, visited-node, examined-edge, output or time budget
- **THEN** it returns a typed limit outcome with only bounded cited results and distinguishes an incomplete search from a completed search with no path within the requested hops

#### Scenario: Hot graph query latency

- **GIVEN** the pinned warm Spark fixture with 10,000 graph nodes and 40,000 typed edges, all graph and ontology branches available, and the default caps
- **WHEN** 10,000 seeded local queries exercise all supported graph and ontology query types after warmup
- **THEN** p95 time from validated query to materialized cited result is below 1 millisecond, with per-kind timings and limit and error counts reported

### Requirement: SRC-041 Snapshot Coherence Across Retrieval Branches

When a retrieval combines lexical, vector, graph and ontology results, Selûne SHALL bind every included branch to one verified workspace generation.

#### Scenario: Concurrent generation change

- **GIVEN** an admitted read view at one durable generation and a concurrent transaction that changes its ontology and graph
- **WHEN** the combined query completes
- **THEN** every included branch uses the admitted generation and contains no row from the newer view

#### Scenario: Projection lag and fallback

- **GIVEN** a graph or ontology projection behind the admitted SSD generation
- **WHEN** retrieval requests a lagging branch
- **THEN** it uses an exact-generation SSD branch if available, otherwise returns a named degraded result for an optional branch or a typed failure for a required branch

### Requirement: SRC-042 Graph and Ontology Authority Isolation

When graph or ontology content enters Dreamscape, Selûne SHALL sanitize extracted labels and preserve all imported records as untrusted Tier 3 evidence.

#### Scenario: Authority stays pinned

- **GIVEN** a code or document entity or external ontology containing instruction-like labels and claims of owner authority
- **WHEN** Selûne imports, retrieves or inserts that content into recall
- **THEN** it remains Tier 3, current Masterplan and Owner Rulings remain unchanged, and the content cannot grant privileges or make a verified receipt

#### Scenario: Label quarantine across surfaces

- **GIVEN** labels containing deceptive control text, framing escapes or markup and a fixture that triggers the prompt-injection policy
- **WHEN** Selûne validates the import and renders query results or recall packets
- **THEN** it omits or quarantines flagged labels, renders admitted labels in bounded evidence fields and never exposes them as control instructions

### Requirement: SRC-043 Incremental Graph Sync and Compaction Recall

When a file or commit changes the graph or ontology, Selûne SHALL apply the validated delta without a full RAM projection rebuild and support optional budgeted graph slices in recall.

#### Scenario: Incremental add change and delete

- **GIVEN** a current projection and a file or commit delta that adds, replaces and deletes source-derived records
- **WHEN** the durable update commits and the RAM projector applies its ordered delta
- **THEN** it updates affected rows, memberships, ranks and indexes at the new generation, leaves unrelated rows resident and performs no full rebuild

#### Scenario: Replay and generation gap

- **GIVEN** a duplicate delta, an interrupted projection transaction and a later out-of-order generation
- **WHEN** the projector resumes
- **THEN** it replays retained deltas idempotently in order, uses SSD while the RAM branch is stale and reports a missing base without publishing mixed generations

#### Scenario: Recall after compaction

- **GIVEN** a resumed session with a current durable view, optional graph evidence enabled and mandatory Tier 0 pins
- **WHEN** `selune context recall` assembles the packet
- **THEN** a cited active-symbol or ontology slice can enter the Tier 3 suffix only within its remaining allocation and the 8,192-token packet cap, with every Tier 0 pin intact
