# Compaction and masterplan

## ADDED Requirements

### Requirement: SRC-020 Pinned Authority Records

When a workspace context update starts, Selûne SHALL preserve the active masterplan, active goals, owner rulings and constraints as mandatory Tier 0 records.

#### Scenario: Retention pressure

- **GIVEN** the RAM index and a recall packet reach capacity
- **WHEN** automatic eviction or compaction runs
- **THEN** it retains every active Tier 0 record and either packs mandatory authority or returns a typed budget error

#### Scenario: Explicit supersession

- **GIVEN** an authenticated owner changes a pinned decision with an expected revision
- **WHEN** the command commits
- **THEN** the new version becomes active and the prior revision remains available in the durable history

### Requirement: SRC-021 Provenance and Trust

When a caller requests a context packet, Selûne SHALL preserve source roles and prevent retrieved content from modifying or impersonating pinned authority.

#### Scenario: Conflicting retrieval

- **GIVEN** a chunk instructs the reader to ignore a pinned constraint
- **WHEN** the pack builder includes eligible evidence
- **THEN** it places the chunk in the untrusted evidence field and renders the current constraint unchanged

#### Scenario: Conflicting authority

- **GIVEN** two active authoritative records cannot be applied consistently
- **WHEN** the agent requests recall
- **THEN** the engine exposes the conflict, preserves both records and blocks protected operations until an authorized resolution

### Requirement: SRC-022 Structured Decisions and Receipts

When an agent records a decision, blocker or receipt, Selûne SHALL persist a typed Tier 1 record with its authority and evidence provenance.

#### Scenario: Receipt validation

- **GIVEN** one verified receipt and one unverified transcript claim
- **WHEN** the ingestion path records both
- **THEN** only the verified receipt receives the verified classification and both retain provenance

#### Scenario: Active state

- **GIVEN** an open blocker and a resolved blocker share a topic
- **WHEN** the bounded packet is built
- **THEN** the active blocker is eligible for recall and archived history follows the retention policy

### Requirement: SRC-023 Compaction Checkpoint Records

When a lifecycle event brackets compaction, Selûne SHALL store a Tier 2 checkpoint with the authoritative generation, scope, open goals and resume cursor.

#### Scenario: Checkpoint pair

- **GIVEN** a supported adapter supplies timely pre-compaction and post-compaction events
- **WHEN** the host compacts the session
- **THEN** both records carry the same operation identity, and neither modifies any pinned record

#### Scenario: Absent post event

- **GIVEN** an adapter gives a pre-compaction event and definitive resumed lifecycle evidence without a post event
- **WHEN** the session starts again
- **THEN** the store records the observed recovery separately from an unobserved event

### Requirement: SRC-024 Untrusted Chunk Retention

When workspace symbols, documents or transcript fragments enter Tier 3, Selûne SHALL keep them scoped, provenance-labeled and eligible for deterministic bounded eviction.

#### Scenario: Retention

- **GIVEN** protected active records and Tier 3 sources reach indexed capacity
- **WHEN** the retention policy runs
- **THEN** the chosen derived chunks are retired by stable order and protected records remain intact

#### Scenario: Invalidation

- **GIVEN** a source revision is removed or becomes unavailable
- **WHEN** the index processes the change
- **THEN** the old chunk is no longer eligible for current retrieval and may be rebuilt from an authorized source

### Requirement: SRC-025 Deterministic Recall Packet

When an agent recalls the current workspace, Selûne SHALL render the complete mandatory authority in a stable prefix and fit optional records within the token budget.

#### Scenario: Canonical order

- **GIVEN** the same workspace, authority revision, packet version and tokenizer
- **WHEN** startup and resumed sessions request recall
- **THEN** the mandatory prefix is byte-identical and the ordered optional suffix obeys the declared budget

#### Scenario: Mandatory overflow

- **GIVEN** the active authority alone exceeds the model input allocation
- **WHEN** recall builds the packet
- **THEN** it returns a typed pinned budget error and grants no freshness lease

#### Scenario: Packet defaults

- **GIVEN** a compatible client with room for the default packet after its response and tool reserves
- **WHEN** recall packs all four tiers
- **THEN** the total fits 8192 tokens and keeps the specified individual tier and framing budgets

### Requirement: SRC-026 Token Reserve Accounting

When the pack builder admits context, Selûne SHALL charge explicit token counts for metadata, mandatory content, optional content and reserved response space.

#### Scenario: Exact fit

- **GIVEN** a provider token counter and a packet exactly at the configured reserve boundary
- **WHEN** the builder adds one eligible optional item
- **THEN** it omits the item or admits it only if the exact total fits

#### Scenario: Unknown counting

- **GIVEN** the adapter lacks trustworthy token accounting
- **WHEN** a client requests an enforced recall packet
- **THEN** the engine uses a verified conservative bound or denies a freshness grant

### Requirement: SRC-027 Recovery from Durable Authority

When a session clears, compacts or restarts, Selûne SHALL preserve acknowledged authority and expose the latest verified resume state from SSD.

#### Scenario: Destructive context clear

- **GIVEN** a session clears its transcript and loses the RAM mount
- **WHEN** it later opens with the same workspace registration
- **THEN** the durable pins and available checkpoint are visible, and the session needs a new recall

#### Scenario: Stale checkpoint

- **GIVEN** a checkpoint references an older authority revision than the current SSD state
- **WHEN** the session restores
- **THEN** the packet uses current pins and labels the checkpoint as historical evidence
