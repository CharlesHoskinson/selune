# Serial ledger, governance and rewards

Exercise the serial boundary with reference phase-2 verdicts at M3. M5 qualifies integrated phase 2. Check rollback, order and all version-specific predicates.

## ADDED Requirements

### Requirement: CL-REQ-020 Tick and epoch order

When a slot advances, the ledger shall execute `TICK`, `NEWEPOCH` and `EPOCH` in the order specified by the active era.

#### Scenario: Qualified case

- **GIVEN** blocks spanning skipped slots and empty epochs at a pinned era boundary
- **WHEN** the runner advances each slot
- **THEN** the ordered rule trace and state match upstream for TICK, NEWEPOCH and EPOCH

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a boundary executes EPOCH out of order or skips an empty epoch
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-021 Stake snapshot rotation

When the active era updates stake snapshots, the ledger shall derive and rotate `Mark`, `Set` and `Go` from the specified ledger state.

#### Scenario: Qualified case

- **GIVEN** distinct Mark, Set and Go fixtures with pool retirements and stake-account changes
- **WHEN** an epoch transition triggers rotation
- **THEN** the new snapshots and weighting inputs equal upstream

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** Mark is reused as Go or retired stake persists in an incorrect snapshot
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-022 Reward arithmetic

When a reward update is due, `RUPD` shall compute the pinned pool and member rewards, pot transfers and rounding.

#### Scenario: Qualified case

- **GIVEN** reference reward partitions with rounding residues and unregistered reward accounts
- **WHEN** RUPD applies the pinned arithmetic
- **THEN** pool/member rewards, residues and pot transfers match the reference, and direct arithmetic contracts pass

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a rounding mutation changes an allocation or residue
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-023 Pulser cursor and restart

While a reward computation is in progress, the `PULSER` shall resume from its persisted cursor and produce the reference reward update.

#### Scenario: Qualified case

- **GIVEN** a persisted pulser state for each boundary cursor and varied pulse sizes
- **WHEN** evaluation restarts at each cursor and completes
- **THEN** every final update equals uninterrupted upstream completion with each input accounted for once

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a persisted cursor skips or repeats work
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-024 Lovelace conservation

The ledger shall conserve lovelace across Treasury, Reserves, Fees, Deposits, UTxO, Rewards and every other lovelace pot in the active era.

#### Scenario: Qualified case

- **GIVEN** states exercising all active pots and widened arithmetic bounds
- **WHEN** transaction, block and epoch kernels settle balances
- **THEN** the direct contracts and reference totals agree, and any Treasury donation transfer is counted once

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a donation, fee or deposit is omitted or counted twice
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-025 Serial predicate order

When applying a transaction, the ledger shall execute the active `LEDGER`, `UTXOW`, `UTXO`, `CERTS` and `GOV` predicates in reference order.

#### Scenario: Qualified case

- **GIVEN** transactions with multiple simultaneous failures across UTXOW, UTXO, CERTS and GOV
- **WHEN** the serial LEDGER rule processes each transaction
- **THEN** failure constructor, ordering and payload match the active upstream rule, with pre-state retained on rejection

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** two predicate checks are transposed
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-026 Phase-2 settlement

When `UTXOS` settles a phase-2 result, the ledger shall enforce validity-tag agreement and commit exactly the reference state changes.

#### Scenario: Qualified case

- **GIVEN** both script outcomes crossed with both validity tags and collateral fixtures
- **WHEN** UTXOS settles the transaction
- **THEN** the result matches upstream including mismatch rejection and exact collateral-only changes when permitted

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a phase-2 rejection removes spending inputs or changes unrelated certificate state
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-027 Ratification thresholds and ordering

When ratification runs, `RATIFY` shall apply the active proposal ordering, lineage, thresholds, voting eligibility and delaying-action rules.

#### Scenario: Qualified case

- **GIVEN** proposals with parent lineage, active and expired voters, abstention, no-confidence and exact quorum boundaries
- **WHEN** RATIFY evaluates the queue
- **THEN** eligible votes, rational threshold comparisons and accepted order match upstream and the arithmetic contracts

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a delayed proposal is enacted early or an equality boundary is changed
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-028 Governance effects

When a governance action enters, expires or takes effect, the ledger shall apply the reference `GOV`, `RATIFY` and `ENACT` effects.

#### Scenario: Qualified case

- **GIVEN** fixtures for entry, expiry, enactment, Guardrails and deposit refund
- **WHEN** the appropriate rules process each event
- **THEN** governance, treasury and refund state equal the reference

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an expired proposal is enacted or returns its deposit twice
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-029 Era boundary translation

When crossing an era boundary, the ledger shall execute every active era translation in the pinned rule set.

#### Scenario: Qualified case

- **GIVEN** Babbage-to-Conway and Conway-to-Dijkstra boundary fixtures with pinned pre-states and protocol parameters
- **WHEN** the ledger crosses each declared era boundary
- **THEN** every active era translation rule executes and the translated post-state matches upstream

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an active era translation step is skipped or uses the wrong target era parameters at the boundary
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement: CL-REQ-068 Block predicate application

When applying a block, the ledger shall execute every active block predicate in the pinned rule set.

#### Scenario: Qualified case

- **GIVEN** pinned blocks with ordered transactions, execution limits, header checks and active era parameters
- **WHEN** the ledger applies each block
- **THEN** every active block predicate, limit check, failure precedence and post-state matches upstream

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an active block predicate is omitted, reordered or evaluated under the wrong era parameters
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit
