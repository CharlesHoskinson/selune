# Differential conformance and node replay

Compare the same versioned projection on both engines. Keep network and era activation identities in the interval manifest. Fixture coverage and live interval coverage have separate receipt labels.

## ADDED Requirements

### Requirement CL-REQ-050: Differential vector receipts

The differential runner shall run the pinned `cardano-ledger-conformance` suite and record the upstream outcome and local outcome for each vector.

#### Scenario: Qualified case

- **GIVEN** a pinned upstream suite and stable vector IDs
- **WHEN** the differential runner executes it
- **THEN** each expected ID has an upstream and a local outcome and a comparison result

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a missing or duplicate ID is hidden by a summary count
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-051: Snapshot identity

When importing a node snapshot, the replay runner shall verify network, genesis, chain point, era, snapshot digest and reference tool identity.

#### Scenario: Qualified case

- **GIVEN** a snapshot manifest and the exact reference tool
- **WHEN** the replay runner imports the snapshot
- **THEN** network, genesis, chain point, era and snapshot and tool identity are verified before transition

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** any one identity field is replaced with a mismatched value
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-052: Contiguous network intervals

The replay runner shall process pinned `cardano-node` snapshots and contiguous block ranges from preview, preprod and mainnet.

#### Scenario: Qualified case

- **GIVEN** manifest-led preview, preprod and mainnet inputs with start and end chain points
- **WHEN** the runner processes the qualified intervals
- **THEN** each block is contiguous and attributed to its network, configuration and era activation

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a block is missing, an interval crosses networks or fixture-only coverage is labeled live
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-053: Complete state projection

After each accepted replay block, the replay runner shall compare UTxO roots, reward pots, governance state and the remaining ledger state byte for byte.

#### Scenario: Qualified case

- **GIVEN** two exported states under the same versioned projection at every accepted block
- **WHEN** the runner compares canonical bytes and roots
- **THEN** UTxO, rewards, governance and every remaining projected component match

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a valid-looking commitment is produced while a projected component is dropped or changed
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-054: Typed failure parity

When a conformance vector is rejected, the differential runner shall compare typed predicate constructors, nesting, order and canonical payload bytes against upstream.

#### Scenario: Qualified case

- **GIVEN** invalid transaction and block vectors with nested and order-sensitive failures
- **WHEN** both engines reject them
- **THEN** constructors, nesting, observable order and canonical payload bytes match

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a different payload or ordering is accepted after only the top-level name matches
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-055: Resume and branch rollback

When replay resumes or rolls back, the replay runner shall reproduce the reference chain point and state for the selected branch.

#### Scenario: Qualified case

- **GIVEN** a checkpoint with two known branches and pinned reference chain points
- **WHEN** the runner restarts and rolls back to the selected branch
- **THEN** point, committed state and state bytes equal a clean replay on that branch

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a checkpoint for a sibling branch is used or orphaned state survives
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-056: First divergence capture

If a difference occurs, then the differential runner shall retain the first divergent signal, pre-state, expected result and actual result.

#### Scenario: Qualified case

- **GIVEN** a test interval with two injected differences
- **WHEN** the runner reaches the first difference
- **THEN** it persists the first signal, pre-state, expected and actual outcomes with source identities

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** the report skips the first difference or omits an artifact
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-057: Release parity matrix

When a production parity claim is evaluated, the release gate shall require complete coverage of its pinned era, version, network and target matrix.

#### Scenario: Qualified case

- **GIVEN** a claimed set of era, version, network and target combinations
- **WHEN** the gate verifies the complete receipt inventory
- **THEN** all required exact cells pass and live network claims have eligible live intervals

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a supported combination is untested or a fixture substitutes for an advertised live interval
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Missing matrix cell

- **GIVEN** the digest-pinned M1 inventory and one missing required result or an advertised group with zero cells
- **WHEN** the release gate evaluates the claimed matrix
- **THEN** the gate refuses to advertise parity for the incomplete scope

