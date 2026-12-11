# Blender authoring jobs

## ADDED Requirements

### Requirement: SWB4-201 Versioned scene job input

When a Blender job begins, the Jenevelle authoring runner shall bind the job to the versioned scene and pinned tool profile.

#### Scenario: Acceptance

- **GIVEN** A scene spec with assets, rigs, camera, shots and clip IDs
- **WHEN** Create a headless authoring job
- **THEN** The job envelope gives immutable inputs and exact Blender, script and seed identities

#### Scenario: Negative control

- **GIVEN** A scene whose referenced asset bytes differ from the digest
- **WHEN** Start the job
- **THEN** The job reports identity failure before executing authoring

### Requirement: SWB4-202 Repeatable headless authoring

When the same authoring job is retried, the Jenevelle authoring runner shall reproduce its normalized result.

#### Scenario: Acceptance

- **GIVEN** A job using pinned build, rig, animate, bake and export scripts
- **WHEN** Run it twice with the same seed in fresh workspaces
- **THEN** Normalized outputs match and only the accepted attempt can settle

#### Scenario: Negative control

- **GIVEN** A headless script with an unavailable UI-only operator context
- **WHEN** Run it
- **THEN** The runner records the failing stage and withholds its result

### Requirement: SWB4-203 Slotted action binding

When a job uses a slotted action, the Jenevelle Blender runner shall bind each channel bag to its declared target slot.

#### Scenario: Acceptance

- **GIVEN** Two rig objects in slots of one action, with disjoint animated channels
- **WHEN** Author and reopen the fixture
- **THEN** The expected slot, track and clip identities survive

#### Scenario: Negative control

- **GIVEN** An action adapter that flattens slot IDs by display name
- **WHEN** Run the fixture with two equal names
- **THEN** The slot-to-target comparison detects the collision

### Requirement: SWB4-204 Cancelled job output

If a Blender result has a stale cancellation epoch or attempt, then the Jenevelle authoring runner shall reject the result.

#### Scenario: Acceptance

- **GIVEN** An active job identity with a valid result
- **WHEN** Settle its current attempt
- **THEN** A single typed result is recorded

#### Scenario: Negative control

- **GIVEN** A result arriving after cancellation or supersession
- **WHEN** Offer it to the settlement gate
- **THEN** The stale attempt cannot become a publishable artifact

### Requirement: SWB4-205 Unapproved authoring execution

If an authoring request names a script outside the pinned job profile, then the Jenevelle authoring runner shall refuse the request.

#### Scenario: Acceptance

- **GIVEN** A fixed allowlisted headless script and the inspection service
- **WHEN** Inspect the scene then dispatch the named job
- **THEN** Only the runner executes the pinned authoring script in its work directory

#### Scenario: Negative control

- **GIVEN** An inspection request that attempts to launch a script
- **WHEN** Send it through the inspection boundary
- **THEN** The request cannot create an authoring job

### Requirement: SWB4-206 Job failure settlement

When a Blender process exits unsuccessfully, the Jenevelle authoring runner shall publish a typed terminal attempt result.

#### Scenario: Acceptance

- **GIVEN** A pinned job and an induced exporter failure
- **WHEN** Observe process termination and request a retry
- **THEN** One result carries stage and reason and the retry gets a fresh attempt

#### Scenario: Negative control

- **GIVEN** A process failure followed by a late success callback
- **WHEN** Deliver both events
- **THEN** The runner exposes a single terminal result
