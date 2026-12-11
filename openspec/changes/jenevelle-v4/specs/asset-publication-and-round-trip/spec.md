# Asset publication and round trip

## ADDED Requirements

### Requirement: SWB4-241 Unvalidated artifact publication

If a publication request lacks matching validation evidence, then the Jenevelle asset publisher shall refuse the request.

#### Scenario: Acceptance

- **GIVEN** A staged GLB with current validation and matching identity
- **WHEN** Request publication
- **THEN** The verified digest is installed for its scene revision

#### Scenario: Negative control

- **GIVEN** A changed artifact or validation failure after staging
- **WHEN** Request publication
- **THEN** The previous manifest remains active

### Requirement: SWB4-242 Atomic revision publication

When a validated scene revision is published, the Jenevelle asset publisher shall atomically advance the active artifact reference.

#### Scenario: Acceptance

- **GIVEN** Two candidates with immutable bytes and the same current base revision
- **WHEN** Attempt both publishes under the revision gate
- **THEN** One compare-and-swap succeeds and loads only its complete artifact

#### Scenario: Negative control

- **GIVEN** A process interruption between staging and commit
- **WHEN** Read the active reference
- **THEN** No partial artifact becomes active

### Requirement: SWB4-243 Stale hot reload

If a hot reload result no longer matches the current scene ticket, then the Jenevelle runtime shall discard the result.

#### Scenario: Acceptance

- **GIVEN** An admitted current ticket and verified digest
- **WHEN** Deliver decode completion
- **THEN** The new revision becomes active at the declared frame boundary

#### Scenario: Negative control

- **GIVEN** A delayed completion for the previous revision after a new activation
- **WHEN** Deliver the stale result
- **THEN** The active revision and clip stay unchanged

### Requirement: SWB4-244 Synchronized round trip review

When a paired capture is compared, the Jenevelle round trip verifier shall report the joint and silhouette differences for the matched sample.

#### Scenario: Acceptance

- **GIVEN** Paired Blender and browser captures with the same revision, digest, clip and clock
- **WHEN** Compare joint coordinates and silhouette metrics
- **THEN** The receipt binds both artifacts and their thresholds to the sample

#### Scenario: Negative control

- **GIVEN** A shifted clip or different revision with similar visuals
- **WHEN** Compare the captures
- **THEN** The verifier rejects the pairing before visual comparison

### Requirement: SWB4-245 Publication failure recovery

When publication storage is unavailable, the Jenevelle asset workbench shall expose the retained revision and the recovery action.

#### Scenario: Acceptance

- **GIVEN** A durable revision with a new candidate and an injected storage fault
- **WHEN** Request publication and open the workbench
- **THEN** The active digest is intact and the exact failure and recovery action are available

#### Scenario: Negative control

- **GIVEN** A failed commit hidden behind a successful badge
- **WHEN** Inspect the backend and semantic inspector
- **THEN** The verdict and active-revision check detects the misleading state

### Requirement: SWB4-246 Artifact rollback selection

When a known-good artifact is restored, the Jenevelle asset publisher shall activate it through a new validated revision.

#### Scenario: Acceptance

- **GIVEN** A prior admitted payload and a later active revision
- **WHEN** Request Restore Snapshot with current authority
- **THEN** The chosen digest becomes active under a new monotonic revision

#### Scenario: Negative control

- **GIVEN** A rollback request using stale authority or a removed artifact
- **WHEN** Request restore
- **THEN** The previous active revision remains and the diagnostic is visible
