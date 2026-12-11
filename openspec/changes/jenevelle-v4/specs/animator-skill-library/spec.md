# Animator skill library

## ADDED Requirements

### Requirement: SWB4-101 Portable skill packages

When a Jenevelle skill package is installed, the Jenevelle skill registry shall validate its portable package structure.

#### Scenario: Acceptance

- **GIVEN** The 16 named packages with frontmatter and local references
- **WHEN** Validate the library and resolve its scripts and fixtures
- **THEN** All names, descriptions and references pass the package rules

#### Scenario: Negative control

- **GIVEN** A missing script or mismatched folder and frontmatter name
- **WHEN** Validate the changed package
- **THEN** The registry reports the exact invalid field or path

### Requirement: SWB4-102 Shot brief skill routing

When a shot brief declares an animation task, the Jenevelle skill registry shall select the matching skill route.

#### Scenario: Acceptance

- **GIVEN** A shot brief with a locomotion goal and a camera constraint
- **WHEN** Resolve the brief against its declared route table
- **THEN** The registry selects the expected primary and supporting skills

#### Scenario: Negative control

- **GIVEN** An unknown trigger that resolves to multiple unranked primary skills
- **WHEN** Resolve the brief
- **THEN** The registry reports the ambiguity

### Requirement: SWB4-103 Declared skill checks

When a skill executes its technique check, the Jenevelle skill runner shall emit a result linked to the shot criterion.

#### Scenario: Acceptance

- **GIVEN** A fixture and criterion for each of the 16 skills
- **WHEN** Execute the technique checks
- **THEN** The report names the criterion, input, metric or review artifact, and verdict

#### Scenario: Negative control

- **GIVEN** A key reduction that exceeds the approved pose error tolerance
- **WHEN** Run the spacing and curve checks
- **THEN** The result records the configured failure and trace

### Requirement: SWB4-104 Unavailable optional provider

If a requested optional provider lacks an enabled adapter profile, then the Jenevelle skill runner shall refuse that provider route.

#### Scenario: Acceptance

- **GIVEN** An enabled provider stub and a tagged normalized motion fixture
- **WHEN** Resolve the configured route
- **THEN** The runner returns the fixture in the declared schema

#### Scenario: Negative control

- **GIVEN** A rigging service cited by the report without a configured adapter
- **WHEN** Request the provider
- **THEN** The runner reports the refusal with the local workflow still available

### Requirement: SWB4-105 Scoped animation workflow evidence

When a pinned ten-second shot completes its review workflow, the Jenevelle skill harness shall record each human intervention.

#### Scenario: Acceptance

- **GIVEN** A pinned shot with technical checks and approval criteria
- **WHEN** Run the review workflow and inspect the intervention record
- **THEN** Each approval, authored correction or manual repair is attributed to its stage

#### Scenario: Negative control

- **GIVEN** A missing manual repair event
- **WHEN** Compare approval and repair traces against the receipt
- **THEN** The measurement gate detects the omitted intervention
