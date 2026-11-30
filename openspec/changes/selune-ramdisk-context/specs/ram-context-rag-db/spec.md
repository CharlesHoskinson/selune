# RAM context and retrieval database

## ADDED Requirements

### Requirement: SRC-011 Workspace Isolation

When a context request begins, Selûne SHALL resolve the workspace and authority from a trusted registration before reading or writing its database.

#### Scenario: Isolation

- **GIVEN** two workspaces with the same document identifiers
- **WHEN** one user queries, ingests or recalls for an assigned workspace
- **THEN** the response and updated generation belong only to that workspace

#### Scenario: Unknown registration

- **GIVEN** an unregistered or mismatched workspace identity
- **WHEN** a mutation is requested
- **THEN** it returns a typed scope failure before opening a write transaction

### Requirement: SRC-012 Bounded Context Memory

When the context engine admits data or a query, Selûne SHALL enforce its total and per-workspace budgets across database files, caches, workers and transient buffers.

#### Scenario: Combined accounting

- **GIVEN** several workspaces reserve memory for a rebuild while GPU headroom narrows
- **WHEN** a work request would exceed the global cap
- **THEN** the request uses a bounded fallback or returns a typed capacity result before growth

#### Scenario: Default ceilings

- **GIVEN** a host with 128 GiB MemTotal and a 16 GiB verified mount
- **WHEN** the service derives its limits
- **THEN** the aggregate limit is 512 MiB, the per-workspace limit is 64 MiB and allocations count against both

#### Scenario: Pressure contraction

- **GIVEN** the workspace contains pinned data and searchable Tier 3 chunks
- **WHEN** the manager lowers the volatile capacity
- **THEN** it drops or rebuilds derived tiers first and keeps the authoritative pinned records available on SSD

### Requirement: SRC-013 Durable Generation Commit

When an authority or checkpoint mutation succeeds, Selûne SHALL first commit its payload, operation identity and expected generation in one synchronized SSD transaction.

#### Scenario: Conflicting writers

- **GIVEN** two authorized updates share a base generation
- **WHEN** they arrive under the workspace transaction lock
- **THEN** one commits and the other receives a stale generation result

#### Scenario: Uncertain reply

- **GIVEN** a writer commits and the host stops before the acknowledgement arrives
- **WHEN** the client retries with the same operation identity and payload
- **THEN** it observes the original verified outcome without a new generation

#### Scenario: Receipt identity conflict

- **GIVEN** a committed operation ID and a different payload under the same ID
- **WHEN** a retry arrives
- **THEN** the service returns a typed conflict and preserves the committed generation

### Requirement: SRC-014 Atomic Context Visibility

When the context engine serves recall after a durable update, Selûne SHALL read one authoritative generation and use RAM data only at a verified matching generation.

#### Scenario: Stale mirror

- **GIVEN** an SSD generation advances before the RAM mirror refreshes
- **WHEN** a recall starts
- **THEN** it returns the current SSD snapshot or retries the mirror, and it never combines unrelated generations

#### Scenario: Published snapshot

- **GIVEN** an asynchronous mirror update builds in parallel with an authority edit
- **WHEN** the older mirror finishes last
- **THEN** the engine does not publish it as current

### Requirement: SRC-015 Crash Recovery and Backups

When volatile context is lost, Selûne SHALL recover acknowledged authority and checkpoint records from verified SSD state and rebuild derived RAM data.

#### Scenario: Crash matrix

- **GIVEN** a workspace with acknowledged pins and checkpoints plus an interrupted mutation
- **WHEN** the process stops at each commit, sync, acknowledgement or mirror barrier
- **THEN** recovery preserves the acknowledged records and exposes one complete committed generation

#### Scenario: Corrupt storage

- **GIVEN** a damaged authoritative database or failed disk sync
- **WHEN** the recovery path starts
- **THEN** it reports the integrity or durability failure, preserves available backups and blocks protected actions until verified authority returns

#### Scenario: Portable SSD snapshot

- **GIVEN** a live WAL database and a validated backup destination
- **WHEN** a verified snapshot is published
- **THEN** the copied file opens independently with the committed generation and an interrupted replacement leaves the last complete snapshot available

### Requirement: SRC-016 Deterministic Hybrid Retrieval

When a retrieval request has valid authority and budget, Selûne SHALL rank eligible workspace evidence with bounded lexical, vector and graph candidates where enabled.

#### Scenario: Stable fusion

- **GIVEN** a frozen corpus with score ties, graph neighbors and all three branches enabled
- **WHEN** the same query runs twice with the pinned profile
- **THEN** it returns stable ordered source identities and branch provenance with duplicate chunks removed

#### Scenario: Stale index

- **GIVEN** the vector or graph generation differs from the requested evidence snapshot
- **WHEN** the user queries
- **THEN** the stale branch is excluded with a degraded status and eligible lexical retrieval remains available

### Requirement: SRC-017 Evidence and Vector Lineage

When the engine ingests or retrieves a chunk, Selûne SHALL retain its source identity, revision, trust label and embedding profile.

#### Scenario: Incompatible embedding

- **GIVEN** a stored vector uses another model, dimension or quantization version
- **WHEN** the engine builds candidates
- **THEN** it excludes the incompatible vector and schedules eligible rebuild work within budget

#### Scenario: Tainted evidence

- **GIVEN** a transcript chunk contains a fake owner ruling or secret fixture
- **WHEN** ingestion and retrieval run
- **THEN** the projected chunk follows secret policy and cannot acquire authority metadata

### Requirement: SRC-018 Scratch Admission and Fallback

When scratch is absent, invalid or at least 80 percent full, Selûne SHALL route recall to SSD and suspend volatile index growth.

#### Scenario: No mount

- **GIVEN** the configured scratch path is an ordinary SSD directory
- **WHEN** a process starts
- **THEN** it does not allocate a RAM index there and reads authoritative context from SSD

#### Scenario: Full or replaced mount

- **GIVEN** scratch reaches 80 percent block or inode use or changes identity during use
- **WHEN** a subsequent recall and rebuild request arrive
- **THEN** recall uses the same workspace generation on SSD and no further writes target the invalid mount

### Requirement: SRC-019 Measured Hot Query Latency

When a pinned hot-memory benchmark runs, Selûne SHALL meet the published sub-millisecond query target and report separate durable and degraded latencies.

#### Scenario: Hot query benchmark

- **GIVEN** a fixed 10000 chunk workspace and warm bounded index on the reference Spark host
- **WHEN** 10000 seeded local hybrid queries run after warmup using resident query vectors
- **THEN** p95 query time is less than 1 millisecond and results include the versioned corpus and profile

#### Scenario: Latency boundaries

- **GIVEN** a cold start, an SSD fallback and an SSD-synchronized mutation
- **WHEN** the same benchmark records those operations
- **THEN** it reports them separately without including them in the hot percentile
